import Foundation
import SQLite3
import Testing

@testable import PeakmonMetrics

@Suite("HistoryRecorder")
struct HistoryRecorderTests {
    @Test
    func liveRangeFiltersBeforeReturningOrderedBuckets() async {
        let store = HistoryStore()
        let now = Date(timeIntervalSinceReferenceDate: 3600.25)
        let samples = [0.0, 1, 900, 901].flatMap { seconds in
            [MetricKind.cpuTotal, .netInRate].map { kind in
                MetricSample(
                    kind: kind, unit: kind.unit, value: seconds, timestamp: now.addingTimeInterval(-seconds))
            }
        }
        await store.ingest(samples)
        let start = now.addingTimeInterval(-900)
        let window = await store.buckets(
            for: .cpuTotal, unit: .percent, range: .oneHour, now: now, since: start)
        #expect(window.map(\.last) == [900, 1, 0])
        let all = await store.buckets(range: .oneHour, now: now)
        #expect(all.count == 8)
        let network = await store.buckets(unit: .bytesPerSecond, range: .oneHour, now: now, since: start)
        #expect(network.map(\.last) == [900, 1, 0])
    }

    @Test
    func liveWindowsMatchOrderedHistoryWithGapsAndLateSamples() {
        var aggregation = HistoryBucketAggregation()
        let now = Date(timeIntervalSinceReferenceDate: 120.75)
        func sample(_ kind: MetricKind, age: Double) -> MetricSample {
            MetricSample(kind: kind, unit: kind.unit, value: age, timestamp: now.addingTimeInterval(-age))
        }
        for second in (0...1200).reversed() where !(270...280).contains(second) {
            aggregation.ingest([sample(.cpuTotal, age: Double(second))])
            if second.isMultiple(of: 45) {
                aggregation.ingest([sample(.gpuUtilization, age: Double(second))])
            }
        }
        // The last received value is older than the preceding sample in the same bucket.
        aggregation.ingest([sample(.cpuTotal, age: 59.9), sample(.cpuTotal, age: 60.2)])
        let rows = aggregation.allRecords().filter { $0.range == .oneHour }.map(\.bucket)
        for kind in [MetricKind.cpuTotal, .gpuUtilization] {
            for span in [900.0, 60, 300, 59.9, 59.8, 0, -1, 900] {
                let since = now.addingTimeInterval(-span)
                let actual = aggregation.buckets(
                    for: kind, unit: kind.unit, range: .oneHour, now: now, since: since,
                    maximumRetentionDuration: HistoryRange.maximumDuration, pruneInterval: 10)
                let expected = rows.filter { $0.kind == kind && $0.lastSampleDate >= since }
                #expect(actual == expected)
            }
        }
    }

    @Test
    func liveWindowsRetainRoundedAndUnalignedRestoredDates() {
        let now = Date(timeIntervalSinceReferenceDate: 180)
        let since = now.addingTimeInterval(-60)
        func record(_ start: Double, last: Double) -> HistoryBucketRecord {
            let bucket = MetricHistoryBucket(
                kind: .cpuTotal, unit: .percent, resolution: 1,
                startDate: Date(timeIntervalSinceReferenceDate: start),
                min: start, avg: start, max: start, last: start,
                lastSampleDate: Date(timeIntervalSinceReferenceDate: last), count: 1)
            return HistoryBucketRecord(range: .oneHour, bucket: bucket)
        }
        var records = (119...180).map { record(Double($0), last: Double($0)) }
        records[0] = record(119, last: 120)  // SQLite rounded up to the next second.
        for extra in [record(116, last: 120), record(121.25, last: 121.5)] {
            var aggregation = HistoryBucketAggregation()
            aggregation.replaceBuckets(HistoryBucketAggregation.buckets(from: records))
            let rounded = aggregation.buckets(
                for: .cpuTotal, unit: .percent, range: .oneHour, now: now, since: since,
                maximumRetentionDuration: 3600, pruneInterval: 10)
            #expect(rounded == records.map(\.bucket))
            aggregation.mergeBuckets(HistoryBucketAggregation.buckets(from: [extra]))
            let expected = (records + [extra]).map(\.bucket).sorted { $0.startDate < $1.startDate }
            for interval in [10.0, 0] {
                let actual = aggregation.buckets(
                    for: .cpuTotal, unit: .percent, range: .oneHour, now: now, since: since,
                    maximumRetentionDuration: 3600, pruneInterval: interval)
                #expect(actual == expected)
            }
        }
    }

    @Test
    func elapsedPruningMatchesFullMaintenanceAcrossRanges() {
        var live = HistoryBucketAggregation()
        var reference = HistoryBucketAggregation()
        let origin = Date(timeIntervalSinceReferenceDate: 7200.75)
        func ingest(_ seconds: Double) {
            let sample = MetricSample(
                kind: .cpuTotal, unit: .percent, value: seconds,
                timestamp: origin.addingTimeInterval(seconds))
            live.ingest([sample])
            reference.ingest([sample])
        }
        func check(_ seconds: Double, retention: Double = 180) {
            let now = origin.addingTimeInterval(seconds)
            live.pruneIfNeeded(at: now, maximumRetentionDuration: retention, interval: 0, force: false)
            reference.pruneIfNeeded(at: now, maximumRetentionDuration: retention, interval: 0, force: true)
            #expect(live.allRecords() == reference.allRecords())
            #expect(live.dirtyRecords() == reference.dirtyRecords())
        }
        for second in -250...0 { ingest(Double(second)) }
        check(0)
        let pending = live.dirtyRecords()
        ingest(0.1)
        live.clearDirtyBuckets(matching: pending)
        reference.clearDirtyBuckets(matching: pending)
        for second in [1.0, 11, 22, 60, 120] {
            ingest(second)
            check(second)
        }
        ingest(-300)  // Outside the previous retention boundary.
        check(130)
        ingest(160)  // A future timestamp must not survive a clock correction.
        check(140)
        check(150, retention: 90)
        check(210, retention: 90)
        check(600)
        #expect(live.allRecords().isEmpty && !live.hasDirtyBuckets())
    }

    @Test
    func oneHourBucketsUseFineGrainAggregation() async throws {
        let store = HistoryStore()
        let now = Date(timeIntervalSince1970: 200_000)
        let samples = (0..<1300).map { offset in
            MetricSample(
                kind: .cpuTotal,
                unit: .percent,
                value: Double(offset),
                timestamp: now.addingTimeInterval(Double(offset)),
            )
        }

        await store.ingest(samples)
        let buckets = await store.buckets(
            for: .cpuTotal,
            unit: .percent,
            range: .oneHour,
            now: now.addingTimeInterval(1_300),
        )

        #expect(buckets.count == 1300)
        #expect(buckets.first?.resolution == 1)
        #expect(buckets.first?.count == 1)
        #expect(buckets.first?.min == 0)
        #expect(buckets.last?.max == 1299)
    }

