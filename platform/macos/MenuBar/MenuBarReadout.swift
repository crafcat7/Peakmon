import AppKit
import PeakmonBridge
import PeakmonMetrics

/// The status item and the settings preview share the same layout and formatting.
struct MenuBarReadout {
    struct Field {
        let segment: MenuBarSegment
        let value: String
        let detail: String
    }

    let fields: [Field]
    private let language: AppLanguage
    var details: [String] {
        fields.map { language.localized($0.segment.titleKey) + " " + $0.detail }
    }

    init(
        _ segments: [MenuBarSegment], frame: CPUFrame?, sample: DesktopSample?,
        language: AppLanguage = .system
    ) {
        self.language = language
        let sample = frame == nil ? nil : sample
        fields = segments.map { segment in
            if segment == .cpuPercent {
                return Field(
                    segment: segment, value: frame?.menuBar ?? "—", detail: frame.displayValue(in: language))
            }
            if let kind = segment.metric {
                let raw = sample?.values[kind]
                return Field(
                    segment: segment, value: Self.compact(raw, kind: kind), detail: kind.displayValue(raw))
            }
            let count = sample?.recentIssueCount.map(String.init) ?? "—"
            return Field(segment: segment, value: count, detail: count)
        }
    }

    static func compact(_ raw: Double?, kind: MetricKind) -> String {
        guard let raw, raw.isFinite else { return "—" }
        switch kind.unit {
        case .bytesPerSecond:
            guard raw >= 0 else { return "—" }
            var rate = raw
            // Promote before rounding so 999.5 KB/s never becomes a four-digit field.
            for unit in ["B", "K", "M", "G", "T"] {
                if rate < 999.5 || unit == "T" {
                    let digits = unit != "B" && rate < 9.95 ? 1 : 0
                    return Format.value(rate, digits: digits) + unit
                }
                rate /= 1000
            }
            return "—"
        case .percent: return Format.value(raw, digits: 0) + "%"
        case .watts: return Format.value(raw, digits: 0) + "W"
        case .celsius: return Format.value(raw, digits: 0) + "°C"
        case .rpm: return Format.value(raw, digits: 0)
        case .bytes: return Format.amount(raw, kind: kind, compact: true)
        default: return kind.displayValue(raw)
        }
    }

    // The same ordered fields feed the settings preview and the status item.
    // Pairing, typography and final width are computed together by the shared scene.
    var statusInput: [[String: String]] {
        fields.map { field in
            [
                "id": field.segment.rawValue, "title": field.segment.abbreviation(in: language),
                "value": field.value, "reserve": field.segment.reserve,
            ]
        }
    }

    @MainActor
    func render(using scene: MiruiScene, scale: Int) -> MenuBarImage? {
        guard let mask = scene.renderStatus(statusInput, scale: scale) else { return nil }
        return MenuBarImage(mask: mask, scale: scale)
    }
}

struct MenuBarImage {
    let mask: CGImage
    let scale: Int

    var size: NSSize { NSSize(width: mask.width / scale, height: mask.height / scale) }

    var template: NSImage {
        let image = NSImage(cgImage: mask, size: size)
        image.isTemplate = true
        return image
    }
}

extension MenuBarSegment {
    fileprivate func abbreviation(in language: AppLanguage) -> String {
        switch self {
        case .download: "↓"
        case .upload: "↑"
        case .diskRead: "R"
        case .diskWrite: "W"
        case .memoryPercent: language.localized("MEM")
        case .powerWatts: language.localized("PWR")
        case .batteryPercent: language.localized("BAT")
        case .diskUsed: language.localized("Disk")
        case .cpuTemperature: language.localized("Temp")
        case .leftFan: language.localized("Fan L")
        case .rightFan: language.localized("Fan R")
        case .recentIssues: language.localized("Issues")
        default: titleKey
        }
    }

    fileprivate var reserve: String {
        switch self {
        case .cpuPercent, .gpuPercent, .memoryPercent, .batteryPercent: "100%"
        case .download, .upload, .diskRead, .diskWrite: "999M"
        case .diskUsed: "1024MB"
        case .cpuTemperature: "100°C"
        case .powerWatts: "999W"
        case .leftFan, .rightFan: "9999"
        case .recentIssues: "99"
        }
    }
}
