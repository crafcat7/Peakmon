import AppKit
import PeakmonBridge
import PeakmonMetrics

enum PopCoverLayout: String {
    case standard, resources, processes, menu, metrics

    var isSection: Bool {
        switch self {
        case .standard, .resources, .processes: true
        case .menu, .metrics: false
        }
    }

    var size: CGSize {
        switch self {
        case .standard: CGSize(width: 336, height: 360)
        case .resources: CGSize(width: 336, height: 468)
        case .processes: CGSize(width: 336, height: 460)
        case .menu: CGSize(width: 336, height: 384)
        case .metrics: CGSize(width: 336, height: 492)
        }
    }
}

/// Keep the previous application active while the panel owns keyboard focus.
@MainActor
final class PopCoverPanel: NSPanel {
    private var anchor: NSStatusBarButton?
    private var outsideClick: Any?
    private var previousApplication: pid_t?
    private var host: OverlayHost?
    private var openedAsMenu = false
    private(set) var latest: CPUFrame?
    private(set) var timestamp = Date()
    private let dashboard: DashboardController
    private let defaults: UserDefaults
    private static let sectionKey = "popCoverSection"

    private var rememberedSection: PopCoverLayout {
        guard let raw = defaults.string(forKey: Self.sectionKey),
            let layout = PopCoverLayout(rawValue: raw), layout.isSection
        else { return .standard }
        return layout
    }

    override var canBecomeKey: Bool { true }

    private let openCPU: (CPUFrame?, Date) -> Void

