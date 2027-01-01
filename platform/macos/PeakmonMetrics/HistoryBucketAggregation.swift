import Foundation

struct HistoryBucketKey: Hashable, Sendable {
    let kind: MetricKind
    let unit: MetricUnit
}

typealias HistoryBucketMap = [HistoryRange: [HistoryBucketKey: [Date: MetricHistoryBucket]]]

struct HistoryBucketRecord: Codable, Hashable, Sendable {
    let range: HistoryRange
    let bucket: MetricHistoryBucket
}

enum HistoryRetention {
    static func duration(for range: HistoryRange, maximumRetentionDuration: TimeInterval) -> TimeInterval {
        min(range.duration, maximumRetentionDuration)
    }

    static func cutoff(
        for range: HistoryRange,
        at now: Date,
        maximumRetentionDuration: TimeInterval,
    ) -> Date {
        now.addingTimeInterval(-duration(for: range, maximumRetentionDuration: maximumRetentionDuration))
    }

    static func bucketOverlapsRetention(
        startDate: Date,
        range: HistoryRange,
        at now: Date,
        maximumRetentionDuration: TimeInterval,
    ) -> Bool {
        let cutoff = cutoff(for: range, at: now, maximumRetentionDuration: maximumRetentionDuration)
        let bucketEnd = startDate.addingTimeInterval(range.bucketInterval)
        return bucketEnd > cutoff && startDate <= now
    }
}

struct HistoryBucketAggregation {
    private var bucketedSamples: HistoryBucketMap = Self.emptyBuckets()
    private var dirtyBuckets: HistoryBucketMap = Self.emptyBuckets()
    private var lastPrunedBucketsAt: Date?
    // Live samples are aligned at ingestion. Imported records must first
    // pass the same checks during a full prune before we can probe by time.
    private var aligned = true
    private var lastRetention: TimeInterval?
    private var newestWrite: Date?

    static func emptyBuckets() -> HistoryBucketMap {
        Dictionary(uniqueKeysWithValues: HistoryRange.allCases.map { ($0, [:]) })
    }

    mutating func replaceBuckets(_ buckets: HistoryBucketMap) {
        reset()
        bucketedSamples = Self.normalizedBuckets(buckets)
        aligned = false
    }

    mutating func reset() {
        self = Self()
    }

    /// Move the complete read cache to another actor without flattening,
    /// sorting, and rebuilding tens of thousands of bucket records.
    /// Swift dictionaries are copy-on-write, so resetting after the move
    /// keeps startup restoration effectively O(1) beyond the SQLite scan.
    mutating func takeBuckets() -> HistoryBucketMap {
        let buckets = bucketedSamples
        reset()
        return buckets
    }

    @discardableResult
    mutating func ingest(_ orderedSamples: [MetricSample]) -> Date? {
        guard let now = orderedSamples.last?.timestamp else { return nil }

        for sample in orderedSamples {
            // Late arrivals can precede the last retention boundary. The
            // next maintenance pass must then inspect the whole series.
            if let lastPrunedBucketsAt, sample.timestamp < lastPrunedBucketsAt { lastRetention = nil }
            newestWrite = max(newestWrite ?? sample.timestamp, sample.timestamp)
            let key = HistoryBucketKey(kind: sample.kind, unit: sample.unit)
            for range in HistoryRange.allCases {
                let start = range.bucketStart(for: sample.timestamp)
                let bucket: MetricHistoryBucket
                if let current = bucketedSamples[range]?[key]?[start] {
                    bucket = aggregate(current, with: sample)
                } else {
                    bucket = MetricHistoryBucket(
                        kind: key.kind, unit: key.unit, resolution: range.bucketInterval,
                        startDate: start, min: sample.value, avg: sample.value, max: sample.value,
                        last: sample.value, lastSampleDate: sample.timestamp, count: 1)
                }
                // Mutate through the nested subscripts to avoid copying a series.
                bucketedSamples[range, default: [:]][key, default: [:]][start] = bucket
                dirtyBuckets[range, default: [:]][key, default: [:]][start] = bucket
            }
        }

        return now
    }

