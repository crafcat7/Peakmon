import AppKit
import PeakmonBridge
import PeakmonMetrics

enum Format {
    static func pressure(_ value: Double, language: AppLanguage = .system) -> String {
        switch MemoryPressureLevel(rawValue: value) {
        case .normal: language.localized("Normal")
        case .warning: language.localized("Warning")
        case .critical: language.localized("Critical")
        case nil: "—"
        }
    }

    static func amount(_ n: Double?, kind: MetricKind? = nil, compact: Bool = false) -> String {
        guard var n, n.isFinite, n >= 0 else { return "—" }
        let factor = kind?.byteBase ?? 1024
        var units = ["B", "KB", "MB", "GB", "TB"]
        while n >= factor && units.count > 1 {
            n /= factor
            units.removeFirst()
        }
        let precise = (kind == .memoryUsed || kind?.isDiskCapacity == true) && !compact
        let digits = precise || n < 10 ? 2 : n < 100 ? 1 : 0
        return value(n, digits: digits) + (compact ? "" : " ") + units[0]
            + (kind?.unit == .bytesPerSecond ? "/s" : "")
    }
    static func value(_ n: Double?, digits: Int = 1) -> String {
        guard let n, n.isFinite else { return "—" }
        return String(format: "%.*f", digits, n)
    }

    /// Activity Monitor can show throughput in decimal bits per second.
    static func networkBits(_ bytes: Double?) -> String {
        guard let bytes, bytes >= 0, (bytes * 8).isFinite else { return "—" }
        var bits = bytes * 8
        for unit in ["b/s", "kb/s", "Mb/s", "Gb/s", "Tb/s"] {
            if bits < 999.995 || unit == "Tb/s" {
                return value(bits, digits: 2) + " " + unit
            }
            bits /= 1000
        }
        return "—"
    }
}

extension MetricKind {
    var isDiskCapacity: Bool { self == .diskUsed || self == .diskTotal }

    // Storage and transfer rates use decimal units. RAM and process footprints use binary units.
    var byteBase: Double { isDiskCapacity || unit == .bytesPerSecond ? 1000 : 1024 }

    var titleKey: String {
        switch self {
        case .cpuTotal: "CPU"
        case .gpuUtilization: "GPU"
        case .powerSystem: "System power"
        case .fanLeftRPM: "Left fan"
        case .fanRightRPM: "Right fan"
        case .memoryPressure, .memoryUsed: "Memory"
        case .memorySwapUsed: "Swap used"
        case .memoryPressureLevel: "Memory pressure level"
        case .thermalGPU: "GPU temperature"
        case .netInRate: "Download"
        case .netOutRate: "Upload"
        case .thermalCPU: "CPU temperature"
        case .diskReadRate: "Disk read"
        case .diskWriteRate: "Disk write"
        case .diskUsed: "Disk"
        case .batteryLevel: "Battery"
        default: rawValue
        }
    }
    var suffix: String {
        switch unit {
        case .watts: " W"
        case .bytesPerSecond: " MB/s"
        case .bytes: " GB"
        case .celsius: " °C"
        case .rpm: " rpm"
        case .count, .ratio: ""
        case .percent: "%"
        }
    }
    func scaled(_ n: Double) -> Double {
        switch unit {
        case .bytesPerSecond: n / 1_000_000
        case .bytes: n / (byteBase * byteBase * byteBase)
        default: n
        }
    }
    func displayValue(_ raw: Double?, language: AppLanguage = .system) -> String {
        guard let raw else { return "—" }
        return formatted(raw, language: language)
    }
    func formatted(_ raw: Double, language: AppLanguage = .system) -> String {
        if self == .memoryPressureLevel { return Format.pressure(raw, language: language) }
        if unit == .bytes || unit == .bytesPerSecond { return Format.amount(raw, kind: self) }
        return Format.value(scaled(raw), digits: unit == .count || unit == .rpm ? 0 : 1) + suffix
    }
}

extension MetricUnit {
    var fixedChartMaximum: Double? { self == .percent ? 100 : nil }
}
