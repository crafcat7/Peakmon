import CPeakmon
import PeakmonSensors

public struct CPUFrame: Sendable {
    public enum State: Sendable {
        case warmingUp, ready, unavailable, stale
    }

    public let revision: UInt64
    public let sampledAtMs: UInt64?
    public let state: State
    public let percent: Double?
    public let menuBar: String
    public let popCover: String
    public var dashboard: String { popCover }

    public struct Point: Sendable, Equatable {
        public let ageMs: UInt64
        public let percent: Double
        public let user: Double
        public let system: Double
        public let idle: Double
        public let startsSegment: Bool
    }

    public struct Summary: Sendable, Equatable {
        public let minimum: Double
        public let maximum: Double
        public let average: Double
    }

    public static let trendWindowMs = UInt64(PEAKMON_CPU_TREND_MS)
    public let summary: Summary?
    public let trend: [Point]

    fileprivate init(
        _ frame: PeakmonCPUFrame, atMs: UInt64, info: PeakmonCPUTrendV2, points: [PeakmonCPUPointV2]
    ) {
        revision = frame.revision
        sampledAtMs = frame.sampled_at_ms == .max ? nil : frame.sampled_at_ms
        switch frame.state {
        case PEAKMON_CPU_WARMING_UP: state = .warmingUp
        case PEAKMON_CPU_READY: state = .ready
        case PEAKMON_CPU_UNAVAILABLE: state = .unavailable
        case PEAKMON_CPU_STALE: state = .stale
        default: preconditionFailure("Unknown CPU bridge state")
        }
        percent = state == .ready ? frame.percent : nil
        menuBar = Self.text(frame.menu)
        popCover = Self.text(frame.popcover)
        summary =
            info.count == 0
            ? nil : Summary(minimum: info.minimum, maximum: info.maximum, average: info.average)
        trend = points.prefix(Int(info.count)).map {
            Point(
                ageMs: atMs - $0.sample.at_ms, percent: $0.sample.percent,
                user: $0.user, system: $0.system, idle: $0.idle,
                startsSegment: $0.sample.starts_segment != 0)
        }
    }

    private static func text<T>(_ bytes: T) -> String {
        withUnsafeBytes(of: bytes) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }
}

/// One owner of the Rust accumulator. Keep this instance on the sampling task.
public final class CPUStream {
    private let handle: OpaquePointer
    private var buffer = Array(repeating: PeakmonCPUPointV2(), count: Int(PEAKMON_CPU_TREND_CAPACITY))

    public init(maxAgeMs: UInt64) {
        handle = peakmon_cpu_new_v1(maxAgeMs)!
    }

    deinit { peakmon_cpu_free_v1(handle) }

    public func reset() { peakmon_cpu_reset_v1(handle) }

    public func push(_ ticks: CPUTicks?, atMs: UInt64, includeTrend: Bool = true) -> CPUFrame {
        var raw = PeakmonCPUTicks()
        if let ticks {
            raw.user = ticks.user
            raw.system = ticks.system
            raw.idle = ticks.idle
            raw.nice = ticks.nice
            raw.available = 1
        }
        let frame = peakmon_cpu_push_v1(handle, atMs, raw)
        // Rust keeps recording while the panels are closed. Only copy points for a visible chart.
        let info =
            includeTrend
            ? peakmon_cpu_trend_v2(handle, &buffer, PEAKMON_CPU_TREND_CAPACITY)
            : PeakmonCPUTrendV2()
        precondition(info.count <= PEAKMON_CPU_TREND_CAPACITY)
        return CPUFrame(frame, atMs: atMs, info: info, points: buffer)
    }
}
