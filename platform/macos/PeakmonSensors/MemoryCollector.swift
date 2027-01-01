import Darwin
import Foundation
import PeakmonMetrics

/// Reads resident VM counters, swap use and the discrete pressure level.
package struct MemoryCollector: MetricCollector {
    private let totalBytes: UInt64
    private let pageSize: UInt64

    package init() {
        totalBytes = ProcessInfo.processInfo.physicalMemory
        pageSize = UInt64(Self.pageSize())
    }

    package func collect() async throws -> [MetricSample] {
        let stats = try Self.readVMStats()
        let now = Date.now
        let wiredBytes = Double(stats.wire_count) * Double(pageSize)
        let compressedBytes = Double(stats.compressor_page_count) * Double(pageSize)
        var samples: [MetricSample] = []
        samples.reserveCapacity(6)
        if let used = Self.usedBytes(stats, pageSize: pageSize, totalBytes: totalBytes) {
            let percent = 100 * Double(used) / Double(totalBytes)
            samples.append(MetricSample(kind: .memoryUsed, unit: .bytes, value: Double(used), timestamp: now))
            samples.append(
                MetricSample(kind: .memoryUsedPercent, unit: .percent, value: percent, timestamp: now))
        }
        samples.append(MetricSample(kind: .memoryWired, unit: .bytes, value: wiredBytes, timestamp: now))
        samples.append(
            MetricSample(kind: .memoryCompressed, unit: .bytes, value: compressedBytes, timestamp: now))
        if let swapBytes = Self.readSwapUsedBytes() {
            samples.append(
                MetricSample(
                    kind: .memorySwapUsed,
                    unit: .bytes,
                    value: swapBytes,
                    timestamp: now,
                ))
        }
        if let pressureLevel = Self.readPressureLevel() {
            samples.append(
                MetricSample(
                    kind: .memoryPressureLevel,
                    unit: .count,
                    value: pressureLevel.rawValue,
                    timestamp: now,
                ))
        }
        return samples
    }

    /// Estimate Activity Monitor's Memory Used from a single host snapshot.
    /// Speculative reads are in both the free and file-backed counts. Subtract them once.
    /// Anonymous, wired and compressor memory already remain in the result.
    static func usedBytes(_ stats: vm_statistics64, pageSize: UInt64, totalBytes: UInt64) -> UInt64? {
        guard totalBytes > 0, pageSize > 0, stats.free_count >= stats.speculative_count else { return nil }
        let free = UInt64(stats.free_count - stats.speculative_count)
        let excluded = free + UInt64(stats.external_page_count)
        guard excluded <= totalBytes / pageSize else { return nil }
        return totalBytes - excluded * pageSize
    }

    // MARK: - Private

    private static func readVMStats() throws -> vm_statistics64 {
        let host = mach_host_self()
        defer { _ = mach_port_deallocate(mach_task_self_, host) }
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride,
        )
        let kr = withUnsafeMutablePointer(to: &stats) { ptr -> kern_return_t in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { reboundPtr in
                host_statistics64(
                    host,
                    HOST_VM_INFO64,
                    reboundPtr,
                    &count,
                )
            }
        }
        guard kr == KERN_SUCCESS else {
            throw CollectorError.machCallFailed(kr)
        }
        // Older kernels may return fewer fields than the build SDK defines.
        guard let offset = MemoryLayout<vm_statistics64>.offset(of: \.external_page_count),
            Int(count) * MemoryLayout<integer_t>.size >= offset + MemoryLayout<natural_t>.size
        else { throw CollectorError.machCallFailed(KERN_FAILURE) }
        return stats
    }

    private static func pageSize() -> vm_size_t {
        let host = mach_host_self()
        defer { _ = mach_port_deallocate(mach_task_self_, host) }
        var size: vm_size_t = 0
        host_page_size(host, &size)
        return size == 0 ? vm_size_t(getpagesize()) : size
    }

    /// Reads `xsw_usage.xsu_used` (bytes currently on swap) via
    /// `sysctl(CTL_VM, VM_SWAPUSAGE)`. Returns `nil` if the kernel
    /// declines the call (rare; would also mean swap is unavailable).
    private static func readSwapUsedBytes() -> Double? {
        var usage = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        var mib: [Int32] = [CTL_VM, VM_SWAPUSAGE]
        let result = mib.withUnsafeMutableBufferPointer { mibPtr -> Int32 in
            sysctl(mibPtr.baseAddress, 2, &usage, &size, nil, 0)
        }
        guard result == 0 else { return nil }
        return Double(usage.xsu_used)
    }

    /// XNU exports dispatch levels here, combining internal warning and urgent.
    /// See bsd/kern/kern_memorystatus_notify.c, sysctl_memorystatus_vm_pressure_level.
    private static func readPressureLevel() -> MemoryPressureLevel? {
        var level: Int32 = 0
        var size = MemoryLayout<Int32>.size
        let result = sysctlbyname(
            "kern.memorystatus_vm_pressure_level",
            &level,
            &size,
            nil,
            0,
        )
        guard result == 0 else { return nil }
        return MemoryPressureLevel(rawValue: Double(level))
    }
}
