import AppKit
import Observation
import PeakmonBridge
import PeakmonMetrics

@MainActor
@Observable
final class DashboardController: NSObject, NSWindowDelegate {
    enum Tab { case overview, history, settings }
    enum Appearance: String { case system, light, dark }
    enum UpdateState: String { case idle, checking, current, available, failed }

    private(set) var updateState = UpdateState.idle
    private var releaseURL: URL?

    func checkForUpdates() {
        guard updateState != .checking else { return }
        updateState = .checking
        releaseURL = nil
        Task { [weak self] in
            do {
                let url = try await AppRelease.check()
                self?.releaseURL = url
                self?.updateState = url == nil ? .current : .available
            } catch {
                self?.updateState = .failed
            }
            if self?.tab == .settings { self?.host?.refresh() }
        }
    }

    func openRelease() {
        if let releaseURL, !NSWorkspace.shared.open(releaseURL) { updateState = .failed }
    }

    private let defaults: UserDefaults
    @ObservationIgnored var languageChanged: () -> Void = {}
    var language: AppLanguage {
        didSet {
            defaults.set(language.rawValue, forKey: "appLanguage")
            guard language != oldValue else { return }
            languageChanged()
            host?.refresh()
        }
    }
    func localized(_ key: String) -> String { language.localized(key) }

