import Foundation
import PeakmonBridge
import PeakmonMetrics

/// Exercise real host counters without joining the installed application's database.
@main
struct DesktopCheck {
    static func main() async throws {
        let temp = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        let db = temp.appending(path: "history-v2.sqlite")
        var demand = DesktopDemand()
        demand.detailed = true
        demand.processes = true
        demand.fpsSession = UUID()
        demand.history = .oneHour
        precondition(DesktopSample.activity == [.cpuTotal, .gpuUtilization, .powerSystem])
        precondition(DesktopSample.resources == [.cpuTotal, .memoryUsedPercent, .netInRate])
        let full = CommandLine.arguments.contains("--full")
        var newCount = 0
        var processCount = 0
        var fpsCount = 0
        var kinds = Set<MetricKind>()
        do {
            let feed = DesktopFeed(database: db)
            await feed.reset()
            let initial = try await feed.next(demand)
            precondition(initial.cpu.percent == nil)
            precondition(initial.values[.netInRate] == nil && initial.values[.netOutRate] == nil)
            precondition(initial.values[.diskReadRate] == nil && initial.values[.diskWriteRate] == nil)
            precondition(initial.processes.isEmpty && initial.measuringProcesses)
            precondition(initial.processGPU.isEmpty)
            for _ in 0..<(full ? 63 : 6) {
                let s = try await feed.next(demand)
                precondition(Set(s.lines.keys) == Set(DesktopSample.activity))
                precondition(
                    s.values[.powerPackage] == nil && s.values[.powerCPU] == nil && s.values[.powerGPU] == nil
                )
                if let watts = s.values[.powerSystem] {
                    precondition(watts.isFinite && watts >= 0 && s.lines[.powerSystem]?.last?.last == watts)
                }
                if let value = s.cpu.percent, let reading = s.history.last,
                    reading.lastSampleDate == s.timestamp
                {
                    precondition(value == s.values[.cpuTotal] && s.cpu.trend.last?.percent == value)
                    precondition(value == reading.last && value == s.lines[.cpuTotal]?.last?.last)
                    newCount += 1
                }
                if let used = s.values[.memoryUsed] {
                    let total = Double(ProcessInfo.processInfo.physicalMemory)
                    precondition((0...total).contains(used))
                    precondition(s.values[.memoryUsedPercent] == 100 * used / total)
                } else {
                    precondition(s.values[.memoryUsedPercent] == nil)
                }
                kinds.formUnion(s.values.keys)
                if !s.processes.isEmpty { precondition(!s.measuringProcesses) }
                precondition(s.processGPU.values.allSatisfy { $0.percent.isFinite && $0.percent >= 0 })
                if let value = s.values[.gpuUtilization] {
                    precondition((0...100).contains(value))
                    precondition(s.lines[.gpuUtilization]?.last?.last == value)
                }
                processCount = max(processCount, s.processes.count)
                fpsCount = max(fpsCount, s.fps.readings.count)
                if s.fpsUnavailable || s.fps.endedAt != nil { demand.fpsSession = nil }
            }
            precondition(newCount >= 2 && processCount > 0 && kinds.contains(.memoryPressure))
            precondition(!full || demand.fpsSession == nil)
            demand.metric = .memoryUsedPercent
            let memory = try await feed.next(demand)
            precondition(memory.history.last?.lastSampleDate == memory.timestamp)
            precondition(memory.history.last?.last == memory.values[.memoryUsedPercent])
            precondition(memory.processes.allSatisfy { $0.disk == nil })
            precondition(memory.processes.compactMap(\.energyImpact).allSatisfy { $0.isFinite && $0 >= 0 })
            demand.processDisk = true
            for kind in [MetricKind.netInRate, .netOutRate, .diskReadRate, .diskWriteRate] {
                demand.metric = kind
                let live = try await feed.next(demand)
                precondition(live.processGPU.isEmpty)
                precondition(live.processes.allSatisfy { $0.energyImpact == nil })
                if kind == .diskReadRate || kind == .diskWriteRate {
                    precondition(live.values[kind] != nil)
                    precondition(live.processes.contains { $0.pid == getpid() && $0.disk?.readRate != nil })
                }
                if let value = live.values[kind] {
                    precondition(value.isFinite && value >= 0)
                    precondition(live.history.last?.lastSampleDate == live.timestamp)
                    precondition(live.history.last?.last == value)
                }
            }
            demand.detailed = false
            let cpuOnly = try await feed.next(demand)
            precondition(!cpuOnly.processes.isEmpty && cpuOnly.processGPU.isEmpty)
            precondition(cpuOnly.processes.allSatisfy { $0.disk == nil && $0.energyImpact == nil })
            demand.processDisk = false
            demand.detailed = true
            let restarted = try await feed.next(demand)
            precondition(restarted.processGPU.isEmpty)
            precondition(restarted.processes.allSatisfy { $0.energyImpact == nil })
            demand = DesktopDemand()
            let idle = try await feed.next(demand)
            precondition(
                idle.lines.isEmpty && idle.history.isEmpty && idle.processes.isEmpty && idle.fpsSession == nil
            )
            if fpsCount > 0 { precondition(idle.fps.endedAt != nil) }
            precondition(idle.processGPU.isEmpty)
            precondition(idle.values[.diskUsed] == nil && idle.values[.diskTotal] == nil)
            precondition(idle.cpu.trend.isEmpty && idle.cpu.summary == nil)
            var requested = DesktopDemand()
            requested.diskCapacity = true
            let capacity = try await feed.next(requested)
            if initial.values[.diskTotal] != nil {
                precondition(capacity.values[.diskUsed] != nil && capacity.values[.diskTotal] != nil)
            }
            // A drive change can reset throughput independently of a successful capacity query.
            for reading in [idle, capacity] {
                precondition(
                    (reading.values[.diskReadRate] == nil) == (reading.values[.diskWriteRate] == nil))
            }
            precondition(idle.recentIssueCount == nil)
            demand.recentIssues = true
            let menu = try await feed.next(demand)
            precondition(menu.lines.isEmpty && menu.recentIssueCount != nil)
            precondition(menu.values[.diskUsed] == nil && menu.values[.diskTotal] == nil)
            precondition(menu.history.isEmpty && menu.processes.isEmpty && menu.fpsSession == nil)
            demand = DesktopDemand()
            demand.quickView = true
            let quick = try await feed.next(demand)
            // Opening the panel includes history captured while only the menu was visible.
            precondition(quick.cpu.trend.contains { $0.ageMs > 0 })
            precondition(Set(quick.lines.keys) == [.gpuUtilization, .powerSystem])
            precondition(quick.processes.isEmpty && quick.history.isEmpty)
            for kind in [MetricKind.gpuUtilization, .powerSystem] where quick.values[kind] != nil {
                precondition(quick.lines[kind]?.isEmpty == false)
            }
            precondition(
                quick.lines.values.joined().allSatisfy {
                    quick.timestamp.timeIntervalSince($0.lastSampleDate) <= 61
                })
            demand.quickView = false
            await feed.flush()
        }
        let restored = DesktopFeed(database: db)
        await restored.reset()
        for range in HistoryRange.allCases {
            demand.history = range
            let sample = try await restored.next(demand)
            precondition(
                !sample.history.isEmpty
                    && sample.history.allSatisfy { $0.resolution == range.bucketInterval && $0.min <= $0.max }
            )
        }
        await restored.flush()
        try await checkScheduledFeed()
        print("Desktop feed: live readings, collection demand, history and scheduling passed")
    }

