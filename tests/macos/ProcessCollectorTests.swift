import Darwin
import PeakmonMetrics
import Testing

@testable import PeakmonSensors

struct ProcessCollectorTests {
    private typealias Counter = ProcessCollector.CPUCounter
    private let start = ProcessCollector.ProcessStartTime(seconds: 42, microseconds: 1)

    @Test func singleCoreScaleUsesElapsedMachTicks() {
        let base = Counter(startTime: start, sampledAt: 100, user: 37, system: 13)
        let twoCores = Counter(startTime: start, sampledAt: 200, user: 207, system: 43)
        let stalled = Counter(startTime: start, sampledAt: 400, user: 207, system: 43)
        #expect(twoCores.percent(since: base) == 200)
        #expect(stalled.percent(since: twoCores) == 0)
        let partial = Counter(startTime: start, sampledAt: 800, user: 337, system: 113)
        #expect(partial.percent(since: stalled) == 50)
    }

    @Test func reusedPIDNeedsItsOwnBaselineEvenWhenCountersIncrease() {
        let old = Counter(startTime: start, sampledAt: 100, user: 10, system: 8)
        let other = ProcessCollector.ProcessStartTime(seconds: 42, microseconds: 2)
        let first = Counter(startTime: other, sampledAt: 200, user: 100, system: 40)
        let second = Counter(startTime: other, sampledAt: 300, user: 182, system: 58)
        #expect(first.percent(since: old) == nil)
        #expect(second.percent(since: first) == 100)
    }

    @Test func rejectsNonIncreasingClockAndIndependentCounterRollback() {
        let base = Counter(startTime: start, sampledAt: 100, user: 10, system: 8)
        #expect(base.percent(since: base) == nil)
        for invalid in [
            Counter(startTime: start, sampledAt: 99, user: 11, system: 9),
            Counter(startTime: start, sampledAt: 200, user: 9, system: 90),
            Counter(startTime: start, sampledAt: 200, user: 90, system: 7),
        ] {
            #expect(invalid.percent(since: base) == nil)
        }
    }

    @Test func liveScanUsesOnlyConsecutiveReadings() async throws {
        let collector = ProcessCollector()
        let first = await collector.collect()
        #expect(first.isEmpty)
        let second = await collector.collect()
        #expect(second.contains { $0.pid == getpid() })
        #expect(second.allSatisfy { $0.cpuPercent.isFinite && $0.cpuPercent >= 0 })
        await collector.reset()
        let afterReset = await collector.collect()
        #expect(afterReset.isEmpty)
    }

    @Test func livePathsSurviveDetailChangesAndSnapshotsRemainSorted() async throws {
        let collector = ProcessCollector()
        _ = await collector.collect()
        var buffer = [CChar](repeating: 0, count: 4096)
        let length = buffer.withUnsafeMutableBufferPointer {
            proc_pidpath(getpid(), $0.baseAddress, UInt32($0.count))
        }
        let expected = buffer.withUnsafeBytes {
            length > 0 ? String(decoding: $0.prefix(while: { $0 != 0 }), as: UTF8.self) : ""
        }
        for detail in [ProcessCollector.Detail.overview, .disk, .basic] {
            let rows = await collector.collect(detail: detail)
            let own = try #require(rows.first { $0.pid == getpid() })
            #expect(own.path == expected)
            #expect(Set(rows.map(\.pid)).count == rows.count)
            #expect(zip(rows, rows.dropFirst()).allSatisfy { $0.0.cpuPercent >= $0.1.cpuPercent })
        }
    }

