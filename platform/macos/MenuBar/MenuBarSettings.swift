import Foundation
import Observation
import PeakmonMetrics

enum MenuBarSegment: String, CaseIterable, Identifiable {
    case cpuPercent, memoryPercent, gpuPercent, powerWatts, batteryPercent
    case download, upload, diskRead, diskWrite, diskUsed
    case cpuTemperature, leftFan, rightFan, recentIssues

    var id: String { rawValue }

    var metric: MetricKind? {
        switch self {
        case .cpuPercent: .cpuTotal
        case .memoryPercent: .memoryUsedPercent
        case .gpuPercent: .gpuUtilization
        case .powerWatts: .powerSystem
        case .batteryPercent: .batteryLevel
        case .download: .netInRate
        case .upload: .netOutRate
        case .diskRead: .diskReadRate
        case .diskWrite: .diskWriteRate
        case .diskUsed: .diskUsed
        case .cpuTemperature: .thermalCPU
        case .leftFan: .fanLeftRPM
        case .rightFan: .fanRightRPM
        case .recentIssues: nil
        }
    }

    var titleKey: String {
        switch self {
        case .memoryPercent: "Memory usage"
        case .diskUsed: "Disk space used"
        default: metric?.titleKey ?? "Anomalies in the last hour"
        }
    }

    static func number(for kind: MetricKind) -> Self? {
        allCases.first { $0.metric == kind }
    }
}

@MainActor @Observable
final class MenuBarSettings {
    private let defaults: UserDefaults
    private(set) var segments: [MenuBarSegment]
    @ObservationIgnored var changed: () -> Void = {}

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let raw = defaults.string(forKey: "menuBarSegments")
        let saved = Self.decode(raw ?? "")
        if !saved.isEmpty {
            segments = saved
        } else if let key = defaults.string(forKey: "menuBarMetric"), let kind = MetricKind(rawValue: key),
            let segment = MenuBarSegment.number(for: kind)
        {
            segments = [segment]
        } else {
            segments = [.cpuPercent]
        }
        if raw != nil && raw != segments.map(\.rawValue).joined(separator: ",") { persist() }
    }

    // Preserve the readings selected in earlier 2.0 builds, in first-seen order.
    private static func decode(_ raw: String) -> [MenuBarSegment] {
        var result: [MenuBarSegment] = []
        for key in raw.split(separator: ",") {
            let readings: [MenuBarSegment]
            switch key {
            case "cpuGraph": readings = [.cpuPercent]
            case "memoryGraph": readings = [.memoryPercent]
            case "gpuGraph": readings = [.gpuPercent]
            case "powerGraph": readings = [.powerWatts]
            case "networkRate", "networkGraph": readings = [.download, .upload]
            case "diskRate", "diskGraph": readings = [.diskRead, .diskWrite]
            default: readings = MenuBarSegment(rawValue: String(key)).map { [$0] } ?? []
            }
            for reading in readings where !result.contains(reading) { result.append(reading) }
        }
        return result
    }

    private func persist() {
        defaults.set(segments.map(\.rawValue).joined(separator: ","), forKey: "menuBarSegments")
        if segments.count == 1, let kind = segments[0].metric {
            defaults.set(kind.rawValue, forKey: "menuBarMetric")
        }
    }

    func set(_ selection: [MenuBarSegment]) {
        guard !selection.isEmpty, selection != segments, Set(selection).count == selection.count else {
            return
        }
        segments = selection
        persist()
        changed()
    }

    func toggle(_ segment: MenuBarSegment) {
        set(segments.contains(segment) ? segments.filter { $0 != segment } : segments + [segment])
    }

    func move(_ segment: MenuBarSegment, to destination: Int) {
        guard let index = segments.firstIndex(of: segment), segments.indices.contains(destination) else {
            return
        }
        var order = segments
        order.remove(at: index)
        order.insert(segment, at: destination)
        set(order)
    }
}