    @Test
    func longRangeBucketsAggregateByTime() async throws {
        let store = HistoryStore()
        let now = Date(timeIntervalSince1970: 400_000)
        let samples = (0..<1300).map { offset in
            MetricSample(
                kind: .memoryUsed,
                unit: .bytes,
                value: 1000,
                timestamp: now.addingTimeInterval(Double(offset)),
            )
        }

        await store.ingest(samples)
        let sixHour = await store.buckets(
            for: .memoryUsed,
            unit: .bytes,
            range: .sixHours,
            now: now.addingTimeInterval(1_300),
        )
        let day = await store.buckets(
            for: .memoryUsed,
            unit: .bytes,
            range: .twentyFourHours,
            now: now.addingTimeInterval(1_300),
        )

        let firstOffsetSample = now
        let lastOffsetSample = now.addingTimeInterval(1_299)
        let firstSixHourBucket = HistoryRange.sixHours.bucketStart(for: firstOffsetSample)
        let lastSixHourBucket = HistoryRange.sixHours.bucketStart(for: lastOffsetSample)
        let expectedSixHourBucketCount =
            Int(
                (lastSixHourBucket.timeIntervalSince(firstSixHourBucket) / 10).rounded(.towardZero),
            ) + 1
        let firstDayBucket = HistoryRange.twentyFourHours.bucketStart(for: firstOffsetSample)
        let lastDayBucket = HistoryRange.twentyFourHours.bucketStart(for: lastOffsetSample)
        let expectedDayBucketCount =
            Int(
                (lastDayBucket.timeIntervalSince(firstDayBucket) / 60).rounded(.towardZero),
            ) + 1

        #expect(sixHour.count == expectedSixHourBucketCount)
        #expect(sixHour.allSatisfy { $0.resolution == 10 })
        #expect(sixHour.allSatisfy { $0.count > 0 && $0.count <= 10 })

        #expect(day.count == expectedDayBucketCount)
        #expect(day.allSatisfy { $0.resolution == 60 })
        #expect(day.allSatisfy { $0.count > 0 && $0.count <= 60 })
    }

    @Test
    func aggregationEngineOwnsBucketRetentionAndDirtyRecords() async throws {
        var aggregation = HistoryBucketAggregation()
        let now = Date(timeIntervalSince1970: 450_000)
        let samples = [
            MetricSample(
                kind: .cpuTotal,
                unit: .percent,
                value: 99,
                timestamp: now.addingTimeInterval(-3_700),
            ),
            MetricSample(
                kind: .cpuTotal,
                unit: .percent,
                value: 20,
                timestamp: now.addingTimeInterval(-5),
            ),
            MetricSample(
                kind: .cpuTotal,
                unit: .percent,
                value: 30,
                timestamp: now,
            ),
        ]

        aggregation.ingest(samples)
        let oneHourBuckets = aggregation.buckets(
            for: .cpuTotal,
            unit: .percent,
            range: .oneHour,
            now: now,
            maximumRetentionDuration: HistoryRange.maximumDuration,
        )
        let sixHourBuckets = aggregation.buckets(
            for: .cpuTotal,
            unit: .percent,
            range: .sixHours,
            now: now,
            maximumRetentionDuration: HistoryRange.maximumDuration,
        )

        #expect(oneHourBuckets.count == 2)
        #expect(oneHourBuckets.map(\.last) == [20, 30])
        #expect(sixHourBuckets.contains { $0.max == 99 })
        #expect(
            aggregation.dirtyRecords().allSatisfy { record in
                record.range != .oneHour || record.bucket.max != 99
            })

