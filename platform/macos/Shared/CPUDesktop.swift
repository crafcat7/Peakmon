import AppKit
import PeakmonBridge

/// Dispatch one poll and one wall-clock timestamp to all macOS surfaces.
/// Trend positions continue to use the monotonic ages supplied by the engine.
@MainActor
final class CPUDesktop {
    let status: CPUStatusItem
    let dashboard: DashboardController
    let floatingBar: FloatingBar

    init(
        item: NSStatusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength),
        barSettings: FloatingBarSettings? = nil,
        defaults: UserDefaults = .standard
    ) {
        let dashboard = DashboardController(
            barSettings: barSettings ?? FloatingBarSettings(defaults: defaults),
            menuBar: MenuBarSettings(defaults: defaults), defaults: defaults)
        self.dashboard = dashboard
        status = CPUStatusItem(item: item, dashboard: dashboard, defaults: defaults) {
            [weak dashboard] frame, timestamp in
            dashboard?.openCPU(frame, timestamp: timestamp)
        }
        floatingBar = FloatingBar(dashboard: dashboard)
        dashboard.languageChanged = { [weak status, weak floatingBar] in
            status?.updateLanguage()
            floatingBar?.updateLanguage()
        }
        dashboard.updateBarAppearance = { [weak floatingBar] in
            floatingBar?.updateAppearance()
            floatingBar?.refresh()
        }
    }

    func publish(_ sample: DesktopSample) {
        dashboard.sample = sample
        if sample.fpsSession == dashboard.fpsSession && (sample.fpsUnavailable || sample.fps.endedAt != nil) {
            dashboard.fpsSession = nil
        }
        status.display(sample.cpu, timestamp: sample.timestamp)
        dashboard.update(sample.cpu, timestamp: sample.timestamp)
        floatingBar.refresh()
    }

    func display(_ frame: CPUFrame?) {
        if frame == nil { dashboard.sample = nil }
        let timestamp = Date()
        status.display(frame, timestamp: timestamp)
        dashboard.update(frame, timestamp: timestamp)
        floatingBar.refresh()
    }
}

extension Date {
    var cpuClock: String {
        formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).second(.twoDigits))
    }
}
