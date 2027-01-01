import PeakmonMetrics
import Testing

@testable import PeakmonSensors

struct DiskCollectorTests {
    @Test func perDriverDeltasUseActualElapsedTime() async {
        let collector = DiskThroughputCollector()
        let initial: [UInt64: DiskBytes] = [
            2: DiskBytes(read: 100, write: 500), 7: DiskBytes(read: 900, write: 400),
        ]
        let first = await collector.observe(initial, at: 0)
        #expect(first.isEmpty)
        let second: [UInt64: DiskBytes] = [
            7: DiskBytes(read: 1_200, write: 450), 2: DiskBytes(read: 200, write: 550),
        ]
        let rates = await collector.observe(second, at: 1_250_000_000)
        #expect(rates.map(\.kind) == [.diskReadRate, .diskWriteRate])
        #expect(rates.map(\.value) == [320, 80])
        let idle = await collector.observe(second, at: 2_250_000_000)
        #expect(idle.map(\.value) == [0, 0])
        await collector.reset()
        let restarted = await collector.observe(second, at: 3_000_000_000)
        #expect(restarted.isEmpty)
    }

    @Test func rebaseOnChangedDevicesRollbackMissingDataAndSleep() async {
        let collector = DiskThroughputCollector()
        let start = DiskBytes(read: 200, write: 400)
        let high = DiskBytes(read: 900, write: 1_000)
        let rollback = DiskBytes(read: 10, write: 500)
        let steps: [(UInt64, [UInt64: DiskBytes]?)] = [
            (1, [1: start, 2: start]), (2, [1: high, 2: rollback]),
            (3, [1: high, 3: high]), (4, [1: high]), (5, [1: high, 3: high]),
            (6, nil), (7, [1: high]), (8, [:]), (9, [1: high]),
            (9, [1: high]), (8, [1: high]), (21, [1: high]),
        ]
        for (time, counts) in steps {
            let rates = await collector.observe(counts, at: time * 1_000_000_000)
            #expect(rates.isEmpty)
        }
        let valid = await collector.observe([1: high], at: 22_000_000_000)
        #expect(valid.map(\.value) == [0, 0])
    }

    @Test func nativeThroughputAndCapacityAreIndependent() async throws {
        let throughput = DiskThroughputCollector()
        let baseline = try await throughput.collect()
        #expect(baseline.isEmpty)
        let capacity = try await DiskCollector().collect()
        #expect(capacity.allSatisfy { $0.kind == .diskTotal || $0.kind == .diskUsed })
        let second = try await throughput.collect()
        #expect(second.map(\.kind) == [.diskReadRate, .diskWriteRate])
        #expect(second.allSatisfy { $0.unit == .bytesPerSecond && $0.value >= 0 && $0.value.isFinite })
    }

    @Test func storageUsesAvailableCapacityInBytes() throws {
        let sample = try #require(DiskCollector.usage(total: 994_662_584_320, available: 328_637_967_873))
        #expect(sample.used == 666_024_616_447)
        #expect(sample.total == 994_662_584_320)
        #expect(DiskCollector.usage(total: 100, available: 0)?.used == 100)
        #expect(DiskCollector.usage(total: 100, available: 100)?.used == 0)
    }

    @Test func missingOrInvalidCapacityIsNotAFullDisk() {
        #expect(DiskCollector.usage(total: nil, available: 1) == nil)
        #expect(DiskCollector.usage(total: 100, available: nil) == nil)
        #expect(DiskCollector.usage(total: 0, available: 0) == nil)
        #expect(DiskCollector.usage(total: 100, available: -1) == nil)
        #expect(DiskCollector.usage(total: 100, available: 101) == nil)
    }

    @Test func capacityReusesOnlyAnExactReadingAndNeverExtendsItsLifetime() {
        var disk = DiskCollector()
        let bytes = 100_000_000_000
        var reads = 0
        func poll(_ ms: UInt64, _ written: Int) -> Double? {
            let volume = DiskCollector.Volume(uuid: "boot", total: bytes, free: 20_000_000_000 - written)
            return disk.poll(atMs: ms, volume: volume) {
                reads += 1
                return (Double(60_001_000_000 + written + reads), Double(bytes))
            }?.used
        }
        let first = poll(0, 0)
        #expect(first == 60_001_000_001)
        #expect(poll(3_000, 500_000) == first)
        #expect(poll(6_000, 800_000) == first)
        #expect(reads == 1)
        #expect(poll(9_000, 800_000) == 60_001_800_002)
        #expect(poll(12_000, 3_000_000) == 60_001_800_002)
        // Small writes accumulate against the last full read and cross .005 GB.
        #expect(poll(15_000, 4_000_000) == 60_005_000_003)
        #expect(poll(18_000, 3_999_000) == 60_004_999_004)
        #expect(reads == 4)
    }

    @Test func volumeChangesClockRollbackAndQueryFailuresInvalidateCapacity() {
        var disk = DiskCollector()
        let root = DiskCollector.Volume(uuid: "A", total: 8_000_000_000, free: 1_000_000_000)
        let other = DiskCollector.Volume(uuid: "B", total: root.total, free: root.free)
        let resized = DiskCollector.Volume(uuid: "B", total: root.total + 1, free: root.free)
        func poll(_ ms: UInt64, _ volume: DiskCollector.Volume, _ used: Double?) -> Double? {
            disk.poll(atMs: ms, volume: volume) {
                used.map { ($0, Double(volume.total)) }
            }?.used
        }
        #expect(poll(1_000, root, 6e9) == 6e9)
        #expect(poll(4_000, other, 5e9) == 5e9)
        #expect(poll(7_000, resized, 4e9) == 4e9)
        #expect(poll(1_000, resized, 3e9) == 3e9)
        #expect(poll(10_000, resized, nil) == nil)
        #expect(poll(13_000, resized, 2e9) == 2e9)
    }
}
