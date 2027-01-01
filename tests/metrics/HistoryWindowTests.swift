import Foundation
import PeakmonMetrics
import Testing

@Suite("History window")
struct HistoryWindowTests {
    private let now = Date(timeIntervalSinceReferenceDate: 100000)
    private func sample(_ age: Double, _ mean: Double, _ count: Int) -> MetricHistoryBucket {
        let date = now.addingTimeInterval(-age)
        return MetricHistoryBucket(
            kind: .cpuTotal, unit: .percent, resolution: 10, startDate: date.addingTimeInterval(-9),
            min: mean - 1, avg: mean, max: mean + 1, last: mean + 1, lastSampleDate: date, count: count)
    }
    @Test func statisticsUseRawCountsAndExcludeOutsideSamples() {
        let rows = [sample(22000, 90, 10), sample(180, 20, 9), sample(10, 80, 1), sample(-2, 99, 1)]
        for fit in [true, false] {
            let window = HistoryWindow(rows, range: .sixHours, now: now, fit: fit)
            #expect(window.count == 10 && window.minimum == 19 && window.peak == 81 && window.mean == 26)
            #expect(window.buckets.last?.last == 81 && window.fitted == fit)
            #expect(window.duration == (fit ? 179 : 21600))
            #expect(window.bucket(at: now.addingTimeInterval(-90), tolerance: 10) == nil)
            #expect(window.bucket(at: now.addingTimeInterval(-11), tolerance: 10)?.avg == 80)
        }
    }
    @Test func pressureUsesDiscreteStatesOnly() {
        let rows = [4.0, 8.0].map { level in
            MetricHistoryBucket(
                kind: .memoryPressureLevel, unit: .count, resolution: 10,
                startDate: now.addingTimeInterval(-9),
                min: 1, avg: 2.5, max: level, last: level, lastSampleDate: now, count: 2)
        }
        let window = HistoryWindow(rows, range: .sixHours, now: now, fit: true)
        #expect(window.buckets.count == 1 && window.mean == nil)
        #expect(window.minimum == 1 && window.peak == 4 && window.buckets.last?.last == 4)
    }
    @Test func sparseAndEmptyAreNotZero() {
        let empty = HistoryWindow([], range: .oneHour, now: now, fit: true)
        #expect(!empty.canFit && empty.mean == nil && empty.bucket(at: now, tolerance: 3) == nil)
        let single = HistoryWindow([sample(2, 18, 1)], range: .oneHour, now: now, fit: true)
        #expect(!single.fitted && single.duration == 3600)
        let nearStart = HistoryWindow(
            [sample(3599, 18, 1), sample(3590, 20, 1)], range: .oneHour, now: now, fit: true)
        #expect(nearStart.duration == 60 && nearStart.start == now.addingTimeInterval(-3600))
        let full = HistoryWindow(
            [sample(3599, 18, 1), sample(1, 14, 1)], range: .oneHour, now: now, fit: true)
        #expect(!full.canFit && full.end == now)
    }
}
