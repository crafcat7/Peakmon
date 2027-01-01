import Darwin
import PeakmonMetrics

/// Ranks processes with two consecutive samples. A new or reused PID needs
/// a fresh baseline, even if its counters appear to increase.
package actor ProcessCollector {
    package enum Detail: Sendable { case basic, overview, disk }

    private struct Baseline {
        let path: String
        let cpu: CPUCounter
        let energy: EnergyCounter?
        let disk: DiskCounter?
    }

    private var previous: [pid_t: Baseline] = [:]
    private var current: [pid_t: Baseline] = [:]
    private var pids: [pid_t] = []
    private var pathBuffer = [CChar](repeating: 0, count: 4096)

    package init() {}

    package func collect(detail: Detail = .basic) -> [ProcessSnapshot] {
        let count = Self.listPIDs(into: &pids)
        current.reserveCapacity(count)
        var rows: [ProcessSnapshot] = []
        rows.reserveCapacity(previous.count)
        let size = Int32(MemoryLayout<proc_taskallinfo>.size)

        for pid in pids.prefix(count) where pid >= 0 {
            var info = proc_taskallinfo()
            guard proc_pidinfo(pid, PROC_PIDTASKALLINFO, 0, &info, size) == size else { continue }

            // Timestamp before the rusage and path lookups. The task may exit
            // between calls, so each counter also checks the process start time.
            let now = mach_absolute_time()
            let cpu = CPUCounter(
                startTime: ProcessStartTime(
                    seconds: Int64(info.pbsd.pbi_start_tvsec),
                    microseconds: Int64(info.pbsd.pbi_start_tvusec)),
                sampledAt: now, user: info.ptinfo.pti_total_user, system: info.ptinfo.pti_total_system)
            let energy = detail == .overview ? Self.energyCounter(pid: pid, taskSampleTime: now) : nil
            let disk = detail == .disk ? Self.diskCounter(pid: pid, taskSampleTime: now) : nil
            let old = previous[pid]
            let path =
                old.flatMap { $0.cpu.startTime == cpu.startTime ? $0.path : nil }
                ?? Self.processPath(pid: pid, buffer: &pathBuffer)

            current[pid] = Baseline(path: path, cpu: cpu, energy: energy, disk: disk)
            guard let old, let percent = cpu.percent(since: old.cpu) else { continue }
            let name = withUnsafeBytes(of: info.pbsd.pbi_name) { bytes in
                String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
            }
            rows.append(
                ProcessSnapshot(
                    pid: pid, name: name.isEmpty ? "pid \(pid)" : name,
                    cpuPercent: percent, memoryBytes: info.ptinfo.pti_resident_size,
                    threadCount: info.ptinfo.pti_threadnum > 0 ? Int(info.ptinfo.pti_threadnum) : nil,
                    energyImpact: energy?.impact(since: old.energy),
                    disk: disk?.usage(since: old.disk), path: path))
        }
        // Drop exited and inaccessible tasks while retaining both table buffers.
        swap(&previous, &current)
        current.removeAll(keepingCapacity: true)
        rows.sort { $0.cpuPercent > $1.cpuPercent }
        return rows
    }

    package func reset() {
        previous.removeAll(keepingCapacity: true)
    }

    struct ProcessStartTime: Sendable, Equatable {
        let seconds: Int64
        let microseconds: Int64
    }

    struct CPUCounter: Sendable {
        let startTime: ProcessStartTime
        let sampledAt: UInt64
        let user: UInt64
        let system: UInt64

        /// All three counters use Mach ticks. One fully occupied logical CPU is 100%.
        func percent(since previous: Self) -> Double? {
            guard startTime == previous.startTime, sampledAt > previous.sampledAt,
                user >= previous.user, system >= previous.system
            else { return nil }
            let busy = Double(user - previous.user) + Double(system - previous.system)
            return 100 * busy / Double(sampledAt - previous.sampledAt)
        }
    }

    struct EnergyCounter: Sendable {
        let start: UInt64
        let sampledAt: UInt64
        let nanojoules: UInt64

        /// On Apple silicon, the observed per-PID score tracks the change in
        /// attributed millijoules per second. The system's scoring model is private.
        func impact(since previous: Self?) -> Double? {
            // A counter that has never reported any energy can also be unsupported.
            guard let previous, start == previous.start, sampledAt > previous.sampledAt,
                previous.nanojoules > 0, nanojoules >= previous.nanojoules
            else { return nil }
            let elapsed = sampledAt - previous.sampledAt
            guard elapsed <= 10_000_000_000 else { return nil }
            return Double(nanojoules - previous.nanojoules) * 1_000 / Double(elapsed)
        }
    }

    private static func energyCounter(pid: Int32, taskSampleTime: UInt64) -> EnergyCounter? {
        #if arch(arm64)
            var info = rusage_info_v6()
            let result = withUnsafeMutablePointer(to: &info) { ptr in
                ptr.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                    proc_pid_rusage(pid, RUSAGE_INFO_V6, $0)
                }
            }
            guard result == 0, info.ri_proc_start_abstime <= taskSampleTime else { return nil }
            return EnergyCounter(
                start: info.ri_proc_start_abstime, sampledAt: clock_gettime_nsec_np(CLOCK_MONOTONIC),
                nanojoules: info.ri_energy_nj)
        #else
            return nil
        #endif
    }

    struct DiskCounter: Sendable {
        let start: UInt64
        let sampledAt: UInt64
        let bytes: DiskBytes

        func usage(since previous: Self?) -> ProcessDiskUsage {
            let rates = previous.flatMap { old in
                start == old.start
                    ? bytes.delta(from: old.bytes)?.rates(from: old.sampledAt, to: sampledAt)
                    : nil
            }
            return ProcessDiskUsage(
                readBytes: bytes.read, writtenBytes: bytes.write,
                readRate: rates?.read, writeRate: rates?.write)
        }
    }

    // Kernel-attributed disk bytes, not logical writes or the length of read() calls.
    private static func diskCounter(pid: Int32, taskSampleTime: UInt64) -> DiskCounter? {
        var info = rusage_info_v2()
        let result = withUnsafeMutablePointer(to: &info) { ptr in
            ptr.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_V2, $0)
            }
        }
        // A new task could have taken this PID between the two libproc calls.
        guard result == 0, info.ri_proc_start_abstime <= taskSampleTime else { return nil }
        return DiskCounter(
            start: info.ri_proc_start_abstime, sampledAt: clock_gettime_nsec_np(CLOCK_MONOTONIC),
            bytes: DiskBytes(read: info.ri_diskio_bytesread, write: info.ri_diskio_byteswritten))
    }

    // Use the previous buffer size on steady-state scans. A full buffer
    // requires another read to cover processes created during enumeration.
    private static func listPIDs(into buffer: inout [pid_t]) -> Int {
        while true {
            if !buffer.isEmpty {
                let count = buffer.withUnsafeMutableBytes { bytes in
                    Int(proc_listallpids(bytes.baseAddress, Int32(bytes.count)))
                }
                if count < buffer.count { return max(count, 0) }
            }
            let needed = Int(proc_listallpids(nil, 0))
            guard needed > 0 else { return 0 }
            let capacity = max(256, needed + 64, buffer.count + buffer.count / 2)
            guard capacity <= Int(Int32.max) / MemoryLayout<pid_t>.stride else { return 0 }
            buffer = [pid_t](repeating: 0, count: capacity)
        }
    }

    private static func processPath(pid: Int32, buffer: inout [CChar]) -> String {
        let pathLen = buffer.withUnsafeMutableBufferPointer { ptr in
            proc_pidpath(pid, ptr.baseAddress, UInt32(ptr.count))
        }
        guard pathLen > 0 else { return "" }

        return buffer.withUnsafeBytes { raw in
            let byteCount = min(Int(pathLen), raw.count)
            let bytes = raw[..<byteCount]
            let end = bytes.firstIndex(of: 0) ?? bytes.endIndex
            guard end > bytes.startIndex else { return "" }
            return String(decoding: bytes[bytes.startIndex..<end], as: UTF8.self)
        }
    }
}
