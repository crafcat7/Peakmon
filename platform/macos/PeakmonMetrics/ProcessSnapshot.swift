/// GPU owners can be visible even if libproc cannot read the owner's CPU time.
public struct ProcessGPUUsage: Sendable, Equatable {
    public let name: String
    public let percent: Double

    public init(name: String, percent: Double) {
        self.name = name
        self.percent = percent
    }
}

/// Cumulative kernel I/O for one task. Rates need two consecutive observations.
public struct ProcessDiskUsage: Sendable, Equatable {
    public let readBytes: UInt64
    public let writtenBytes: UInt64
    public let readRate: Double?
    public let writeRate: Double?

    public init(readBytes: UInt64, writtenBytes: UInt64, readRate: Double?, writeRate: Double?) {
        self.readBytes = readBytes
        self.writtenBytes = writtenBytes
        self.readRate = readRate
        self.writeRate = writeRate
    }
}

/// CPU usage is per logical core and can exceed 100%. Memory is the resident set.
public struct ProcessSnapshot: Sendable, Equatable {
    public let pid: Int32
    public let name: String
    public let cpuPercent: Double
    public let memoryBytes: UInt64
    public let threadCount: Int?
    /// Relative impact for this PID over the latest interval. Neither watts nor a percentage.
    public let energyImpact: Double?
    public let disk: ProcessDiskUsage?
    /// Executable path, empty if the process is inaccessible.
    public let path: String

    public init(
        pid: Int32,
        name: String,
        cpuPercent: Double,
        memoryBytes: UInt64,
        threadCount: Int? = nil,
        energyImpact: Double? = nil,
        disk: ProcessDiskUsage? = nil,
        path: String = "",
    ) {
        self.pid = pid
        self.name = name
        self.cpuPercent = cpuPercent
        self.memoryBytes = memoryBytes
        self.threadCount = threadCount
        self.energyImpact = energyImpact
        self.disk = disk
        self.path = path
    }
}
