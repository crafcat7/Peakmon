import AppKit
import PeakmonMetrics

extension NSScreen {
    var edgeDisplayID: UInt32? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}

/// This panel owns its hit region. No global pointer monitor or periodic polling is needed.
@MainActor
final class FloatingBar: NSPanel {
    private let dashboard: DashboardController
    private var settings: FloatingBarSettings { dashboard.barSettings }
    private var host: OverlayHost? { contentView as? OverlayHost }
    private var hideTask: Task<Void, Never>?
    private var drag: (mouse: CGPoint, frame: CGRect)?
    private(set) var workArea = CGRect.zero
    private(set) var tucked = false {
        didSet { dashboard.barTucked = tucked }
    }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    init(dashboard: DashboardController) {
        self.dashboard = dashboard
        super.init(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true
        )
        title = dashboard.localized("Peakmon floating bar")
        isReleasedWhenClosed = false
        // The edge handle is thinner than the default AppKit window minimum.
        minSize = NSSize(width: 1, height: 1)
        isOpaque = false
        backgroundColor = .clear
        level = .floating
        hidesOnDeactivate = false
        isMovable = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        settings.changed = { [weak self] in self?.applySettings() }
        NotificationCenter.default.addObserver(
            self, selector: #selector(displaysChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        applySettings()
    }

    func updateLanguage() {
        title = dashboard.localized("Peakmon floating bar")
        host?.scene.refresh()
    }

    func updateAppearance() {
        switch dashboard.appearance {
        case .system: appearance = nil
        case .light: appearance = NSAppearance(named: .aqua)
        case .dark: appearance = NSAppearance(named: .darkAqua)
        }
    }

    private func applySettings() {
        hideTask?.cancel()
        drag = nil
        guard settings.enabled else {
            orderOut(nil)
            contentView = nil
            tucked = false
            return
        }
        updateAppearance()
        if host == nil {
            let overlay = OverlayHost(
                frame: .zero,
                input: { [weak self] in self?.input() ?? [:] },
                action: { [weak self] in self?.performBarAction($0) })
            overlay.scene.drag = { [weak self] event in
                switch event.type {
                case .leftMouseDown: self?.handleDrag(.began(NSEvent.mouseLocation))
                case .leftMouseDragged: self?.handleDrag(.moved(NSEvent.mouseLocation))
                case .leftMouseUp: self?.handleDrag(.ended(NSEvent.mouseLocation))
                default: break
                }
            }
            overlay.addTrackingArea(
                NSTrackingArea(
                    rect: .zero, options: [.mouseEnteredAndExited, .inVisibleRect, .activeAlways],
                    owner: self, userInfo: nil))
            contentView = overlay
        }
        place(tucked: false)
        orderFrontRegardless()
        scheduleHide(after: .milliseconds(1800))
    }

    @objc private func displaysChanged() {
        guard settings.enabled else { return }
        drag = nil
        hideTask?.cancel()
        place(tucked: tucked)
        if !tucked { scheduleHide() }
    }

    private func place(tucked: Bool) {
        let placement = settings.placement
        let displays = NSScreen.screens
        guard
            let screen = displays.first(where: { $0.edgeDisplayID == placement.display }) ?? NSScreen.main
                ?? displays.first
        else { return }
        workArea = screen.visibleFrame
        self.tucked = tucked
        hasShadow = !tucked
        // Remove the glass view and its fitting size before shrinking to the handle.
        if tucked { host?.refresh(material: .solid) }
        setFrame(placement.frame(in: workArea, hidden: tucked, count: settings.segments.count), display: true)
        if tucked { host?.scene.refresh() } else { host?.refresh(material: dashboard.themes.material) }
    }

    func refresh() {
        guard settings.enabled, !tucked else { return }
        host?.refresh(material: dashboard.themes.material)
    }

    private func input() -> [String: Any] {
        var data = dashboard.sceneInput(settings.placement.horizontal ? "bar" : "narrow")
        data["barReadings"] = settings.readings.rawValue
        data["autoHide"] = settings.autoHide
        data["tucked"] = tucked
        if !tucked && settings.readings == .custom {
            data["barFields"] = customFields()
        } else if settings.readings == .resources {
            data["memoryPercent"] = dashboard.sample?.values[.memoryUsedPercent]
            data["download"] = MetricKind.netInRate.displayValue(dashboard.sample?.values[.netInRate])
        }
        return data
    }

    private func customFields() -> [[String: Any]] {
        let sample = dashboard.sample
        let frame = sample?.cpu ?? dashboard.frame
        let readout = MenuBarReadout(
            settings.segments, frame: frame, sample: sample, language: dashboard.language)
        return readout.fields.map { field in
            let segment = field.segment
            var item: [String: Any] = [
                "id": segment.rawValue, "name": dashboard.localized(segment.titleKey),
                "value": segment == .powerWatts ? field.detail : field.value, "detail": field.detail,
            ]
            if segment == .cpuPercent {
                item["percent"] = frame?.percent
            } else if let kind = segment.metric, kind.unit == .percent {
                item["percent"] = sample?.values[kind]
            } else if segment == .diskUsed, let used = sample?.values[.diskUsed],
                let total = sample?.values[.diskTotal], total > 0
            {
                item["percent"] = 100 * used / total
            }
            return item
        }
    }

    func performBarAction(_ action: String) {
        switch action {
        case "reveal": reveal()
        case "pin": settings.autoHide.toggle()
        case "close": settings.enabled = false
        default:
            let field =
                action.hasPrefix("barMetric:")
                ? MenuBarSegment(rawValue: String(action.dropFirst("barMetric:".count))) : nil
            guard let field = field ?? panelMetric(action).flatMap(MenuBarSegment.number(for:)),
                settings.segments.contains(field)
            else { return }
            let sample = dashboard.sample
            dashboard.openCPU(sample?.cpu, timestamp: sample?.timestamp ?? Date())
            switch field {
            case .diskRead, .diskWrite, .cpuTemperature, .leftFan, .rightFan:
                if let kind = field.metric {
                    if (field == .leftFan || field == .rightFan) && sample?.observed.contains(kind) != true {
                        dashboard.emphasize(kind)
                    } else {
                        dashboard.selectHistory(.metric(kind))
                        dashboard.tab = .history
                    }
                }
            case .recentIssues:
                dashboard.selectHistory(.metric(.cpuTotal))
                dashboard.historyRange = .oneHour
                dashboard.tab = .history
            default:
                if let kind = field.metric { dashboard.emphasize(kind) }
            }
        }
    }

    override func mouseEntered(with event: NSEvent) { reveal() }
    override func mouseExited(with event: NSEvent) { scheduleHide() }

    func reveal() {
        hideTask?.cancel()
        guard tucked, settings.enabled, drag == nil else { return }
        place(tucked: false)
        scheduleHide()
    }

    private var shouldAutoHide: Bool {
        settings.enabled && settings.autoHide && settings.placement.side != nil && drag == nil && isVisible
    }
    func scheduleHide(after delay: Duration = .milliseconds(750)) {
        guard !tucked, shouldAutoHide else { return }
        hideTask?.cancel()
        hideTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: delay) } catch { return }
            guard let self, self.shouldAutoHide, !self.frame.contains(NSEvent.mouseLocation) else { return }
            // Shrink the actual window too, so a hidden bar never blocks the desktop.
            self.place(tucked: true)
        }
    }

    enum Drag {
        case began(CGPoint)
        case moved(CGPoint)
        case ended(CGPoint)
    }

    func handleDrag(_ event: Drag) {
        guard settings.enabled, !tucked else { return }
        switch event {
        case .began(let point):
            hideTask?.cancel()
            drag = (point, frame)
        case .moved(let point):
            guard let drag else { return }
            setFrameOrigin(drag.frame.origin.offset(from: drag.mouse, to: point))
        case .ended(let point):
            guard let drag else { return }
            self.drag = nil
            // A click on the grip at a corner must not switch to the adjacent edge.
            if hypot(point.x - drag.mouse.x, point.y - drag.mouse.y) < 3 {
                setFrameOrigin(drag.frame.origin)
                scheduleHide()
                return
            }
            guard
                let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }) ?? self.screen
                    ?? NSScreen.main
            else { return }
            let origin = drag.frame.origin.offset(from: drag.mouse, to: point)
            settings.placement = .dropped(
                CGRect(origin: origin, size: drag.frame.size),
                cursor: point, in: screen.visibleFrame, display: screen.edgeDisplayID)
        }
    }
}

extension CGPoint {
    fileprivate func offset(from start: CGPoint, to end: CGPoint) -> CGPoint {
        CGPoint(x: x + end.x - start.x, y: y + end.y - start.y)
    }
}