    mutating func buckets(
        for kind: MetricKind? = nil,
        unit: MetricUnit? = nil,
        range: HistoryRange,
        now: Date,
        since: Date? = nil,
        maximumRetentionDuration: TimeInterval,
        pruneInterval: TimeInterval = 0,
    ) -> [MetricHistoryBucket] {
        pruneIfNeeded(
            at: now,
            maximumRetentionDuration: maximumRetentionDuration,
            interval: pruneInterval,
            force: false,
        )

        guard let perRange = bucketedSamples[range] else { return [] }
        // Select series before inspecting their samples. A live query may ask
        // for just the last 15 minutes of one of many retained hour series.
        let cutoff = HistoryRetention.cutoff(
            for: range, at: now, maximumRetentionDuration: maximumRetentionDuration)
        let start = cutoff.addingTimeInterval(-range.bucketInterval)
        let first = since ?? .distantPast
        func matches(_ bucket: MetricHistoryBucket) -> Bool {
            bucket.startDate > start && bucket.startDate <= now && bucket.lastSampleDate >= first
        }
        if let kind, let unit {
            let key = HistoryBucketKey(kind: kind, unit: unit)
            guard let series = perRange[key] else { return [] }
            // Look up a dense live window in time order without filtering
            // and sorting the entire hour. SQLite can round a sample to the
            // next second, so include the preceding slot and test its date.
            if aligned, range == .oneHour {
                let lower = range.bucketStart(for: max(first, cutoff)).addingTimeInterval(-1)
                let upper = range.bucketStart(for: now)
                if let span = Int(exactly: upper.timeIntervalSince(lower)),
                    span >= 0, span <= series.count * 2
                {
                    var result: [MetricHistoryBucket] = []
                    result.reserveCapacity(min(series.count, span + 1))
                    for second in 0...span {
                        if let bucket = series[lower.addingTimeInterval(Double(second))], matches(bucket) {
                            result.append(bucket)
                        }
                    }
                    return result
                }
            }
            return series.values.filter(matches).sorted { $0.startDate < $1.startDate }
        }
        return perRange.flatMap { key, buckets -> [MetricHistoryBucket] in
            guard kind == nil || key.kind == kind, unit == nil || key.unit == unit else { return [] }
            return buckets.values.filter(matches)
        }
        .sorted {
            if $0.startDate == $1.startDate {
                if $0.kind == $1.kind { return $0.unit.rawValue < $1.unit.rawValue }
                return $0.kind.rawValue < $1.kind.rawValue
            }
            return $0.startDate < $1.startDate
        }
    }

    mutating func pruneIfNeeded(
        at now: Date,
        maximumRetentionDuration: TimeInterval,
        interval: TimeInterval,
        force: Bool,
    ) {
        if !force, let lastPrunedBucketsAt, now.timeIntervalSince(lastPrunedBucketsAt) < interval {
            return
        }

        if !force, aligned, let previous = lastPrunedBucketsAt,
            lastRetention == maximumRetentionDuration, (newestWrite ?? now) <= now,
            (0...60).contains(now.timeIntervalSince(previous))
        {
            pruneElapsed(from: previous, to: now, maximumRetentionDuration: maximumRetentionDuration)
        } else {
            aligned = Self.pruneBuckets(
                &bucketedSamples, at: now, maximumRetentionDuration: maximumRetentionDuration)
            Self.pruneBuckets(
                &dirtyBuckets, at: now, maximumRetentionDuration: maximumRetentionDuration,
                matching: bucketedSamples)
        }
        lastPrunedBucketsAt = now
        lastRetention = maximumRetentionDuration
        newestWrite = nil
    }

    func hasDirtyBuckets() -> Bool {
        dirtyBuckets.values.contains { perRange in
            perRange.values.contains { !$0.isEmpty }
        }
    }

    func dirtyRecords() -> [HistoryBucketRecord] {
        Self.records(from: dirtyBuckets)
    }

    func allRecords() -> [HistoryBucketRecord] {
        Self.records(from: bucketedSamples)
    }

    mutating func clearDirtyBuckets() {
        dirtyBuckets = Self.emptyBuckets()
    }

    mutating func clearDirtyBuckets(matching records: [HistoryBucketRecord]) {
        for record in records {
            let key = HistoryBucketKey(kind: record.bucket.kind, unit: record.bucket.unit)
            let startDate = record.bucket.startDate
            guard dirtyBuckets[record.range]?[key]?[startDate] == record.bucket else { continue }

            dirtyBuckets[record.range]?[key]?[startDate] = nil
            if dirtyBuckets[record.range]?[key]?.isEmpty == true {
                dirtyBuckets[record.range]?[key] = nil
            }
        }
    }

    mutating func mergeBuckets(_ buckets: HistoryBucketMap) {
        aligned = false
        for range in HistoryRange.allCases {
            var perRange = bucketedSamples[range, default: [:]]
            for (key, buckets) in buckets[range, default: [:]] {
                var perSeries = perRange[key, default: [:]]
                for (startDate, bucket) in buckets where perSeries[startDate] == nil {
                    perSeries[startDate] = bucket
                }
                perRange[key] = perSeries
            }
            bucketedSamples[range] = perRange
        }
    }

