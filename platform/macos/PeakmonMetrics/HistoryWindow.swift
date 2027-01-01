import Foundation

/// A query spans a fixed retention range. Fitting the plot never changes that
/// query or its statistics. Only the horizontal viewport is shortened.
public struct HistoryWindow: Sendable {
    public let buckets: [MetricHistoryBucket]
    package let start: Date
    package let end: Date
    package let canFit: Bool
    package let fitted: Bool
    public let minimum: Double?
    public let mean: Double?
    public let peak: Double?
    package let count: Int
    package var duration: TimeInterval { end.timeIntervalSince(start) }

    public init(_ rows: [MetricHistoryBucket], range: HistoryRange, now: Date, fit: Bool) {
        let cutoff = now.addingTimeInterval(-range.duration)
        let valid = { (row: MetricHistoryBucket) in
            guard row.count > 0, (cutoff...now).contains(row.lastSampleDate) else { return false }
            guard row.kind == .memoryPressureLevel else { return true }
            return MemoryPressureLevel(rawValue: row.last) != nil
                && MemoryPressureLevel(rawValue: row.min) != nil
                && MemoryPressureLevel(rawValue: row.max) != nil
        }
        // Preserve the store's buffer when it already falls within the requested range.
        let samples = rows.allSatisfy(valid) ? rows : rows.filter(valid)
        buckets = samples
        var n = 0
        var average = 0.0
        var low = Double.infinity
        var high = -Double.infinity
        for sample in samples {
            n += sample.count
            average += (sample.avg - average) * (Double(sample.count) / Double(n))
            low = min(low, sample.min)
            high = max(high, sample.max)
        }
        count = n
        minimum = n == 0 ? nil : low
        mean = n == 0 || samples.first?.kind == .memoryPressureLevel ? nil : average
        peak = n == 0 ? nil : high

        let first = samples.first?.startDate ?? cutoff
        let last = samples.last?.lastSampleDate ?? now
        let interval = max(60, range.bucketInterval * 5, last.timeIntervalSince(first))
        canFit = samples.count > 1 && interval < range.duration * 0.85
        fitted = canFit && fit
        if fitted {
            end = max(last, cutoff.addingTimeInterval(interval))
            start = end.addingTimeInterval(-interval)
        } else {
            end = now
            start = cutoff
        }
    }

    /// The hover cursor may land in a sleep or collection gap.
    package func bucket(at date: Date, tolerance: TimeInterval) -> MetricHistoryBucket? {
        var left = 0
        var right = buckets.count
        while left < right {
            let mid = (left + right) / 2
            if buckets[mid].lastSampleDate < date { left = mid + 1 } else { right = mid }
        }
        let candidates = buckets[max(0, left - 1)..<min(left + 1, buckets.count)]
        let nearest = candidates.min {
            abs($0.lastSampleDate.timeIntervalSince(date)) < abs($1.lastSampleDate.timeIntervalSince(date))
        }
        guard let nearest, abs(nearest.lastSampleDate.timeIntervalSince(date)) <= tolerance else {
            return nil
        }
        return nearest
    }
}