    let themes: ThemeRegistry
    let barSettings: FloatingBarSettings
    let menuBar: MenuBarSettings
    var editingMenuBar = false {
        didSet {
            if editingMenuBar {
                host?.handle("menu")
                editingMenuBar = false
            }
        }
    }
    var menuBarWidth: CGFloat = 0
    init(
        themes: ThemeRegistry = ThemeRegistry(), barSettings: FloatingBarSettings = FloatingBarSettings(),
        menuBar: MenuBarSettings = MenuBarSettings(), defaults: UserDefaults = .standard
    ) {
        self.defaults = defaults
        language = AppLanguage(rawValue: defaults.string(forKey: "appLanguage") ?? "") ?? .system
        self.menuBar = menuBar
        self.barSettings = barSettings
        self.themes = themes
        super.init()
    }
    var sample: DesktopSample?
    var statusQuick: PopCoverLayout?
    var barTucked = false
    var processFilter: String {
        get { host?.scene.query ?? "" }
        set { host?.handle("query", text: newValue) }
    }
    var processDisk = false
    private(set) var emphasizedMetric: MetricKind?
    @ObservationIgnored private var emphasis: Task<Void, Never>?
    func emphasize(_ kind: MetricKind) {
        emphasis?.cancel()
        emphasizedMetric = kind
        host?.refresh()
        emphasis = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(1500))
            if !Task.isCancelled {
                self?.emphasizedMetric = nil
                self?.host?.refresh()
            }
        }
    }
    var selectedEvent: UUID?
    var historyRange = HistoryRange.oneHour
    // A manual observation has its own time axis, independent of the metric window.
    enum HistorySelection: Equatable {
        case metric(MetricKind)
        case frameRate
    }
    private(set) var historySelection = HistorySelection.metric(.cpuTotal)
    func selectHistory(_ selection: HistorySelection, eventID: UUID? = nil) {
        historySelection = selection
        selectedEvent = eventID
    }

    var fpsSession: UUID?
    @ObservationIgnored var updateBarAppearance: () -> Void = {}
    var demand: DesktopDemand {
        var result = DesktopDemand()
        let visible = window?.isVisible == true && window?.isMiniaturized == false
        result.detailed = visible && tab == .overview
        result.quickView = statusQuick != nil
        // The metric picker previews every reading, including unselected ones.
        let preview = statusQuick == .metrics
        let extraFields =
            barSettings.enabled && !barTucked && barSettings.readings == .custom
            ? barSettings.segments : []
        result.diskCapacity =
            preview || statusQuick == .resources || menuBar.segments.contains(.diskUsed)
            || extraFields.contains(.diskUsed)
        result.processes = result.detailed || statusQuick == .processes
        result.processDisk = result.detailed && processDisk
        result.fpsSession = fpsSession
        result.recentIssues =
            preview || menuBar.segments.contains(.recentIssues)
            || extraFields.contains(.recentIssues)
        if visible, tab == .history, case .metric(let metric) = historySelection {
            result.history = historyRange
            result.metric = metric
        }
        return result
    }

    @ObservationIgnored private(set) var window: NSWindow?
    @ObservationIgnored private var lastBounds: NSRect?
    private(set) var frame: CPUFrame?
    private(set) var timestamp = Date()
    var tab = Tab.overview {
        didSet { if tab != oldValue { host?.refresh() } }
    }
    var host: MiruiView? { window?.contentView as? MiruiView }
    var appearance = Appearance(rawValue: UserDefaults.standard.string(forKey: "appearance") ?? "") ?? .system
    {
        didSet {
            window?.appearance = windowAppearance
            updateBarAppearance()
            UserDefaults.standard.set(appearance.rawValue, forKey: "appearance")
        }
    }

    private var windowAppearance: NSAppearance? {
        switch appearance {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }

    func openCPU(_ frame: CPUFrame?, timestamp: Date) {
        tab = .overview
        self.frame = frame
        self.timestamp = timestamp
        let isNew = window == nil
        let window = window ?? makeWindow()
        self.window = window
        // The Dock icon follows the Dashboard's lifetime, including minimization.
        // PopCover and the floating bar are independent nonactivating panels.
        if isNew {
            if !NSApp.setActivationPolicy(.regular) {
                NSLog("Peakmon could not show its Dock icon")
            } else if let icon = Bundle.main.image(forResource: "AppIcon") {
                // Use this build's artwork when the menu bar agent acquires a new Dock tile.
                NSApp.applicationIconImage = icon
                NSApp.dockTile.display()
            }
        }
        bringToFront()
        // A new dashboard should start in monitoring mode, with no active text editor.
        host?.refresh()
        if isNew { window.makeFirstResponder(host) }
    }

    /// Dock reopen should restore the same window, tab and search state.
    @discardableResult
    func bringToFront() -> Bool {
        guard let window else { return false }
        if window.isMiniaturized { window.deminiaturize(nil) }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        return true
    }

    func update(_ frame: CPUFrame?, timestamp: Date) {
        guard window != nil else { return }
        self.frame = frame
        self.timestamp = timestamp
        if window?.isVisible == true && window?.isMiniaturized == false { host?.refresh() }
    }

    func windowWillClose(_ notification: Notification) {
        guard let window, notification.object as? NSWindow === window else { return }
        lastBounds = window.frame
        // Release the scene and stop requesting detailed samples.
        self.window = nil
        frame = nil
        if !NSApp.setActivationPolicy(.accessory) {
            NSLog("Peakmon could not hide its Dock icon")
        }
    }

    private func makeWindow() -> NSWindow {
        let rect = NSRect(x: 0, y: 0, width: 1000, height: 720)
        let window = DashboardWindow(
            contentRect: rect,
            styleMask: [.titled, .resizable, .miniaturizable, .closable, .fullSizeContentView],
            backing: .buffered, defer: false)
        window.title = "Peakmon"
        window.delegate = self
        window.appearance = windowAppearance
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.contentMinSize = NSSize(width: 790, height: 558)
        window.toolbarStyle = .unified
        window.toolbar = NSToolbar(identifier: "Peakmon.Dashboard")
        let host = MiruiView(
            frame: rect,
            input: { [weak self] in self?.sceneInput(self?.page ?? "overview") ?? [:] },
            action: { [weak self] in self?.dispatch($0) })
        host.autoresizingMask = [.width, .height]
        window.contentView = host
        if let lastBounds, NSScreen.screens.contains(where: { $0.visibleFrame.contains(lastBounds) }) {
            window.setFrame(lastBounds, display: false)
        } else {
            window.center()
        }
        return window
    }
}

private final class DashboardWindow: NSWindow {
    // The unified toolbar receives mouse events before a full-size content
    // view. Route only declared controls through it, leaving window dragging,
    // double-click zoom and the traffic lights with AppKit.
    private var routingTitleControl = false

    override func sendEvent(_ event: NSEvent) {
        if let host = contentView as? MiruiView {
            switch event.type {
            case .leftMouseDown:
                let p = host.convert(event.locationInWindow, from: nil)
                routingTitleControl =
                    event.locationInWindow.y >= contentLayoutRect.maxY
                    && host.scene.hits.contains { $0.rect.contains(p) }
                if routingTitleControl {
                    host.mouseDown(with: event)
                    return
                }
            case .leftMouseDragged where routingTitleControl:
                host.mouseDragged(with: event)
                return
            case .leftMouseUp where routingTitleControl:
                routingTitleControl = false
                host.mouseUp(with: event)
                return
            default: break
            }
        }
        super.sendEvent(event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command {
            switch event.charactersIgnoringModifiers {
            case "w":
                performClose(nil)
                return true
            case "m":
                performMiniaturize(nil)
                return true
            case "q":
                NSApp.terminate(nil)
                return true
            default: break
            }
        }
        return super.performKeyEquivalent(with: event)
    }
}