    static func records(from buckets: HistoryBucketMap) -> [HistoryBucketRecord] {
        HistoryRange.allCases.flatMap { range in
            buckets[range, default: [:]]
                .values
                .flatMap(\.values)
                .sorted {
                    if $0.startDate == $1.startDate {
                        if $0.kind == $1.kind { return $0.unit.rawValue < $1.unit.rawValue }
                        return $0.kind.rawValue < $1.kind.rawValue
                    }
                    return $0.startDate < $1.startDate
                }
                .map { HistoryBucketRecord(range: range, bucket: $0) }
        }
    }

    static func buckets(from records: [HistoryBucketRecord]) -> HistoryBucketMap {
        var buckets = emptyBuckets()
        for record in records {
            let key = HistoryBucketKey(kind: record.bucket.kind, unit: record.bucket.unit)
            buckets[record.range, default: [:]][key, default: [:]][record.bucket.startDate] = record.bucket
        }
        return buckets
    }

    // The previous pass removed every older slot. With monotonic writes we
    // need only the slots whose ends have crossed the cutoff since then.
    private mutating func pruneElapsed(
        from previous: Date, to now: Date, maximumRetentionDuration: TimeInterval
    ) {
        for range in HistoryRange.allCases {
            let duration = HistoryRetention.duration(
                for: range, maximumRetentionDuration: maximumRetentionDuration)
            let first = range.bucketStart(for: previous.addingTimeInterval(-duration))
            let cutoff = now.addingTimeInterval(-duration)
            let width = range.bucketInterval
            guard first.addingTimeInterval(width) <= cutoff else { continue }
            let keys = Array(bucketedSamples[range, default: [:]].keys)
            // Bound the walk even when the wall clock is outside the range
            // where consecutive integer seconds are representable.
            for index in 0...60 {
                let date = first.addingTimeInterval(Double(index) * width)
                if date.addingTimeInterval(width) > cutoff { break }
                for key in keys {
                    bucketedSamples[range]?[key]?[date] = nil
                    dirtyBuckets[range]?[key]?[date] = nil
                }
            }
            for key in keys {
                if bucketedSamples[range]?[key]?.isEmpty == true { bucketedSamples[range]?[key] = nil }
                if dirtyBuckets[range]?[key]?.isEmpty == true { dirtyBuckets[range]?[key] = nil }
            }
        }
    }

    @discardableResult
    private static func pruneBuckets(
        _ buckets: inout HistoryBucketMap,
        at now: Date,
        maximumRetentionDuration: TimeInterval,
        matching current: HistoryBucketMap? = nil,
    ) -> Bool {
        var aligned = true
        for range in HistoryRange.allCases {
            let cutoff = HistoryRetention.cutoff(
                for: range, at: now, maximumRetentionDuration: maximumRetentionDuration)
            let width = range.bucketInterval
            // Snapshot only the series keys. Retaining the dictionary while deleting from it
            // would force a copy of every modified series on each maintenance pass.
            let keys = Array(buckets[range, default: [:]].keys)
            for key in keys {
                let expired = buckets[range, default: [:]][key, default: [:]].compactMap {
                    startDate, bucket -> Date? in
                    let end = startDate.addingTimeInterval(width)
                    guard end > cutoff, startDate <= now else { return startDate }
                    if let current {
                        if current[range]?[key]?[startDate] != bucket { return startDate }
                    } else if startDate != bucket.startDate || range.bucketStart(for: startDate) != startDate
                        || bucket.lastSampleDate > end
                    {
                        aligned = false
                    }
                    return nil
                }
                if expired.count == buckets[range]?[key]?.count {
                    buckets[range]?[key] = nil
                } else {
                    for date in expired {
                        buckets[range, default: [:]][key, default: [:]][date] = nil
                    }
                }
            }
        }
        return aligned
    }

    private func aggregate(_ bucket: MetricHistoryBucket, with sample: MetricSample) -> MetricHistoryBucket {
        let newCount = bucket.count + 1
        let isNewestSample = sample.timestamp >= bucket.lastSampleDate
        return MetricHistoryBucket(
            kind: bucket.kind,
            unit: bucket.unit,
            resolution: bucket.resolution,
            startDate: bucket.startDate,
            min: min(bucket.min, sample.value),
            avg: (bucket.avg * Double(bucket.count) + sample.value) / Double(newCount),
            max: max(bucket.max, sample.value),
            last: isNewestSample ? sample.value : bucket.last,
            lastSampleDate: isNewestSample ? sample.timestamp : bucket.lastSampleDate,
            count: newCount,
        )
    }

    private static func normalizedBuckets(_ buckets: HistoryBucketMap) -> HistoryBucketMap {
        var normalized = emptyBuckets()
        for range in HistoryRange.allCases {
            normalized[range] = buckets[range, default: [:]]
        }
        return normalized
    }
}