    init(
        dashboard: DashboardController, defaults: UserDefaults = .standard,
        openCPU: @escaping (CPUFrame?, Date) -> Void
    ) {
        self.dashboard = dashboard
        self.defaults = defaults
        self.openCPU = openCPU
        super.init(
            contentRect: NSRect(origin: .zero, size: PopCoverLayout.standard.size),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        title = "Peakmon"
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        level = .popUpMenu
        collectionBehavior = [.transient, .moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
    }

    func present(
        from button: NSStatusBarButton, frame: CPUFrame?, timestamp: Date, layout: PopCoverLayout? = nil
    ) {
        let target = layout ?? rememberedSection
        if isVisible {
            resize(to: target)
            return
        }
        dashboard.statusQuick = target
        openedAsMenu = !target.isSection
        anchor = button
        update(frame, timestamp: timestamp)
    }

    private func position(below button: NSStatusBarButton) -> Bool {
        guard let window = button.window, let screen = window.screen else { return false }
        let bounds = window.convertToScreen(button.convert(button.bounds, to: nil))
        // At launch the status item's remote window can still be at the
        // origin. Wait for its real menu bar position on the next poll.
        guard !bounds.isEmpty, bounds.midY > screen.frame.midY else { return false }
        let workArea = screen.visibleFrame.insetBy(dx: 8, dy: 6)
        let size = (dashboard.statusQuick ?? .standard).size
        let x = max(workArea.minX, min(bounds.midX - size.width / 2, workArea.maxX - size.width))
        let y = max(workArea.minY, min(bounds.minY - 6, workArea.maxY) - size.height)
        let origin = NSPoint(x: round(x), y: round(y))
        let target = NSRect(origin: origin, size: size)
        if frame != target { setFrame(target, display: true) }
        return true
    }

    private func show(anchoredTo button: NSStatusBarButton) {
        animationBehavior = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? .none : .utilityWindow
        previousApplication = NSWorkspace.shared.frontmostApplication?.processIdentifier
        makeKeyAndOrderFront(nil)
        button.highlight(true)
        button.setAccessibilityExpanded(true)
        outsideClick = NSEvent.addGlobalMonitorForEvents(matching: [
            .leftMouseDown, .rightMouseDown, .otherMouseDown,
        ]) {
            [weak self] _ in self?.dismissUnlessOverAnchor()
        }
        // A nonactivating panel can resign key while AppKit is still handing off
        // the status item or tracking a menu. Close on actual context changes.
        NotificationCenter.default.addObserver(
            self, selector: #selector(windowChanged),
            name: NSWindow.didBecomeKeyNotification, object: nil)
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(
            self, selector: #selector(applicationChanged),
            name: NSWorkspace.didActivateApplicationNotification, object: nil)
        workspace.addObserver(
            self, selector: #selector(spaceChanged),
            name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
    }

    @objc private func windowChanged(_ notification: Notification) {
        guard let other = notification.object as? NSWindow else { return }
        if other === dashboard.window { dismiss() }
    }

    @objc private func applicationChanged(_ notification: Notification) {
        guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
            app.processIdentifier != previousApplication, app.processIdentifier != getpid()
        else { return }
        dismiss()
    }

    @objc private func spaceChanged(_ notification: Notification) { dismiss() }

    func update(_ frame: CPUFrame?, timestamp: Date) {
        guard let anchor else { return }
        guard position(below: anchor) else {
            if isVisible { dismiss() }
            return
        }
        latest = frame
        self.timestamp = timestamp
        let name: NSAppearance.Name? =
            dashboard.appearance == .system ? nil : (dashboard.appearance == .dark ? .darkAqua : .aqua)
        if appearance?.name != name { appearance = name.flatMap { NSAppearance(named: $0) } }
        if host == nil {
            let overlay = OverlayHost(
                frame: NSRect(origin: .zero, size: self.frame.size),
                input: { [weak self] in self?.input() ?? [:] },
                action: { [weak self] in self?.performPanelAction($0) })
            host = overlay
            contentView = overlay
        }
        host?.refresh(material: dashboard.themes.material)
        if !isVisible && outsideClick == nil {
            show(anchoredTo: anchor)
            makeFirstResponder(host?.scene)
        }
    }

    private func input() -> [String: Any] {
        var data = dashboard.sceneInput("quick")
        // A frame-only publication can arrive without a dashboard sample.
        // Ordinary polls already have their CPU series in the shared adapter.
        if dashboard.sample == nil {
            data["cpu"] = latest?.percent
            data["lines"] = MiruiActivity(cpu: latest, sample: nil, window: .quick)
        }
        data["quick"] = (dashboard.statusQuick ?? .standard).rawValue
        data["model"] = MacDetails.current.model
        data["canReset"] = dashboard.themes.active != nil
        if dashboard.statusQuick == .menu {
            data["floating"] = dashboard.barSettings.enabled
            let readout = MenuBarReadout(
                dashboard.menuBar.segments, frame: latest, sample: dashboard.sample,
                language: dashboard.language)
            data["statusDetails"] = readout.details
        } else if dashboard.statusQuick == .metrics {
            let all = MenuBarReadout(
                MenuBarSegment.allCases, frame: latest, sample: dashboard.sample, language: dashboard.language
            )
            data["choices"] = all.fields.map {
                [
                    "id": $0.segment.rawValue, "name": dashboard.localized($0.segment.titleKey),
                    "value": $0.detail,
                ]
            }
            data["order"] = dashboard.menuBar.segments.map(\.rawValue)
        }
        data["measuring"] = dashboard.sample?.measuringProcesses ?? true
        return data
    }

    private func resize(to layout: PopCoverLayout) {
        guard anchor != nil else { return }
        if dashboard.statusQuick != layout {
            host?.scene.scene.event("focus", x: -1, y: -1)
        }
        if layout.isSection { openedAsMenu = false }
        dashboard.statusQuick = layout
        update(latest, timestamp: timestamp)
    }

    // mirui uses quick:standard for both a section collapse and the menu's
    // return button. Only a choice inside the monitoring view changes storage.
    private func navigate(to layout: PopCoverLayout) {
        guard let current = dashboard.statusQuick, anchor != nil else { return }
        if !current.isSection && layout == .standard {
            resize(to: rememberedSection)
            return
        }
        if current.isSection, layout.isSection, current != layout {
            defaults.set(layout.rawValue, forKey: Self.sectionKey)
        }
        resize(to: layout)
    }

    func performPanelAction(_ action: String) {
        if action.hasPrefix("quick:"), let layout = PopCoverLayout(rawValue: String(action.dropFirst(6))) {
            navigate(to: layout)
            return
        }
        switch action {
        case "back" where dashboard.statusQuick == .metrics:
            resize(to: .menu)
        case "back" where dashboard.statusQuick == .menu && openedAsMenu:
            dismiss()
        case "back" where dashboard.statusQuick != .standard:
            navigate(to: .standard)
        case "close", "back": dismiss()
        case "reset":
            dashboard.dispatch("reset")
            resize(to: rememberedSection)
        case "quit": NSApp.terminate(nil)
        case "page:overview", "page:settings", "page:history":
            dismiss()
            openCPU(latest, timestamp)
            if action == "page:settings" { dashboard.tab = .settings }
            if action == "page:history" { dashboard.tab = .history }
        case "page:bar":
            dismiss()
            dashboard.barSettings.enabled.toggle()
        case "menuReset":
            dashboard.dispatch(action)
            resize(to: .metrics)
        case "customize":
            dismiss()
            openCPU(latest, timestamp)
            dashboard.tab = .settings
            dashboard.editingMenuBar = true
        default:
            if action.hasPrefix("toggle:") {
                dashboard.dispatch(action)
                resize(to: .metrics)
            } else if let kind = panelMetric(action) {
                dismiss()
                openCPU(latest, timestamp)
                dashboard.emphasize(kind)
            } else if action.hasPrefix("process:"), let pid = Int32(action.dropFirst(8)) {
                dismiss()
                openCPU(latest, timestamp)
                dashboard.processDisk = false
                dashboard.processFilter = String(pid)
            }
        }
    }

    func dismiss() {
        guard let button = anchor else { return }
        anchor = nil
        dashboard.statusQuick = nil
        if let outsideClick {
            NSEvent.removeMonitor(outsideClick)
            self.outsideClick = nil
        }
        NotificationCenter.default.removeObserver(self, name: NSWindow.didBecomeKeyNotification, object: nil)
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.removeObserver(self, name: NSWorkspace.didActivateApplicationNotification, object: nil)
        workspace.removeObserver(self, name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        previousApplication = nil
        host?.scene.scene.event("focus", x: -1, y: -1)
        host?.scene.scene.event("leave")
        button.highlight(false)
        button.setAccessibilityExpanded(false)
        orderOut(nil)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
            event.charactersIgnoringModifiers == "q"
        {
            NSApp.terminate(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func cancelOperation(_ sender: Any?) {
        performPanelAction("back")
    }

    private func dismissUnlessOverAnchor() {
        // The button's mouse-up toggles the panel. Closing on mouse-down as
        // well would immediately reopen it on the second click.
        if let button = anchor, let window = button.window,
            window.convertToScreen(button.convert(button.bounds, to: nil)).contains(NSEvent.mouseLocation)
        {
            return
        }
        dismiss()
    }
}

func panelMetric(_ action: String) -> MetricKind? {
    switch action {
    case "metric:cpu": .cpuTotal
    case "metric:gpu": .gpuUtilization
    case "metric:power": .powerSystem
    case "metric:memory": .memoryUsedPercent
    case "metric:network": .netInRate
    default: nil
    }
}
