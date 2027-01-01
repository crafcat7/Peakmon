import Foundation
import IOKit
import PeakmonMetrics

/// Samples the busiest GPU. Renderer and tiler counters can miss compute work.
package actor GPUCollector: ResettableMetricCollector {
    private var entries: [io_registry_entry_t] = []
    private var tracker = GPUProcessTracker()

    package init() {}

    deinit {
        for entry in entries { IOObjectRelease(entry) }
    }

    package func collect() -> [MetricSample] {
        if entries.isEmpty { refresh() }
        // A device may have gone offline since the last poll.
        var stats = busiest()
        if stats == nil {
            refresh()
            stats = busiest()
        }
        guard let stats else { return [] }
        let now = Date.now
        let usage = MetricSample(kind: .gpuUtilization, unit: .percent, value: stats.percent, timestamp: now)
        guard let bytes = stats.bytes, bytes > 0 else { return [usage] }
        return [usage, MetricSample(kind: .gpuMemoryInUse, unit: .bytes, value: bytes, timestamp: now)]
    }

    package func reset() {
        resetProcesses()
        releaseEntries()
    }

    package func collectProcesses() -> [Int32: ProcessGPUUsage] {
        if entries.isEmpty { refresh() }
        return tracker.collect(from: entries)
    }

    package func resetProcesses() {
        tracker = GPUProcessTracker()
    }

    private func refresh() {
        releaseEntries()
        guard let matching = IOServiceMatching("IOAccelerator") else { return }
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS
        else { return }
        defer { IOObjectRelease(iterator) }
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            entries.append(entry)
        }
    }

    private func releaseEntries() {
        for entry in entries { IOObjectRelease(entry) }
        entries.removeAll(keepingCapacity: true)
    }

    private func busiest() -> (percent: Double, bytes: Double?)? {
        var best: (percent: Double, bytes: Double?)?
        for entry in entries {
            // Read the two properties in place. Bridging the driver dictionary
            // to Swift would copy and validate every unrelated statistic.
            guard let stats = IORegistryEntryCreateCFProperty(
                entry, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0
            )?.takeRetainedValue() as? NSDictionary,
                let usage = Self.percent(stats["Device Utilization %"]),
                usage > (best?.percent ?? -1)
            else { continue }
            best = (usage, (stats["In use system memory"] as? NSNumber)?.doubleValue)
        }
        return best
    }

    static func percent(_ raw: Any?) -> Double? {
        guard let n = raw as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(),
            (0...100).contains(n.doubleValue)
        else { return nil }
        return n.doubleValue
    }
}