        aggregation.clearDirtyBuckets()
        #expect(!aggregation.hasDirtyBuckets())
    }

    @Test
    func pruningKeepsOverlappingBucketsAndNewDirtyWritesAcrossRanges() {
        let now = Date(timeIntervalSinceReferenceDate: 7200.75)
        var aggregation = HistoryBucketAggregation()
        func sample(_ kind: MetricKind, at time: TimeInterval, value: Double) -> MetricSample {
            MetricSample(
                kind: kind, unit: kind.unit, value: value,
                timestamp: Date(timeIntervalSinceReferenceDate: time))
        }
        aggregation.ingest([
            sample(.cpuTotal, at: 0, value: 1),
            sample(.gpuUtilization, at: 3599.75, value: 2),
            sample(.netInRate, at: 3600.25, value: 3),
            sample(.cpuTotal, at: 7200.25, value: 4),
            sample(.cpuTotal, at: 7320, value: 5),
        ])
        aggregation.pruneIfNeeded(at: now, maximumRetentionDuration: 3600, interval: 10, force: true)

        let pending = aggregation.dirtyRecords()
        #expect(pending.count == 2 * HistoryRange.allCases.count)
        #expect(pending.allSatisfy { $0.bucket.last == 3 || $0.bucket.last == 4 })
        #expect(aggregation.allRecords().map(\.bucket) == pending.map(\.bucket))

        // A save that started before another sample arrived must not clear the updated bucket.
        aggregation.ingest([sample(.cpuTotal, at: 7200.5, value: 6)])
        aggregation.clearDirtyBuckets(matching: pending)
        let dirty = aggregation.dirtyRecords()
        #expect(dirty.map(\.range) == HistoryRange.allCases)
        #expect(dirty.allSatisfy { $0.bucket.count == 2 && $0.bucket.avg == 5 && $0.bucket.last == 6 })

        aggregation.pruneIfNeeded(
            at: now.addingTimeInterval(3800), maximumRetentionDuration: 3600, interval: 10, force: true)
        #expect(!aggregation.hasDirtyBuckets())
        let empty = aggregation.takeBuckets()
        #expect(empty.count == HistoryRange.allCases.count)
        #expect(empty.values.allSatisfy { $0.isEmpty })
    }

    @Test
    func dashboardHistoryKeepsMetricScopeGapsAndEvents() async throws {
        let recorder = HistoryRecorder()
        let now = Date(timeIntervalSince1970: 470_000)
        await recorder.ingest([
            MetricSample(kind: .powerSystem, unit: .watts, value: 17, timestamp: now),
            MetricSample(kind: .cpuTotal, unit: .percent, value: 92, timestamp: now),
            MetricSample(kind: .cpuTotal, unit: .percent, value: 92, timestamp: now.addingTimeInterval(6)),
        ])

        // Exercise the same filtered query and chart window as DesktopFeed and SceneInput.
        let end = now.addingTimeInterval(7)
        let rows = await recorder.buckets(for: .cpuTotal, unit: .percent, range: .oneHour, now: end)
        let cpu = HistoryWindow(rows, range: .oneHour, now: end, fit: false)
        let power = await recorder.buckets(for: .powerSystem, unit: .watts, range: .oneHour, now: end)
        let all = await recorder.buckets(range: .oneHour, now: end)
        let events = await recorder.anomalies(in: .oneHour, at: end)

        #expect(power.count == 1)
        #expect(power.first?.kind == .powerSystem)
        #expect(power.last?.last == 17)
        #expect(all.last { $0.kind == .powerSystem }?.last == 17)
        #expect(cpu.count == 2)
        #expect(cpu.buckets.allSatisfy { $0.kind == .cpuTotal })
        let first = try #require(cpu.buckets.first)
        let last = try #require(cpu.buckets.last)
        let covered = cpu.buckets.reduce(0.0) { $0 + $1.resolution }
        #expect(abs(covered / cpu.duration - 2.0 / 3600.0) < 0.0001)
        #expect(last.startDate.timeIntervalSince(first.startDate) - first.resolution == 5)
        #expect(cpu.bucket(at: now.addingTimeInterval(3), tolerance: 1) == nil)
        #expect(end.timeIntervalSince(last.lastSampleDate) == 1)
        let cpuEvents = events.filter { $0.metricKind == .cpuTotal }
        #expect(cpuEvents.count == 1)
        #expect(cpuEvents.first?.kind == .cpuSustainedHigh)
        #expect(!events.contains { $0.metricKind == .fanLeftRPM || $0.metricKind == .fanRightRPM })
    }

    @Test
    func sleepDoesNotCountAsSustainedLoad() async {
        let recorder = HistoryRecorder()
        let start = Date(timeIntervalSince1970: 500_000)
        let wake = start.addingTimeInterval(10 * 3600)
        func burst(_ date: Date) -> [MetricSample] {
            (0...6).map {
                MetricSample(
                    kind: .cpuTotal, unit: .percent, value: 95, timestamp: date.addingTimeInterval(Double($0))
                )
            }
        }
        await recorder.ingest(burst(start))
        let stale = await recorder.anomalies(in: .twentyFourHours, at: wake)
        #expect(stale.first?.endDate == start.addingTimeInterval(6))
        await recorder.ingest(burst(wake))
        let recent = await recorder.anomalies(in: .oneHour, at: wake.addingTimeInterval(6))
        let all = await recorder.anomalies(in: .twentyFourHours, at: wake.addingTimeInterval(6))
        #expect(recent.count == 1 && recent.first?.startDate == wake)
        #expect(all.count == 2 && all.first?.endDate == start.addingTimeInterval(6))
    }

    @Test
    func anomalyEventsGenerateAndMerge() async throws {
        let recorder = HistoryRecorder()
        let now = Date(timeIntervalSince1970: 500_000)
        let cpuBurst = (0..<6).map { offset in
            MetricSample(
                kind: .cpuTotal,
                unit: .percent,
                value: 92,
                timestamp: now.addingTimeInterval(Double(offset)),
            )
        }
        let cpuReset = [
            MetricSample(
                kind: .cpuTotal,
                unit: .percent,
                value: 40,
                timestamp: now.addingTimeInterval(6),
            )
        ]
        let cpuBurstTwo = (20..<26).map { offset in
            MetricSample(
                kind: .cpuTotal,
                unit: .percent,
                value: 97,
                timestamp: now.addingTimeInterval(Double(offset)),
            )
        }
        let cpuClose = [
            MetricSample(
                kind: .cpuTotal,
                unit: .percent,
                value: 40,
                timestamp: now.addingTimeInterval(26),
            )
        ]
        let memoryPressure = (40..<46).map { offset in
            MetricSample(
                kind: .memoryPressureLevel,
                unit: .count,
                value: 4,
                timestamp: now.addingTimeInterval(Double(offset)),
            )
        }
        let memoryClose = [
            MetricSample(
                kind: .memoryPressureLevel,
                unit: .count,
                value: 1,
                timestamp: now.addingTimeInterval(46),
            )
        ]

        await recorder.ingest(cpuBurst)
        await recorder.ingest(cpuReset)
        await recorder.ingest(cpuBurstTwo)
        await recorder.ingest(cpuClose)
        await recorder.ingest(memoryPressure)
        await recorder.ingest(memoryClose)

        let events = await recorder.anomalies(in: .oneHour, at: now.addingTimeInterval(46))
        let cpuEvents = events.filter { $0.kind == .cpuSustainedHigh }
        let memoryEvents = events.filter { $0.kind == .memoryPressure }
        #expect(cpuEvents.count == 1)
        #expect(memoryEvents.count == 1)
        #expect(cpuEvents[0].startDate == now)
        #expect(cpuEvents[0].endDate == now.addingTimeInterval(25))
        #expect(cpuEvents[0].severity == .high)
        #expect(cpuEvents[0].peakValue == 97)
        #expect(memoryEvents[0].severity == .high)
        #expect(memoryEvents[0].peakValue == 4)
    }

    @Test
    func openAnomalyIsQueryableAfterMinimumDuration() async throws {
        let recorder = HistoryRecorder()
        let now = Date(timeIntervalSince1970: 550_000)
        let cpuBurst = (0..<8).map { offset in
            MetricSample(
                kind: .cpuTotal,
                unit: .percent,
                value: 88,
                timestamp: now.addingTimeInterval(Double(offset)),
            )
        }

        await recorder.ingest(cpuBurst)

        let events = await recorder.anomalies(in: .oneHour, at: now.addingTimeInterval(8))
        #expect(events.count == 1)
        #expect(events[0].kind == .cpuSustainedHigh)
        #expect(events[0].endDate == now.addingTimeInterval(8))
        #expect(events[0].severity == .medium)
    }

    @Test
    func anomalyKeepsStableIdentityAndOneTimeProcessContext() async throws {
        let recorder = HistoryRecorder()
        let now = Date(timeIntervalSince1970: 560_000)
        let cpuBurst = (0..<8).map { offset in
            MetricSample(
                kind: .cpuTotal,
                unit: .percent,
                value: 90,
                timestamp: now.addingTimeInterval(Double(offset)),
            )
        }
        await recorder.ingest(cpuBurst)

        let first = await recorder.anomalies(in: .oneHour, at: now.addingTimeInterval(8))
        let second = await recorder.anomalies(in: .oneHour, at: now.addingTimeInterval(9))
        #expect(first.count == 1)
        #expect(second.first?.id == first.first?.id)

        let process = AnomalyProcess(
            pid: 42,
            name: "Example",
            cpuPercent: 120,
            memoryBytes: 512 * 1_024 * 1_024,
        )
        let eventID = try #require(first.first?.id)
        #expect(await recorder.attachProcesses([process], to: eventID))
        #expect(!(await recorder.attachProcesses([process], to: eventID)))

        await recorder.ingest([
            MetricSample(
                kind: .cpuTotal,
                unit: .percent,
                value: 20,
                timestamp: now.addingTimeInterval(10),
            )
        ])
        let closed = await recorder.anomalies(in: .oneHour, at: now.addingTimeInterval(10))
        #expect(closed.first?.id == eventID)
        #expect(closed.first?.processes == [process])
    }

    @Test
    func defaultRecorderRecordsDiagnosticHistoryMetrics() async throws {
        let recorder = HistoryRecorder()
        let now = Date(timeIntervalSince1970: 575_000)
        let recordedSamples: [(MetricKind, MetricUnit, Double)] = [
            (.cpuTotal, .percent, 40),
            (.memoryUsed, .bytes, 8_000_000_000),
            (.memoryWired, .bytes, 2_000_000_000),
            (.memoryCompressed, .bytes, 1_000_000_000),
            (.memorySwapUsed, .bytes, 512_000_000),
            (.memoryUsedPercent, .percent, 58),
            (.memoryPressureLevel, .count, 1),
            (.batteryTemperature, .celsius, 34),
            (.gpuUtilization, .percent, 80),
            (.powerSystem, .watts, 24),
            (.powerCPUSupply, .watts, 6.5),
            (.powerDRAMSupply, .watts, 4),
            (.powerDisplayBacklight, .watts, 1),
            (.powerGPUClusters, .watts, 5),
            (.powerGPUShared, .watts, 0.5),
            (.diskReadRate, .bytesPerSecond, 4096),
            (.diskWriteRate, .bytesPerSecond, 2048),
            (.netInRate, .bytesPerSecond, 8192),
            (.netOutRate, .bytesPerSecond, 1024),
            (.thermalCPU, .celsius, 72),
            (.thermalGPU, .celsius, 68),
            (.fanLeftRPM, .rpm, 1400),
            (.fanRightRPM, .rpm, 1320),
        ]
        let ignoredSamples: [(MetricKind, MetricUnit, Double)] = [
            (.diskUsed, .bytes, 512_000),
            (.gpuMemoryInUse, .bytes, 256_000),
            (.batteryCycleCount, .count, 120),
            // Retired IOReport channels must not enter new history.
            (.powerPackage, .watts, 18),
            (.powerCPU, .watts, 6),
            (.powerGPU, .watts, 7),
            (.powerDRAM, .watts, 3),
            (.powerDisplay, .watts, 2),
        ]
        let samples = (recordedSamples + ignoredSamples).map { kind, unit, value in
            MetricSample(kind: kind, unit: unit, value: value, timestamp: now)
        }

        await recorder.ingest(samples)

        #expect(HistoryRecorder.defaultRecordedKinds == Set(recordedSamples.map { $0.0 }))

        for (kind, unit, _) in recordedSamples {
            let buckets = await recorder.buckets(
                for: kind,
                unit: unit,
                range: .oneHour,
                now: now.addingTimeInterval(7),
            )
            #expect(buckets.count == 1)
        }

        for (kind, unit, _) in ignoredSamples {
            let buckets = await recorder.buckets(
                for: kind,
                unit: unit,
                range: .oneHour,
                now: now.addingTimeInterval(7),
            )
            #expect(buckets.isEmpty)
        }
    }

    @Test
    func thermalAnomalyGeneratesAfterSustainedHighTemperature() async throws {
        let recorder = HistoryRecorder()
        let now = Date(timeIntervalSince1970: 575_100)
        let hotSamples = (0..<7).map { offset in
            MetricSample(
                kind: .thermalCPU,
                unit: .celsius,
                value: 92,
                timestamp: now.addingTimeInterval(Double(offset)),
            )
        }
        let coolSample = MetricSample(
            kind: .thermalCPU,
            unit: .celsius,
            value: 65,
            timestamp: now.addingTimeInterval(7),
        )

        await recorder.ingest(hotSamples + [coolSample])

        let events = await recorder.anomalies(in: .oneHour, at: now.addingTimeInterval(7))
        #expect(events.count == 1)
        #expect(events[0].kind == .thermalCPUHigh)
        #expect(events[0].severity == .medium)
        #expect(events[0].peakValue == 92)
    }

    @Test
    func anomaliesRequireMatchingUnitsAndMultipleSamples() async throws {
        let recorder = HistoryRecorder()
        let now = Date(timeIntervalSince1970: 575_200)
        await recorder.ingest([
            MetricSample(
                kind: .cpuTotal,
                unit: .count,
                value: 99,
                timestamp: now,
            ),
            MetricSample(
                kind: .cpuTotal,
                unit: .percent,
                value: 99,
                timestamp: now.addingTimeInterval(20),
            ),
        ])

        let events = await recorder.anomalies(in: .oneHour, at: now.addingTimeInterval(25))
        #expect(events.isEmpty)
    }

    @Test
    func anomalyCooldownDoesNotExtendReportedDuration() async throws {
        let recorder = HistoryRecorder()
        let now = Date(timeIntervalSince1970: 575_250)
        await recorder.ingest([
            MetricSample(kind: .cpuTotal, unit: .percent, value: 88, timestamp: now),
            MetricSample(kind: .cpuTotal, unit: .percent, value: 88, timestamp: now.addingTimeInterval(6)),
            MetricSample(kind: .cpuTotal, unit: .percent, value: 75, timestamp: now.addingTimeInterval(20)),
        ])

        let coolingEvents = await recorder.anomalies(in: .oneHour, at: now.addingTimeInterval(60))
        #expect(coolingEvents.count == 1)
        #expect(coolingEvents[0].kind == .cpuSustainedHigh)
        #expect(coolingEvents[0].endDate == now.addingTimeInterval(6))

        await recorder.ingest([
            MetricSample(kind: .cpuTotal, unit: .percent, value: 60, timestamp: now.addingTimeInterval(61))
        ])

        let closedEvents = await recorder.anomalies(in: .oneHour, at: now.addingTimeInterval(62))
        #expect(closedEvents.count == 1)
        #expect(closedEvents[0].endDate == now.addingTimeInterval(6))
    }

    @Test
    func anomalyMergeWorksAcrossInterleavedKinds() async throws {
        let recorder = HistoryRecorder()
        let now = Date(timeIntervalSince1970: 575_275)
        await recorder.ingest([
            MetricSample(kind: .cpuTotal, unit: .percent, value: 90, timestamp: now),
            MetricSample(kind: .cpuTotal, unit: .percent, value: 90, timestamp: now.addingTimeInterval(6)),
            MetricSample(kind: .cpuTotal, unit: .percent, value: 40, timestamp: now.addingTimeInterval(7)),
            MetricSample(
                kind: .memoryPressureLevel, unit: .count, value: 4, timestamp: now.addingTimeInterval(10)),
            MetricSample(
                kind: .memoryPressureLevel, unit: .count, value: 4, timestamp: now.addingTimeInterval(16)),
            MetricSample(
                kind: .memoryPressureLevel, unit: .count, value: 1, timestamp: now.addingTimeInterval(17)),
            MetricSample(kind: .cpuTotal, unit: .percent, value: 90, timestamp: now.addingTimeInterval(25)),
            MetricSample(kind: .cpuTotal, unit: .percent, value: 90, timestamp: now.addingTimeInterval(31)),
            MetricSample(kind: .cpuTotal, unit: .percent, value: 40, timestamp: now.addingTimeInterval(32)),
        ])

        let events = await recorder.anomalies(in: .oneHour, at: now.addingTimeInterval(40))
        let cpuEvents = events.filter { $0.kind == .cpuSustainedHigh }
        let memoryEvents = events.filter { $0.kind == .memoryPressure }
        #expect(cpuEvents.count == 1)
        #expect(memoryEvents.count == 1)
        #expect(cpuEvents[0].startDate == now)
        #expect(cpuEvents[0].endDate == now.addingTimeInterval(31))
    }

    @Test
    func expandedAnomalyRulesGenerateDiagnosticEvents() async throws {
        let recorder = HistoryRecorder()
        let now = Date(timeIntervalSince1970: 575_300)
        let megabyte = 1_024.0 * 1_024.0
        let burst: [(AnomalyKind, MetricKind, MetricUnit, Double, Double)] = [
            (.gpuSustainedHigh, .gpuUtilization, .percent, 94, 20),
            (.memorySwapHigh, .memorySwapUsed, .bytes, 3_000 * megabyte, 40),
            (.powerSustainedHigh, .powerSystem, .watts, 42, 60),
            (.diskReadSustainedHigh, .diskReadRate, .bytesPerSecond, 120 * megabyte, 80),
            (.diskWriteSustainedHigh, .diskWriteRate, .bytesPerSecond, 120 * megabyte, 100),
            (.networkInSustainedHigh, .netInRate, .bytesPerSecond, 30 * megabyte, 120),
            (.networkOutSustainedHigh, .netOutRate, .bytesPerSecond, 30 * megabyte, 140),
            (.thermalGPUHigh, .thermalGPU, .celsius, 92, 160),
        ]

        for item in burst {
            let (_, kind, unit, value, startOffset) = item
            let start = now.addingTimeInterval(startOffset)
            let samples = [
                MetricSample(kind: kind, unit: unit, value: value, timestamp: start),
                MetricSample(kind: kind, unit: unit, value: value, timestamp: start.addingTimeInterval(11)),
                MetricSample(kind: kind, unit: unit, value: 0, timestamp: start.addingTimeInterval(12)),
            ]
            await recorder.ingest(samples)
        }

        let events = await recorder.anomalies(in: .oneHour, at: now.addingTimeInterval(180))
        for (expectedKind, _, _, _, _) in burst {
            #expect(events.contains { $0.kind == expectedKind })
        }
        #expect(events.first { $0.kind == .powerSustainedHigh }?.severity == .medium)
        #expect(events.first { $0.kind == .memorySwapHigh }?.severity == .medium)
    }

    @Test
    func trimsExpiredAnomalyEvents() async throws {
        let recorder = HistoryRecorder()
        let now = Date(timeIntervalSince1970: 700_000)
        let oldStart = now.addingTimeInterval(-HistoryRange.twentyFourHours.duration - 120)
        let oldBurst = (0..<7).map { offset in
            MetricSample(
                kind: .cpuTotal,
                unit: .percent,
                value: 90,
                timestamp: oldStart.addingTimeInterval(Double(offset)),
            )
        }
        let oldClose = MetricSample(
            kind: .cpuTotal,
            unit: .percent,
            value: 10,
            timestamp: oldStart.addingTimeInterval(7),
        )
        let freshBurst = (0..<7).map { offset in
            MetricSample(
                kind: .cpuTotal,
                unit: .percent,
                value: 90,
                timestamp: now.addingTimeInterval(Double(offset)),
            )
        }
        let freshClose = MetricSample(
            kind: .cpuTotal,
            unit: .percent,
            value: 10,
            timestamp: now.addingTimeInterval(7),
        )

        await recorder.ingest(oldBurst + [oldClose])
        await recorder.ingest(freshBurst + [freshClose])

        let events = await recorder.anomalies(in: .twentyFourHours, at: now.addingTimeInterval(7))
        #expect(events.count == 1)
        #expect(events[0].startDate == now)
    }

    @Test
    func trimsExpiredData() async throws {
        let store = HistoryStore()
        let now = Date(timeIntervalSince1970: 600_000)
        let oldSample = MetricSample(
            kind: .cpuTotal,
            unit: .percent,
            value: 20,
            timestamp: now.addingTimeInterval(-90_000),
        )
        let freshSample = MetricSample(
            kind: .cpuTotal,
            unit: .percent,
            value: 42,
            timestamp: now.addingTimeInterval(-1_500),
        )
        await store.ingest([oldSample, freshSample])

        let oneHourBuckets = await store.buckets(
            for: .cpuTotal,
            unit: .percent,
            range: .oneHour,
            now: now,
        )
        let dayBuckets = await store.buckets(
            for: .cpuTotal,
            unit: .percent,
            range: .twentyFourHours,
            now: now,
        )
        #expect(oneHourBuckets.count == 1)
        #expect(dayBuckets.count == 1)
        #expect(oneHourBuckets.first?.max == 42)
        #expect(dayBuckets.first?.max == 42)
    }

    @Test
    func historyKeepsBucketsOverlappingLeftEdge() async throws {
        let store = HistoryStore()
        let range = HistoryRange.twentyFourHours
        let now = range.bucketStart(for: Date()).addingTimeInterval(range.bucketInterval / 2)
        let cutoff = now.addingTimeInterval(-range.duration)
        let sampleTime = cutoff.addingTimeInterval(1)
        let bucketStart = range.bucketStart(for: sampleTime)

        #expect(bucketStart < cutoff)

        await store.ingest([
            MetricSample(
                kind: .cpuTotal,
                unit: .percent,
                value: 41,
                timestamp: sampleTime,
            )
        ])

        let buckets = await store.buckets(
            for: .cpuTotal,
            unit: .percent,
            range: range,
            now: now,
        )
        #expect(buckets.count == 1)
        #expect(buckets.first?.startDate == bucketStart)
    }

    @Test
    func persistedStoreRestoresBucketsAfterRestart() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("PeakmonHistoryStoreTests-\(UUID().uuidString)", isDirectory: true)
        let url = directory.appendingPathComponent("history.json")
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        let now = Date()
        let store = HistoryStore(persistenceURL: url, persistenceSaveInterval: 3_600)
        let samples = (0..<60).map { offset in
            MetricSample(
                kind: .cpuTotal,
                unit: .percent,
                value: Double(offset),
                timestamp: now.addingTimeInterval(Double(offset - 59)),
            )
        }

        await store.ingest(samples)
        await store.flush()

        let restoredStore = HistoryStore(persistenceURL: url, persistenceSaveInterval: 3_600)
        let restoredBuckets = await restoredStore.buckets(
            for: .cpuTotal,
            unit: .percent,
            range: .oneHour,
            now: now,
        )

        #expect(restoredBuckets.count == 60)
        #expect(restoredBuckets.first?.min == 0)
        #expect(restoredBuckets.last?.max == 59)
    }

    @Test
    func legacyPackageStaysSeparateAcrossRestarts() async {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("PeakmonHistoryStoreTests-\(UUID().uuidString)", isDirectory: true)
        let url = directory.appendingPathComponent("history.sqlite")
        defer { try? FileManager.default.removeItem(at: directory) }
        let now = Date()
        let old = HistoryStore(persistenceURL: url)
        await old.ingest([
            MetricSample(
                kind: .powerPackage, unit: .watts, value: 2921.43, timestamp: now.addingTimeInterval(-5)),
            MetricSample(
                kind: .powerSystem, unit: .watts, value: 12.5, timestamp: now.addingTimeInterval(-5)),
        ])
        await old.flush()
        let recorder = HistoryRecorder(store: HistoryStore(persistenceURL: url))
        await recorder.prepare()
        await recorder.ingest([
            MetricSample(kind: .powerPackage, unit: .watts, value: 123, timestamp: now),
            .unavailable(kind: .powerSystem, unit: .watts, timestamp: now.addingTimeInterval(-2)),
            MetricSample(kind: .powerSystem, unit: .watts, value: 0, timestamp: now),
        ])
        await recorder.flush()
        let restored = HistoryStore(persistenceURL: url)
        let package = await restored.buckets(for: .powerPackage, unit: .watts, range: .oneHour, now: now)
        let system = await restored.buckets(for: .powerSystem, unit: .watts, range: .oneHour, now: now)
        #expect(package.map(\.last) == [2921.43])
        #expect(system.map(\.last) == [12.5, 0])
    }

    @Test
    func prepareAndFirstReadSharePersistenceRestore() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("PeakmonHistoryStoreTests-\(UUID().uuidString)", isDirectory: true)
        let url = directory.appendingPathComponent("history.json")
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        let now = Date()
        let store = HistoryStore(persistenceURL: url, persistenceSaveInterval: 3_600)
        let samples = (0..<120).map { offset in
            MetricSample(
                kind: .cpuTotal,
                unit: .percent,
                value: Double(offset),
                timestamp: now.addingTimeInterval(Double(offset - 119)),
            )
        }
        await store.ingest(samples)
        await store.flush()

        let restoredStore = HistoryStore(persistenceURL: url, persistenceSaveInterval: 3_600)
        async let preparation: Void = restoredStore.prepare()
        async let firstRead: [MetricHistoryBucket] = restoredStore.buckets(
            for: .cpuTotal,
            unit: .percent,
            range: .oneHour,
            now: now,
        )
        let (_, buckets) = await (preparation, firstRead)

        #expect(buckets.count == 120)
        #expect(buckets.first?.min == 0)
        #expect(buckets.last?.max == 119)
    }

    @Test
    func scheduledPersistenceWritesWithoutExplicitFlush() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("PeakmonHistoryStoreTests-\(UUID().uuidString)", isDirectory: true)
        let url = directory.appendingPathComponent("history.json")
        let databaseURL = url.deletingPathExtension().appendingPathExtension("sqlite")
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        let now = Date()
        let store = HistoryStore(persistenceURL: url, persistenceSaveInterval: 0.02)
        await store.ingest([
            MetricSample(
                kind: .cpuTotal,
                unit: .percent,
                value: 42,
                timestamp: now,
            )
        ])

        #expect(sqliteRowCount(at: databaseURL) == 0)
        for _ in 0..<50 where sqliteRowCount(at: databaseURL) == 0 {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(sqliteRowCount(at: databaseURL) > 0)

        let restoredStore = HistoryStore(persistenceURL: url, persistenceSaveInterval: 3_600)
        let restoredBuckets = await restoredStore.buckets(
            for: .cpuTotal,
            unit: .percent,
            range: .oneHour,
            now: now,
        )
        #expect(restoredBuckets.count == 1)
        #expect(restoredBuckets.first?.last == 42)
    }

    @Test
    func persistedStoreIgnoresOutOfWindowBucketsAfterRestart() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("PeakmonHistoryStoreTests-\(UUID().uuidString)", isDirectory: true)
        let url = directory.appendingPathComponent("history.json")
        let databaseURL = url.deletingPathExtension().appendingPathExtension("sqlite")
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        let oldStore = HistoryStore(persistenceURL: url, persistenceSaveInterval: 3_600)
        await oldStore.ingest([
            MetricSample(
                kind: .cpuTotal,
                unit: .percent,
                value: 20,
                timestamp: Date().addingTimeInterval(-HistoryRange.twentyFourHours.duration - 120),
            )
        ])
        await oldStore.flush()

        let oldRestoredStore = HistoryStore(persistenceURL: url, persistenceSaveInterval: 3_600)
        let oldRestoredBuckets = await oldRestoredStore.buckets(
            for: .cpuTotal,
            unit: .percent,
            range: .twentyFourHours,
        )
        #expect(oldRestoredBuckets.isEmpty)
        #expect(sqliteRowCount(at: databaseURL) == 0)

        let futureStore = HistoryStore(persistenceURL: url, persistenceSaveInterval: 3_600)
        await futureStore.ingest([
            MetricSample(
                kind: .cpuTotal,
                unit: .percent,
                value: 60,
                timestamp: Date().addingTimeInterval(3_600),
            )
        ])
        await futureStore.flush()

        let futureRestoredStore = HistoryStore(persistenceURL: url, persistenceSaveInterval: 3_600)
        let futureRestoredBuckets = await futureRestoredStore.buckets(
            for: .cpuTotal,
            unit: .percent,
            range: .oneHour,
        )
        #expect(futureRestoredBuckets.isEmpty)
        #expect(sqliteRowCount(at: databaseURL) == 0)
    }

    @Test
    func sqliteMaintenancePrunesExpiredRowsFromDatabase() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("PeakmonHistoryStoreTests-\(UUID().uuidString)", isDirectory: true)
        let url = directory.appendingPathComponent("history.json")
        let databaseURL = url.deletingPathExtension().appendingPathExtension("sqlite")
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        let store = HistoryStore(
            persistenceURL: url,
            persistenceSaveInterval: 0,
            persistenceCompactionInterval: 0,
        )
        await store.ingest([
            MetricSample(
                kind: .cpuTotal,
                unit: .percent,
                value: 20,
                timestamp: Date().addingTimeInterval(-HistoryRange.twentyFourHours.duration - 120),
            )
        ])

        #expect(sqliteRowCount(at: databaseURL) == 0)
    }

    @Test
    func sqliteMaintenanceKeepsRowsOverlappingLeftEdge() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("PeakmonHistoryStoreTests-\(UUID().uuidString)", isDirectory: true)
        let url = directory.appendingPathComponent("history.json")
        let databaseURL = url.deletingPathExtension().appendingPathExtension("sqlite")
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        let range = HistoryRange.twentyFourHours
        let now = range.bucketStart(for: Date()).addingTimeInterval(range.bucketInterval / 2)
        let cutoff = now.addingTimeInterval(-range.duration)
        let sampleTime = cutoff.addingTimeInterval(1)
        let bucketStart = range.bucketStart(for: sampleTime)
        let store = HistoryStore(
            persistenceURL: url,
            persistenceSaveInterval: 0,
            persistenceCompactionInterval: 0,
        )

        #expect(bucketStart < cutoff)

        await store.ingest([
            MetricSample(
                kind: .cpuTotal,
                unit: .percent,
                value: 39,
                timestamp: sampleTime,
            )
        ])

        #expect(sqliteRowCount(at: databaseURL) == 1)

        let restoredStore = HistoryStore(persistenceURL: url, persistenceSaveInterval: 3_600)
        let buckets = await restoredStore.buckets(
            for: .cpuTotal,
            unit: .percent,
            range: range,
            now: now,
        )
        #expect(buckets.count == 1)
        #expect(buckets.first?.startDate == bucketStart)
    }

    @Test
    func sqliteMaintenanceTruncatesWALWhenLimitIsLow() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("PeakmonHistoryStoreTests-\(UUID().uuidString)", isDirectory: true)
        let url = directory.appendingPathComponent("history.json")
        let databaseURL = url.deletingPathExtension().appendingPathExtension("sqlite")
        let walURL = URL(fileURLWithPath: databaseURL.path + "-wal")
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        let now = Date()
        let store = HistoryStore(
            persistenceURL: url,
            persistenceSaveInterval: 0,
            persistenceCompactionInterval: 0,
            persistenceCompactionLogByteLimit: 1,
        )
        let samples = (0..<180).map { offset in
            MetricSample(
                kind: .cpuTotal,
                unit: .percent,
                value: Double(offset % 100),
                timestamp: now.addingTimeInterval(Double(offset - 180)),
            )
        }
        await store.ingest(samples)

        #expect(fileSize(at: walURL) <= 4_096)
    }

    @Test
    func persistedStoreResetDeletesSavedBuckets() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("PeakmonHistoryStoreTests-\(UUID().uuidString)", isDirectory: true)
        let url = directory.appendingPathComponent("history.json")
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        let store = HistoryStore(persistenceURL: url, persistenceSaveInterval: 3_600)
        await store.ingest([
            MetricSample(kind: .cpuTotal, unit: .percent, value: 44, timestamp: .now)
        ])
        await store.flush()
        #expect(
            FileManager.default.fileExists(
                atPath: url.deletingPathExtension().appendingPathExtension("sqlite").path))

        await store.reset()

        #expect(!FileManager.default.fileExists(atPath: url.path))
        #expect(!FileManager.default.fileExists(atPath: url.appendingPathExtension("log").path))
        let restoredStore = HistoryStore(persistenceURL: url, persistenceSaveInterval: 3_600)
        let restoredBuckets = await restoredStore.buckets(
            for: .cpuTotal,
            unit: .percent,
            range: .oneHour,
        )
        #expect(restoredBuckets.isEmpty)
    }

    @Test
    func persistedStoreStartsEmptyWhenFileIsCorrupt() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("PeakmonHistoryStoreTests-\(UUID().uuidString)", isDirectory: true)
        let url = directory.appendingPathComponent("history.json")
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("not-json".utf8).write(to: url)

        let store = HistoryStore(persistenceURL: url, persistenceSaveInterval: 3_600)
        let buckets = await store.buckets(
            for: .cpuTotal,
            unit: .percent,
            range: .oneHour,
        )
        #expect(buckets.isEmpty)
    }

    @Test
    func sqliteUpsertKeepsBucketIdempotent() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("PeakmonHistoryStoreTests-\(UUID().uuidString)", isDirectory: true)
        let url = directory.appendingPathComponent("history.json")
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        let bucketStart = HistoryRange.oneHour.bucketStart(for: Date().addingTimeInterval(-10))
        let now = bucketStart.addingTimeInterval(0.2)
        let store = HistoryStore(persistenceURL: url, persistenceSaveInterval: 3_600)
        await store.ingest([
            MetricSample(kind: .cpuTotal, unit: .percent, value: 10, timestamp: now),
            MetricSample(kind: .cpuTotal, unit: .percent, value: 30, timestamp: now.addingTimeInterval(0.2)),
        ])
        await store.flush()
        await store.flush()

        let restoredStore = HistoryStore(persistenceURL: url, persistenceSaveInterval: 3_600)
        let restoredBuckets = await restoredStore.buckets(
            for: .cpuTotal,
            unit: .percent,
            range: .oneHour,
            now: now,
        )

        #expect(restoredBuckets.count == 1)
        #expect(restoredBuckets.first?.count == 2)
        #expect(restoredBuckets.first?.avg == 20)
        #expect(restoredBuckets.first?.last == 30)
    }

    @Test
    func sqlitePersistsOlderSameBucketSamplesAcrossBatches() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("PeakmonHistoryStoreTests-\(UUID().uuidString)", isDirectory: true)
        let url = directory.appendingPathComponent("history.json")
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        let bucketStart = HistoryRange.oneHour.bucketStart(for: Date().addingTimeInterval(-10))
        let store = HistoryStore(persistenceURL: url, persistenceSaveInterval: 0)
        await store.ingest([
            MetricSample(
                kind: .cpuTotal, unit: .percent, value: 10, timestamp: bucketStart.addingTimeInterval(0.8))
        ])
        await store.ingest([
            MetricSample(
                kind: .cpuTotal, unit: .percent, value: 30, timestamp: bucketStart.addingTimeInterval(0.2))
        ])

        let restoredStore = HistoryStore(persistenceURL: url, persistenceSaveInterval: 3_600)
        let restoredBuckets = await restoredStore.buckets(
            for: .cpuTotal,
            unit: .percent,
            range: .oneHour,
            now: Date(),
        )

        #expect(restoredBuckets.count == 1)
        #expect(restoredBuckets.first?.count == 2)
        #expect(restoredBuckets.first?.max == 30)
        #expect(restoredBuckets.first?.last == 10)
        #expect(restoredBuckets.first?.lastSampleDate == bucketStart.addingTimeInterval(0.8))
    }

    @Test
    func legacyJSONMigratesIntoSQLite() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("PeakmonHistoryStoreTests-\(UUID().uuidString)", isDirectory: true)
        let url = directory.appendingPathComponent("history.json")
        let databaseURL = url.deletingPathExtension().appendingPathExtension("sqlite")
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        let bucketStart = HistoryRange.oneHour.bucketStart(for: Date().addingTimeInterval(-10))
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let legacyJSON = """
            {"version":2,"savedAt":\(Date().timeIntervalSinceReferenceDate),"ranges":[{"range":"1h","buckets":[{"kind":"cpu.total","unit":"percent","resolution":1,"startDate":\(bucketStart.timeIntervalSinceReferenceDate),"min":42,"avg":42,"max":42,"last":42,"count":1}]}]}
            """
        try Data(legacyJSON.utf8).write(to: url)

        let restoredStore = HistoryStore(persistenceURL: url, persistenceSaveInterval: 3_600)
        let restoredBuckets = await restoredStore.buckets(
            for: .cpuTotal,
            unit: .percent,
            range: .oneHour,
            now: Date(),
        )

        #expect(restoredBuckets.count == 1)
        #expect(restoredBuckets.first?.last == 42)
        #expect(FileManager.default.fileExists(atPath: databaseURL.path))
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test
    func legacyJSONMergesIntoNonEmptySQLite() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("PeakmonHistoryStoreTests-\(UUID().uuidString)", isDirectory: true)
        let url = directory.appendingPathComponent("history.json")
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        let bucketStart = HistoryRange.oneHour.bucketStart(for: Date().addingTimeInterval(-10))
        let store = HistoryStore(persistenceURL: url, persistenceSaveInterval: 3_600)
        await store.ingest([
            MetricSample(kind: .cpuTotal, unit: .percent, value: 12, timestamp: bucketStart)
        ])
        await store.flush()

        let legacyJSON = """
            {"version":2,"savedAt":\(Date().timeIntervalSinceReferenceDate),"ranges":[{"range":"1h","buckets":[{"kind":"memory.pressure","unit":"percent","resolution":1,"startDate":\(bucketStart.timeIntervalSinceReferenceDate),"min":58,"avg":58,"max":58,"last":58,"count":1}]}]}
            """
        try Data(legacyJSON.utf8).write(to: url)

        let restoredStore = HistoryStore(persistenceURL: url, persistenceSaveInterval: 3_600)
        let cpuBuckets = await restoredStore.buckets(
            for: .cpuTotal,
            unit: .percent,
            range: .oneHour,
            now: Date(),
        )
        let memoryBuckets = await restoredStore.buckets(
            for: .memoryPressure,
            unit: .percent,
            range: .oneHour,
            now: Date(),
        )

        #expect(cpuBuckets.count == 1)
        #expect(memoryBuckets.count == 1)
        #expect(memoryBuckets.first?.last == 58)
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test
    func legacyIncrementLogMigratesAndSkipsDamagedLines() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("PeakmonHistoryStoreTests-\(UUID().uuidString)", isDirectory: true)
        let url = directory.appendingPathComponent("history.json")
        let logURL = url.appendingPathExtension("log")
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        let bucketStart = HistoryRange.oneHour.bucketStart(for: Date().addingTimeInterval(-10))
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let legacyLog = """
            {"version":1,"savedAt":\(Date().timeIntervalSinceReferenceDate),"records":[{"range":"1h","bucket":{"kind":"cpu.total","unit":"percent","resolution":1,"startDate":\(bucketStart.timeIntervalSinceReferenceDate),"min":33,"avg":33,"max":33,"last":33,"count":1}}]}
            {"version":
            """
        try Data(legacyLog.utf8).write(to: logURL)

        let restoredStore = HistoryStore(persistenceURL: url, persistenceSaveInterval: 3_600)
        let restoredBuckets = await restoredStore.buckets(
            for: .cpuTotal,
            unit: .percent,
            range: .oneHour,
            now: Date(),
        )

        #expect(restoredBuckets.count == 1)
        #expect(restoredBuckets.first?.last == 33)
        #expect(!FileManager.default.fileExists(atPath: logURL.path))
    }

    @Test
    func retainedKindsDropStalePersistedBuckets() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("PeakmonHistoryStoreTests-\(UUID().uuidString)", isDirectory: true)
        let url = directory.appendingPathComponent("history.json")
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        let now = Date()
        let store = HistoryStore(persistenceURL: url, persistenceSaveInterval: 3_600)
        await store.ingest([
            MetricSample(kind: .batteryLevel, unit: .percent, value: 80, timestamp: now),
            MetricSample(kind: .cpuTotal, unit: .percent, value: 12, timestamp: now),
        ])
        await store.flush()

        let restoredStore = HistoryStore(
            persistenceURL: url,
            persistenceSaveInterval: 3_600,
            retainedKinds: [.cpuTotal],
        )
        let batteryBuckets = await restoredStore.buckets(
            for: .batteryLevel,
            unit: .percent,
            range: .oneHour,
            now: now,
        )
        let cpuBuckets = await restoredStore.buckets(
            for: .cpuTotal,
            unit: .percent,
            range: .oneHour,
            now: now,
        )

        #expect(batteryBuckets.isEmpty)
        #expect(cpuBuckets.count == 1)
    }

    private func sqliteRowCount(at databaseURL: URL) -> Int {
        var database: OpaquePointer?
        guard sqlite3_open_v2(databaseURL.path, &database, SQLITE_OPEN_READONLY, nil) == SQLITE_OK,
            let database
        else {
            return -1
        }
        defer {
            sqlite3_close(database)
        }

        var statement: OpaquePointer?
        guard
            sqlite3_prepare_v2(database, "SELECT COUNT(*) FROM history_buckets;", -1, &statement, nil)
                == SQLITE_OK
        else {
            return -1
        }
        defer {
            sqlite3_finalize(statement)
        }

        guard sqlite3_step(statement) == SQLITE_ROW else {
            return -1
        }
        return Int(sqlite3_column_int64(statement, 0))
    }

    private func fileSize(at url: URL) -> Int64 {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
            let size = attributes[.size] as? NSNumber
        else {
            return 0
        }
        return size.int64Value
    }
}
