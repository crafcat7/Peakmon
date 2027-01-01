import Foundation
import Observation
import PeakmonBridge
import PeakmonMetrics

@MainActor @Observable
final class FloatingBarSettings {
    enum Readings: String {
        case activity, resources, custom

        var preset: [MenuBarSegment] {
            let kinds = self == .resources ? DesktopSample.resources : DesktopSample.activity
            return kinds.compactMap(MenuBarSegment.number(for:))
        }
    }

    static let maximumFields = 6
    private let defaults: UserDefaults
    private var custom: [MenuBarSegment]
    @ObservationIgnored var changed: () -> Void = {}

    var enabled: Bool {
        didSet {
            defaults.set(enabled, forKey: "floatingBarEnabled")
            changed()
        }
    }
    var autoHide: Bool {
        didSet {
            defaults.set(autoHide, forKey: "floatingBarAutoHide")
            changed()
        }
    }
    var placement: EdgePlacement {
        didSet {
            defaults.set(try? JSONEncoder().encode(placement), forKey: "floatingBarPlacement")
            changed()
        }
    }
    var readings: Readings {
        didSet {
            guard readings != oldValue else { return }
            if readings == .custom && custom.isEmpty { saveCustom(oldValue.preset) }
            defaults.set(readings.rawValue, forKey: "floatingBarReadings")
            changed()
        }
    }

    var segments: [MenuBarSegment] {
        readings == .custom && !custom.isEmpty ? custom : readings.preset
    }

    private func saveCustom(_ fields: [MenuBarSegment]) {
        custom = fields
        defaults.set(fields.map(\.rawValue), forKey: "floatingBarFields")
    }

    private func replaceCustom(_ fields: [MenuBarSegment]) {
        guard readings == .custom, (1...Self.maximumFields).contains(fields.count),
            fields != custom
        else { return }
        saveCustom(fields)
        changed()
    }

    func toggle(_ field: MenuBarSegment) {
        let fields = segments
        replaceCustom(fields.contains(field) ? fields.filter { $0 != field } : fields + [field])
    }

    func move(_ index: Int, up: Bool) {
        var fields = segments
        guard fields.indices.contains(index) else { return }
        let destination = index + (up ? -1 : 1)
        guard fields.indices.contains(destination) else { return }
        fields.swapAt(index, destination)
        replaceCustom(fields)
    }

    func resetCustom() { replaceCustom(Readings.activity.preset) }

    init(defaults: UserDefaults = .standard, showOnce: Bool = false) {
        self.defaults = defaults
        // Read the two previous widgets only as fallbacks. An explicit off must
        // win on the next launch, and --bar must never persist a temporary show.
        let strip = defaults.bool(forKey: "floatingBar")
        let narrow = defaults.bool(forKey: "edgeBarEnabled")
        let lastDock = defaults.data(forKey: "edgeBarPlacement")
        let usedEdge = narrow || lastDock != nil || defaults.object(forKey: "edgeBarAutoHide") != nil
        let stripOnly = strip && !usedEdge
        let savedEnabled =
            defaults.object(forKey: "floatingBarEnabled") == nil
            ? strip || narrow : defaults.bool(forKey: "floatingBarEnabled")
        enabled = showOnce || savedEnabled
        autoHide =
            (defaults.object(forKey: "floatingBarAutoHide") as? Bool)
            ?? (defaults.object(forKey: "edgeBarAutoHide") as? Bool) ?? !stripOnly
        placement =
            (defaults.data(forKey: "floatingBarPlacement") ?? lastDock).flatMap {
                try? JSONDecoder().decode(EdgePlacement.self, from: $0)
            } ?? EdgePlacement(side: usedEdge ? .right : .top)
        var fields: [MenuBarSegment] = []
        for key in defaults.stringArray(forKey: "floatingBarFields") ?? [] {
            guard let field = MenuBarSegment(rawValue: key), !fields.contains(field) else { continue }
            fields.append(field)
            if fields.count == Self.maximumFields { break }
        }
        custom = fields
        readings =
            defaults.string(forKey: "floatingBarReadings").flatMap(Readings.init(rawValue:))
            ?? (stripOnly ? .resources : .custom)
    }
}
