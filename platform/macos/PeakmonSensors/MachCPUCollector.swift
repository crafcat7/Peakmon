import Darwin

/// Cumulative host ticks. Sampling cadence and counter deltas belong to the caller.
public struct CPUTicks: Sendable, Equatable {
    public let user: UInt64
    public let system: UInt64
    public let idle: UInt64
    public let nice: UInt64

    public init(user: UInt64, system: UInt64, idle: UInt64, nice: UInt64) {
        self.user = user
        self.system = system
        self.idle = idle
        self.nice = nice
    }
}

enum CPUCollectionError: Error, Equatable {
    case mach(kern_return_t)
    case unexpectedCount(mach_msg_type_number_t)
}

/// Reads one host-wide snapshot per call. No timer or shared mutable state.
public struct MachCPUCollector: Sendable {
    public init() {}

    public func read() throws -> CPUTicks {
        let host = mach_host_self()
        defer { _ = mach_port_deallocate(mach_task_self_, host) }

        var info = host_cpu_load_info_data_t()
        var count = Self.wordCount
        let status = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(Self.wordCount)) {
                host_statistics64(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        return try Self.decode(info, status: status, count: count)
    }

    // Mach expects integer_t words, not the size of the result in bytes.
    static let wordCount = mach_msg_type_number_t(
        MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size
    )

    static func decode(
        _ info: host_cpu_load_info_data_t, status: kern_return_t, count: mach_msg_type_number_t
    ) throws -> CPUTicks {
        guard status == KERN_SUCCESS else { throw CPUCollectionError.mach(status) }
        guard count == wordCount else { throw CPUCollectionError.unexpectedCount(count) }
        let (user, system, idle, nice) = info.cpu_ticks
        return CPUTicks(user: UInt64(user), system: UInt64(system), idle: UInt64(idle), nice: UInt64(nice))
    }
}
