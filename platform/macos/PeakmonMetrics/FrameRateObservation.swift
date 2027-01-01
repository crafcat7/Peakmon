import Foundation

/// One fixed presentation source. Sources are never summed into an app FPS.
public struct FrameRateSource: Equatable, Sendable {
    private let id: String
    public let name: String

    package init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

/// A recorded interval; polling time must not replace its original timestamps.
public struct FrameRateReading: Equatable, Sendable {
    public let source: FrameRateSource
    public let intervalStart: Date
    public let intervalEnd: Date
    public let framesPerSecond: Double

    package init(
        source: FrameRateSource,
        intervalStart: Date,
        intervalEnd: Date,
        framesPerSecond: Double,
    ) {
        self.source = source
        self.intervalStart = intervalStart
        self.intervalEnd = intervalEnd
        self.framesPerSecond = framesPerSecond
    }

    fileprivate var duration: TimeInterval { intervalEnd.timeIntervalSince(intervalStart) }

    fileprivate var isValid: Bool {
        intervalStart.timeIntervalSince1970.isFinite
            && intervalEnd.timeIntervalSince1970.isFinite
            && duration > 0
            && framesPerSecond.isFinite
            && framesPerSecond >= 0
    }
}

/// Bounded, source-specific results for one user-initiated observation.
public struct FPSSession: Sendable {
    public static let observationDuration: TimeInterval = 60
    public private(set) var source: FrameRateSource?
    public private(set) var startedAt: Date?
    public private(set) var endedAt: Date?
    public private(set) var readings: [FrameRateReading] = []
    private static let readingLimit = 180

    /// Only measured time contributes. Valid idle intervals count, gaps do not.
    public var averageFPS: Double? {
        var duration = 0.0
        var frames = 0.0
        for reading in readings {
            duration += reading.duration
            frames += reading.framesPerSecond * reading.duration
        }
        return duration > 0 ? frames / duration : nil
    }

    package init() {}

    package mutating func begin(source: FrameRateSource, at date: Date = .now) {
        self.source = source
        startedAt = date
        endedAt = nil
        readings.removeAll(keepingCapacity: true)
    }

    package mutating func ingest(_ batch: [FrameRateReading]) {
        guard let source, let startedAt, endedAt == nil else { return }
        let end = startedAt.addingTimeInterval(Self.observationDuration)
        // New intervals normally append. For overlapping batches the earlier
        // batch wins, with the last valid reading winning within each batch.
        for reading in batch.reversed() {
            guard reading.source == source, reading.isValid,
                reading.intervalStart >= startedAt, reading.intervalEnd <= end
            else { continue }
            if let last = readings.last, reading.intervalEnd <= last.intervalEnd {
                guard !readings.contains(where: {
                    $0.intervalStart == reading.intervalStart && $0.intervalEnd == reading.intervalEnd
                }) else { continue }
                let index = readings.firstIndex { $0.intervalEnd > reading.intervalEnd } ?? readings.endIndex
                readings.insert(reading, at: index)
            } else {
                readings.append(reading)
            }
        }
        if readings.count > Self.readingLimit { readings.removeFirst(readings.count - Self.readingLimit) }
    }

    package mutating func finish(at date: Date = .now) {
        guard let startedAt, endedAt == nil else { return }
        endedAt = min(startedAt.addingTimeInterval(Self.observationDuration), max(startedAt, date))
        if let endedAt {
            readings.removeAll { $0.intervalEnd > endedAt }
        }
    }
}
