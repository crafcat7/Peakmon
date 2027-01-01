import Darwin
import Testing

@testable import PeakmonSensors

@Test func machTickOrderAndUnsignedWidth() throws {
    let info = host_cpu_load_info_data_t(cpu_ticks: (UInt32.max, 42, 51, 7))
    let ticks = try MachCPUCollector.decode(info, status: KERN_SUCCESS, count: 4)
    #expect(ticks == CPUTicks(user: UInt64(UInt32.max), system: 42, idle: 51, nice: 7))
}

@Test func machErrorsAndShortRepliesNeverProduceZeroTicks() {
    let info = host_cpu_load_info_data_t()
    #expect(throws: CPUCollectionError.mach(KERN_FAILURE)) {
        try MachCPUCollector.decode(info, status: KERN_FAILURE, count: 4)
    }
    #expect(throws: CPUCollectionError.unexpectedCount(3)) {
        try MachCPUCollector.decode(info, status: KERN_SUCCESS, count: 3)
    }
}

@Test func readsNativeHostCounters() throws {
    let ticks = try MachCPUCollector().read()
    #expect(ticks.user + ticks.system + ticks.idle + ticks.nice > 0)
}
