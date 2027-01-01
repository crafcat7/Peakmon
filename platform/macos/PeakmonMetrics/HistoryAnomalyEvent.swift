import Foundation

package enum AnomalyKind: Hashable, Sendable {
    case cpuSustainedHigh
    case gpuSustainedHigh
    case memoryPressure
    case memorySwapHigh
    case powerSustainedHigh
    case diskReadSustainedHigh
    case diskWriteSustainedHigh
    case networkInSustainedHigh
    case networkOutSustainedHigh
    case thermalCPUHigh
    case thermalGPUHigh
}

package enum AnomalySeverity: Int, Comparable, Sendable {
    case low = 1
    case medium = 2
    case high = 3

    package static func < (lhs: AnomalySeverity, rhs: AnomalySeverity) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

/// Process context stays in memory and excludes executable paths.
public struct AnomalyProcess: Equatable, Sendable {
    public let pid: Int32
    public let name: String
    public let cpuPercent: Double
    public let memoryBytes: UInt64

    package init(pid: Int32, name: String, cpuPercent: Double, memoryBytes: UInt64) {
        self.pid = pid
        self.name = name
        self.cpuPercent = cpuPercent
        self.memoryBytes = memoryBytes
    }
}

/// One reportable interval. Only the detector can merge intervals or attach processes.
public struct HistoryAnomalyEvent: Sendable {
    public let id: UUID
    package let kind: AnomalyKind
    public let metricKind: MetricKind
    let unit: MetricUnit
    public internal(set) var startDate: Date
    public internal(set) var endDate: Date
    package internal(set) var severity: AnomalySeverity
    public let reason: String
    public internal(set) var peakValue: Double
    public internal(set) var processes: [AnomalyProcess]
}
