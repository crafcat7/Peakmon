import Darwin
import Foundation
import IOKit
import PeakmonMetrics

/// Volume capacity changes slowly. Query it independently of the I/O sampling clock.
package struct DiskCollector: MetricCollector {
    private var cached: (atMs: UInt64, volume: Volume, used: Double)?

    package init() {}

    package func collect() async throws -> [MetricSample] {
        guard let (used, total) = Self.rootVolumeUsage() else { return [] }
        return [
            MetricSample(kind: .diskUsed, unit: .bytes, value: used),
            MetricSample(kind: .diskTotal, unit: .bytes, value: total),
        ]
    }

    // MARK: - Startup volume

    struct Volume: Sendable {
        let uuid: String
        let total: Int
        let free: Int
    }

    /// Probe the startup volume on every capacity tick. Ordinary free space
    /// is only an invalidation signal, never a substitute for reclaimable space.
    package mutating func poll(atMs: UInt64) -> (used: Double, total: Double)? {
        let root = URL(fileURLWithPath: "/", isDirectory: true)
        guard
            let values = try? root.resourceValues(forKeys: [
                .volumeUUIDStringKey, .volumeTotalCapacityKey, .volumeAvailableCapacityKey,
            ]), let uuid = values.volumeUUIDString, !uuid.isEmpty,
            let total = values.volumeTotalCapacity, let free = values.volumeAvailableCapacity,
            total > 0, free >= 0, free <= total
        else {
            cached = nil
            return Self.rootVolumeUsage()
        }
        return poll(
            atMs: atMs, volume: Volume(uuid: uuid, total: total, free: free),
            read: Self.rootVolumeUsage)
    }

    mutating func poll(
        atMs: UInt64, volume: Volume, read: () -> (used: Double, total: Double)?
    ) -> (used: Double, total: Double)? {
        // CacheDelete can change independently of free blocks. Bound reuse
        // from the last full query, even when the volume looks unchanged.
        if let cached, atMs >= cached.atMs, atMs - cached.atMs < 9_000,
            volume.uuid == cached.volume.uuid, volume.total == cached.volume.total
        {
            let used = cached.used
            let change = Double(cached.volume.free - volume.free)
            // A 5 MB boundary includes every rounding and unit transition for
            // two-decimal GB/TB labels. Compare to the full read, not the last probe.
            let offset = used.truncatingRemainder(dividingBy: 5_000_000)
            if used >= 1_000_000_000,
                change == 0 || (change > -offset && change < 5_000_000 - offset && offset > 0)
            {
                return (used, Double(volume.total))
            }
        }
        cached = nil
        guard let result = read() else { return nil }
        if result.total == Double(volume.total) { cached = (atMs, volume, result.used) }
        return result
    }

    private static func rootVolumeUsage() -> (used: Double, total: Double)? {
        // The volume's ordinary free-block count excludes space macOS can reclaim.
        // Query both values together, with a fresh URL for each full read.
        let root = URL(fileURLWithPath: "/", isDirectory: true)
        guard
            let volume = try? root.resourceValues(forKeys: [
                .volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey,
            ])
        else { return nil }
        return usage(
            total: volume.volumeTotalCapacity, available: volume.volumeAvailableCapacityForImportantUsage)
    }

    static func usage(total: Int?, available: Int64?) -> (used: Double, total: Double)? {
        guard let total, total > 0, let available, available >= 0, available <= Int64(total) else {
            return nil
        }
        return (Double(Int64(total) - available), Double(total))
    }
}

/// Cumulative bytes, shared by the block driver and task accounting adapters.
struct DiskBytes: Sendable, Equatable {
    let read: UInt64
    let write: UInt64

    func delta(from old: Self) -> Self? {
        guard read >= old.read, write >= old.write else { return nil }
        return Self(read: read - old.read, write: write - old.write)
    }

    func rates(from start: UInt64, to end: UInt64) -> (read: Double, write: Double)? {
        guard end > start, end - start <= 10_000_000_000 else { return nil }
        let seconds = Double(end - start) / 1_000_000_000
        return (Double(read) / seconds, Double(write) / seconds)
    }
}

/// Sample the IOBlockStorageDriver layer once per host poll, never once per APFS volume.
package actor DiskThroughputCollector: ResettableMetricCollector {
    private var previous: (counts: [UInt64: DiskBytes], at: UInt64)?

    package init() {}

    package func collect() async throws -> [MetricSample] {
        let snapshot = Self.counters()
        return observe(snapshot, at: clock_gettime_nsec_np(CLOCK_MONOTONIC))
    }

    package func reset() {
        previous = nil
    }

    func observe(_ counts: [UInt64: DiskBytes]?, at now: UInt64) -> [MetricSample] {
        guard let counts, !counts.isEmpty else {
            reset()
            return []
        }
        defer { previous = (counts, now) }
        guard let previous, previous.counts.count == counts.count else { return [] }
        // A mount or a driver reset can be hidden by growth on another device.
        // Only compare two complete snapshots of the same registry entries.
        var read: UInt64 = 0
        var write: UInt64 = 0
        for (id, current) in counts {
            guard let old = previous.counts[id], let delta = current.delta(from: old),
                delta.read <= UInt64.max - read, delta.write <= UInt64.max - write
            else { return [] }
            read += delta.read
            write += delta.write
        }
        guard let rates = DiskBytes(read: read, write: write).rates(from: previous.at, to: now) else {
            return []
        }
        return [
            MetricSample(kind: .diskReadRate, unit: .bytesPerSecond, value: rates.read),
            MetricSample(kind: .diskWriteRate, unit: .bytesPerSecond, value: rates.write),
        ]
    }

    static func counters() -> [UInt64: DiskBytes]? {
        guard let matching = IOServiceMatching("IOBlockStorageDriver") else { return nil }
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS
        else { return nil }
        defer { IOObjectRelease(iterator) }

        var counts: [UInt64: DiskBytes] = [:]
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            var id: UInt64 = 0
            guard IORegistryEntryGetRegistryEntryID(service, &id) == KERN_SUCCESS,
                let stats = IORegistryEntryCreateCFProperty(
                    service, "Statistics" as CFString, kCFAllocatorDefault, 0
                )?.takeRetainedValue() as? NSDictionary,
                let read = stats["Bytes (Read)"] as? UInt64,
                let write = stats["Bytes (Write)"] as? UInt64
            else { return nil }
            counts[id] = DiskBytes(read: read, write: write)
        }
        return IOIteratorIsValid(iterator) != 0 ? counts : nil
    }
}
