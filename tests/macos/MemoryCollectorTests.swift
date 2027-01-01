import Darwin
import Foundation
import PeakmonMetrics
import Testing

@testable import PeakmonSensors

struct MemoryCollectorTests {
    @Test func matchesObservedMemoryUsed() {
        // Activity Monitor on a 64 GB Apple Silicon host reported 44.75 GB.
        var stats = vm_statistics64()
        stats.free_count = 150_985
        stats.speculative_count = 10_323
        stats.external_page_count = 1_121_146
        stats.active_count = 1_711_464
        stats.inactive_count = 1_739_009
        stats.internal_page_count = 2_339_650
        stats.purgeable_count = 99_987
        stats.wire_count = 367_131
        stats.compressor_page_count = 168_649
        let bytes = MemoryCollector.usedBytes(stats, pageSize: 16_384, totalBytes: 64 << 30)
        #expect(bytes == 48_046_014_464)
    }

    @Test func countsSpeculativePagesOnce() {
        var stats = vm_statistics64()
        stats.free_count = 30
        stats.speculative_count = 10
        stats.external_page_count = 35
        let page: UInt64 = 4096
        #expect(MemoryCollector.usedBytes(stats, pageSize: page, totalBytes: 100 * page) == 45 * page)
        // Moving prefetched file pages to the active queue cannot change used memory.
        stats.free_count -= 10
        stats.speculative_count = 0
        stats.active_count += 10
        #expect(MemoryCollector.usedBytes(stats, pageSize: page, totalBytes: 100 * page) == 45 * page)
    }

    @Test func rejectsInconsistentSnapshotsWithoutWrapping() {
        var stats = vm_statistics64()
        #expect(MemoryCollector.usedBytes(stats, pageSize: 0, totalBytes: 4096) == nil)
        #expect(MemoryCollector.usedBytes(stats, pageSize: 4096, totalBytes: 0) == nil)
        #expect(MemoryCollector.usedBytes(stats, pageSize: 4096, totalBytes: 4096) == 4096)
        stats.free_count = 1
        #expect(MemoryCollector.usedBytes(stats, pageSize: 4096, totalBytes: 4096) == 0)
        stats.speculative_count = 2
        #expect(MemoryCollector.usedBytes(stats, pageSize: 4096, totalBytes: 4096) == nil)
        stats.free_count = .max
        stats.external_page_count = .max
        #expect(MemoryCollector.usedBytes(stats, pageSize: 16_384, totalBytes: 64 << 30) == nil)
    }

    @Test func nativeUsedMemoryAndPercentReferToOneSample() async throws {
        let samples = try await MemoryCollector().collect()
        let used = try #require(samples.first { $0.kind == .memoryUsed })
        let percent = try #require(samples.first { $0.kind == .memoryUsedPercent })
        let total = Double(ProcessInfo.processInfo.physicalMemory)
        #expect(used.timestamp == percent.timestamp)
        #expect((0...total).contains(used.value))
        #expect(percent.value == 100 * used.value / total)
        #expect(samples.contains { $0.kind == .memoryCompressed })
        #expect(samples.contains { $0.kind == .memoryWired })
    }
}