    @MainActor
    private static func checkScheduledFeed() async throws {
        let feed = DesktopFeed(database: nil)
        await feed.reset()
        var demand = DesktopDemand()
        demand.detailed = true
        demand.processes = true
        let tick = DispatchTime.now()
        let baseline = try await feed.next(demand, scheduled: tick)
        precondition(baseline.cpu.state == .warmingUp && baseline.measuringProcesses)
        try await Task.sleep(for: .milliseconds(150))
        let first = try await feed.next(demand, scheduled: tick + 1)
        precondition(first.measuringProcesses)
        checkCPUHistory(first, after: baseline)
        try await Task.sleep(for: .milliseconds(150))
        let second = try await feed.next(demand, scheduled: tick + 2)
        // The slower process collector follows the planned slots. Timestamps
        // and CPU deltas still follow the actual, shorter test intervals.
        precondition(!second.measuringProcesses && second.cpu.revision == first.cpu.revision + 1)
        precondition(second.timestamp.timeIntervalSince(baseline.timestamp) < 1.5)
        checkCPUHistory(second, after: first)

        // Require a fresh CPU reading and a matching history timestamp at the
        // actual Dashboard cadence, independently of the shorter scheduling test.
        try await Task.sleep(for: .seconds(1))
        let live = try await feed.next(demand, scheduled: tick + 3)
        precondition(live.cpu.state == .ready && live.cpu.sampledAtMs != second.cpu.sampledAtMs)
        precondition(live.lines[.cpuTotal]?.last?.lastSampleDate == live.timestamp)
        await feed.flush()
    }

    // Mach can repeat its previous counters 150 ms later. A cached response
    // must neither invent a CPU reading nor give an earlier one a new time.
    private static func checkCPUHistory(_ sample: DesktopSample, after previous: DesktopSample) {
        precondition(sample.cpu.revision == previous.cpu.revision + 1)
        let latest = sample.lines[.cpuTotal]?.last
        if sample.cpu.sampledAtMs == previous.cpu.sampledAtMs {
            precondition(sample.cpu.state == previous.cpu.state)
            precondition(sample.cpu.percent == previous.cpu.percent)
            precondition(latest == previous.lines[.cpuTotal]?.last)
        } else {
            precondition(sample.cpu.state == .ready)
            precondition(latest?.lastSampleDate == sample.timestamp && latest?.last == sample.cpu.percent)
        }
    }
}