    @Test func energyImpactUsesElapsedNanosecondsAndTheSameTask() {
        typealias Energy = ProcessCollector.EnergyCounter
        let base = Energy(start: 7, sampledAt: 20, nanojoules: 100)
        let live = Energy(start: 7, sampledAt: 2_500_000_020, nanojoules: 1_500_000_100)
        #expect(live.impact(since: base) == 600)
        #expect(base.impact(since: nil) == nil)
        #expect(base.impact(since: base) == nil)
        #expect(base.impact(since: live) == nil)
        #expect(base.impact(since: Energy(start: 7, sampledAt: 10, nanojoules: 0)) == nil)
        for invalid in [
            Energy(start: 8, sampledAt: 30, nanojoules: 200),
            Energy(start: 7, sampledAt: 30, nanojoules: 99),
            Energy(start: 7, sampledAt: 10_000_000_021, nanojoules: 200),
        ] {
            #expect(invalid.impact(since: base) == nil)
        }
        let idle = Energy(start: 7, sampledAt: 1_000_000_020, nanojoules: 100)
        #expect(idle.impact(since: base) == 0)
        let high = Energy(start: 7, sampledAt: 10, nanojoules: .max - 1)
        #expect(Energy(start: 7, sampledAt: 1010, nanojoules: .max).impact(since: high) == 1)
    }

    @Test func energyIsOnlyAvailableAcrossConsecutiveOverviewScans() async throws {
        let collector = ProcessCollector()
        _ = await collector.collect()
        func own(_ detail: ProcessCollector.Detail) async throws -> ProcessSnapshot {
            let rows = await collector.collect(detail: detail)
            return try #require(rows.first { $0.pid == getpid() })
        }
        let first = try await own(.overview)
        #expect(first.energyImpact == nil && first.disk == nil)
        let live = try await own(.overview)
        #if arch(arm64)
            var usage = rusage_info_v6()
            let result = withUnsafeMutablePointer(to: &usage) { ptr in
                ptr.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                    proc_pid_rusage(getpid(), RUSAGE_INFO_V6, $0)
                }
            }
            if result == 0 && usage.ri_energy_nj > 0 {
                let score = try #require(live.energyImpact)
                #expect(score.isFinite && score >= 0)
            }
        #else
            #expect(live.energyImpact == nil)
        #endif
        for detail in [ProcessCollector.Detail.disk, .basic] {
            let other = try await own(detail)
            #expect(other.energyImpact == nil)
            let reopened = try await own(.overview)
            #expect(reopened.energyImpact == nil)
        }
    }

    @Test func diskTotalsSurviveMissingRateButNeverMixTasks() {
        let a = ProcessCollector.DiskCounter(start: 9, sampledAt: 10, bytes: DiskBytes(read: 100, write: 50))
        let b = ProcessCollector.DiskCounter(
            start: 9, sampledAt: 2_000_000_010, bytes: DiskBytes(read: 300, write: 50))
        #expect(a.usage(since: nil).readBytes == 100)
        #expect(a.usage(since: nil).readRate == nil)
        #expect(b.usage(since: a).readRate == 100)
        #expect(b.usage(since: a).writeRate == 0)
        let replacement = ProcessCollector.DiskCounter(
            start: 10, sampledAt: 3_000_000_010, bytes: DiskBytes(read: 500, write: 800))
        #expect(replacement.usage(since: b).readRate == nil)
        #expect(replacement.usage(since: b).writtenBytes == 800)
        let reset = ProcessCollector.DiskCounter(
            start: 9, sampledAt: 3_000_000_010, bytes: DiskBytes(read: 100, write: 150))
        #expect(reset.usage(since: b).writeRate == nil)
    }

    @Test func liveProcessDiskIsOptInAndDropsStaleBaselines() async throws {
        let collector = ProcessCollector()
        _ = await collector.collect()
        func ownRow(_ enabled: Bool) async throws -> ProcessDiskUsage? {
            let rows = await collector.collect(detail: enabled ? .disk : .basic)
            let row = try #require(rows.first { $0.pid == getpid() })
            return row.disk
        }
        let off = try await ownRow(false)
        #expect(off == nil)
        let initial = try await ownRow(true)
        #expect(initial != nil && initial?.readRate == nil)
        let live = try await ownRow(true)
        #expect(live?.readRate != nil && live?.writeRate != nil)
        let hidden = try await ownRow(false)
        #expect(hidden == nil)
        let reopened = try await ownRow(true)
        #expect(reopened != nil && reopened?.writeRate == nil)
    }
}
