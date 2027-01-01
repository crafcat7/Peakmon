import AppKit
import PeakmonBridge

@MainActor
extension PopCoverCheck {
    static func checkPlacement() {
        // Offset working area on a secondary display. Leave the Dock and menu bar out.
        let work = CGRect(x: -1880, y: -540, width: 1810, height: 1000)
        for side in EdgePlacement.Side.allCases {
            for offset: CGFloat in [0, 0.25, 0.8, 1] {
                let position = EdgePlacement(display: 7, side: side, x: offset, y: offset)
                let full = position.frame(in: work)
                let tab = position.frame(in: work, hidden: true)
                require(work.contains(full) && full.contains(tab))
                require(min(tab.width, tab.height) == 9)
                switch side {
                case .left: require(tab.minX == work.minX && tab.midY == full.midY)
                case .right: require(tab.maxX == work.maxX && tab.midY == full.midY)
                case .bottom: require(tab.minY == work.minY && tab.midX == full.midX)
                case .top: require(tab.maxY == work.maxY && tab.midX == full.midX)
                }
                let result = EdgePlacement.dropped(
                    full, cursor: CGPoint(x: tab.midX, y: tab.midY), in: work, display: 7)
                require(result.side == side && result.display == 7)
                require(result.frame(in: work) == full)
            }
        }
        let left = EdgePlacement(side: .left).frame(in: work)
        let position = CGPoint(x: left.midX + 16, y: left.midY)
        let docked = EdgePlacement.dropped(
            left.offsetBy(dx: 16, dy: 0), cursor: position, in: work, display: 7)
        let detached = EdgePlacement.dropped(
            left.offsetBy(dx: 17, dy: 0), cursor: position, in: work, display: 7)
        require(docked.side == .left && detached.side == nil)
        require(detached.frame(in: work) == detached.frame(in: work, hidden: true))
        let top = EdgePlacement.dropped(
            left.offsetBy(dx: 300, dy: work.maxY - left.maxY),
            cursor: CGPoint(x: left.midX + 300, y: work.maxY - 12), in: work, display: 9)
        require(top.side == .top && top.horizontal && top.display == 9)
        require(work.contains(top.frame(in: work)))
    }

    static func checkBarSettings() {
        let domain = "org.peakmon.bar-migration." + UUID().uuidString
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        func load() -> FloatingBarSettings { FloatingBarSettings(defaults: defaults) }
        require(!load().enabled && load().autoHide)
        require(load().readings == .custom && load().segments == [.cpuPercent, .gpuPercent, .powerWatts])
        require(defaults.object(forKey: "floatingBarFields") == nil)
        require(FloatingBarSettings(defaults: defaults, showOnce: true).enabled && !load().enabled)
        defaults.set(true, forKey: "floatingBar")
        let horizontal = load()
        require(horizontal.enabled && horizontal.placement.side == .top && !horizontal.autoHide)
        require(horizontal.segments.compactMap(\.metric) == DesktopSample.resources)
        defaults.set(false, forKey: "floatingBar")
        defaults.set(true, forKey: "edgeBarEnabled")
        require(load().enabled && load().placement.side == .right && load().autoHide)
        defaults.set(true, forKey: "floatingBar")
        defaults.set(false, forKey: "edgeBarAutoHide")
        // Pre-merge JSON has no freeHorizontal field.
        defaults.set(Data(#"{"display":3,"side":"left","x":0.5,"y":0.32}"#.utf8), forKey: "edgeBarPlacement")
        defaults.set(false, forKey: "edgeBarEnabled")
        let previousDock = load()
        require(previousDock.enabled && !previousDock.autoHide && previousDock.placement.side == .left)
        defaults.set(true, forKey: "edgeBarEnabled")
        let both = load()
        require(
            both.enabled && !both.autoHide
                && both.placement == EdgePlacement(display: 3, side: .left, y: 0.32))
        require(both.segments.compactMap(\.metric) == DesktopSample.activity)
        both.enabled = false
        both.placement = EdgePlacement(display: 9, side: .bottom)
        both.autoHide = true
        both.readings = .resources
        let saved = load()
        require(
            !saved.enabled && saved.autoHide && saved.readings == .resources
                && saved.placement == both.placement)
        require(FloatingBarSettings(defaults: defaults, showOnce: true).enabled && !load().enabled)
        saved.readings = .custom
        require(saved.segments == [.cpuPercent, .memoryPercent, .download])
        saved.toggle(.memoryPercent)
        saved.toggle(.cpuPercent)
        saved.toggle(.download)
        require(load().segments == [.download])
        saved.toggle(.upload)
        saved.move(1, up: true)
        saved.readings = .activity
        let reloaded = load()
        require(reloaded.readings == .activity)
        reloaded.readings = .custom
        require(reloaded.segments == [.upload, .download] && load().readings == .custom)
        defaults.set(["unknown", "upload", "upload", "download"], forKey: "floatingBarFields")
        require(load().segments == [.upload, .download])
        defaults.set(MenuBarSegment.allCases.map(\.rawValue), forKey: "floatingBarFields")
        require(load().segments == Array(MenuBarSegment.allCases.prefix(6)))
        defaults.set(["unknown"], forKey: "floatingBarFields")
        require(load().segments == [.cpuPercent, .gpuPercent, .powerWatts])
    }

    private static func checkBarEditor(
        _ dashboard: DashboardController, bar: FloatingBar, surface: MiruiView, defaults: UserDefaults
    ) {
        let settings = dashboard.barSettings
        let menu = dashboard.menuBar.segments
        let scene = MiruiScene()
        let size = CGSize(width: 790, height: 558)
        func click(_ action: String) {
            let frame = SceneCheckFrame(scene, dashboard.sceneInput("settings"), size: size, scale: 2)
            require(CGRect(origin: .zero, size: size).contains(frame.hit(action)))
            let command = frame.click(action, in: scene)
            if !command.isEmpty { dashboard.dispatch(command) }
        }
        func checkFields(_ fields: [MenuBarSegment]) {
            surface.layoutSubtreeIfNeeded()
            surface.refresh()
            let hits = surface.scene.hits.filter { $0.action.hasPrefix("barMetric:") }
            require(hits.map(\.action) == fields.map { "barMetric:" + $0.rawValue })
            require(hits.allSatisfy { surface.bounds.contains($0.rect) && !$0.label.isEmpty })
            require(settings.segments == fields && FloatingBarSettings(defaults: defaults).segments == fields)
            require(dashboard.menuBar.segments == menu && dashboard.statusQuick == nil)
        }
        click("overlay:bar")
        require(settings.readings == .custom)
        click("barToggle:gpuPercent")
        click("barToggle:powerWatts")
        checkFields([.cpuPercent])
        require(bar.frame.width == 178)
        click("barToggle:download")
        click("barToggle:upload")
        click("barMove:2:up")
        click("barToggle:diskUsed")
        click("barToggle:recentIssues")
        click("barToggle:diskRead")
        let fields: [MenuBarSegment] = [.cpuPercent, .upload, .download, .diskUsed, .recentIssues, .diskRead]
        settings.toggle(.rightFan)
        checkFields(fields)
        require(bar.frame.width == 578 && dashboard.demand.diskCapacity && dashboard.demand.recentIssues)
        click("dismiss")
        click("side:right")
        checkFields(fields)
        require(bar.frame.height == 434 && bar.frame.width == 60)
        click("readings:resources")
        require(!dashboard.demand.diskCapacity && !dashboard.demand.recentIssues)
        click("overlay:bar")
        checkFields(fields)
        click("barReset")
        checkFields([.cpuPercent, .gpuPercent, .powerWatts])
        click("dismiss")
        click("readings:activity")
        click("side:top")
    }

    static func checkFloatingBar() async throws {
        checkPlacement()
        checkBarSettings()
        let domain = "org.peakmon.edge-check." + UUID().uuidString
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let settings = FloatingBarSettings(defaults: defaults)
        let dashboard = DashboardController(
            barSettings: settings, menuBar: MenuBarSettings(defaults: defaults))
        let bar = FloatingBar(dashboard: dashboard)
        defer { settings.enabled = false }
        require(!settings.enabled && settings.autoHide && !bar.isVisible)
        settings.enabled = true
        require(bar.isVisible && !bar.canBecomeKey && !bar.isKeyWindow)
        // Dragging the panel across the real pointer can enqueue a late enter/exit
        // that cancels the timed hide. Drive this window's tracking owner directly below.
        let identity = bar.windowNumber
        let trackingMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseEntered, .mouseExited]) {
            event in event.windowNumber == identity ? nil : event
        }
        defer { if let trackingMonitor { NSEvent.removeMonitor(trackingMonitor) } }
        guard let overlay = bar.contentView as? OverlayHost else {
            require(false)
            return
        }
        let surface = overlay.scene
        surface.refresh()
        require(surface.scene.hits.contains { $0.action == "drag" })
        require(surface.scene.hits.contains { $0.action == "barMetric:gpuPercent" })
        checkBarEditor(dashboard, bar: bar, surface: surface, defaults: defaults)
        activatePanel("pin", in: surface)
        require(!settings.autoHide)
        activatePanel("pin", in: surface)
        require(settings.autoHide)
        require(!dashboard.demand.quickView && !dashboard.demand.processes && dashboard.statusQuick == nil)
        let area = bar.workArea
        let center = CGPoint(x: area.midX, y: area.midY)
        func move(to target: CGPoint) {
            // Keep the dragged frame below the menu bar, where AppKit constrains it.
            let cursor = CGPoint(x: target.x, y: min(target.y, area.maxY - bar.frame.height / 2 - 4))
            bar.handleDrag(.began(CGPoint(x: bar.frame.midX, y: bar.frame.midY)))
            bar.handleDrag(.moved(cursor))
            require(abs(bar.frame.midX - cursor.x) < 1 && abs(bar.frame.midY - cursor.y) < 1)
            bar.handleDrag(.ended(cursor))
        }
        move(to: center)
        require(settings.placement.side == nil && area.contains(bar.frame))
        bar.scheduleHide(after: .milliseconds(1))
        try await Task.sleep(for: .milliseconds(225))
        require(!bar.tucked)
        // scheduleHide also checks the live mouse location independently of tracking events.
        let pointer = NSEvent.mouseLocation
        let left = pointer.x > area.midX
        let side: EdgePlacement.Side = left ? .left : .right
        let edge = CGPoint(x: left ? area.minX + 12 : area.maxX - 12, y: area.midY)
        move(to: edge)
        require(settings.placement.side == side && area.contains(bar.frame))
        let full = bar.frame
        let host = bar.contentView
        require(!settings.placement.horizontal && full.height > full.width)
        bar.scheduleHide(after: .milliseconds(5))
        try await Task.sleep(for: .milliseconds(280))
        let handleFrame = settings.placement.frame(in: area, hidden: true)
        if !bar.tucked || bar.frame != handleFrame {
            print(
                "Unexpected edge handle: tucked", bar.tucked, "actual", bar.frame, "expected", handleFrame,
                "visible", bar.isVisible, "autoHide", settings.autoHide, "work area", bar.workArea,
                "pointer before", pointer, "after", NSEvent.mouseLocation)
        }
        require(bar.tucked && bar.frame == handleFrame)
        guard
            let tracking = bar.contentView?.trackingAreas.first(where: {
                $0.options.contains(.activeAlways) && $0.owner as? FloatingBar === bar
            }), let owner = tracking.owner as? NSResponder
        else {
            require(false)
            return
        }
        // Deliver only to this test panel, without moving the user's pointer.
        func event(_ type: NSEvent.EventType) -> NSEvent {
            NSEvent.enterExitEvent(
                with: type, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: bar.windowNumber, context: nil, eventNumber: 0, trackingNumber: 0, userData: nil
            )!
        }
        owner.mouseEntered(with: event(.mouseEntered))
        require(!bar.tucked && bar.frame == full)
        owner.mouseExited(with: event(.mouseExited))
        owner.mouseEntered(with: event(.mouseEntered))
        try await Task.sleep(for: .milliseconds(840))
        require(!bar.tucked && bar.frame == full)
        bar.scheduleHide(after: .milliseconds(10))
        bar.handleDrag(.began(center))
        try await Task.sleep(for: .milliseconds(250))
        require(!bar.tucked && bar.frame == full)
        bar.handleDrag(.ended(center))
        settings.autoHide = false
        bar.scheduleHide(after: .milliseconds(2))
        try await Task.sleep(for: .milliseconds(225))
        require(!bar.tucked && bar.frame == full)
        settings.readings = .resources
        surface.refresh()
        require(surface.scene.hits.contains { $0.action == "metric:network" })
        require(surface.scene.hits.contains { $0.action == "metric:memory" })
        let corner = EdgePlacement(side: .right, y: 1)
        settings.placement = corner
        let grip = CGPoint(x: bar.frame.midX, y: bar.frame.maxY - 16)
        bar.handleDrag(.began(grip))
        bar.handleDrag(.ended(grip))
        require(settings.placement == corner && bar.frame == corner.frame(in: area))
        move(to: CGPoint(x: area.minX + 12, y: area.midY))
        require(settings.placement.side == .left && bar.frame.height > bar.frame.width)
        move(to: CGPoint(x: area.maxX - 12, y: area.midY))
        require(settings.placement.side == .right && bar.frame.height > bar.frame.width)
        // A real drag starts at the grip, not the center of the readings.
        let handle = CGPoint(x: bar.frame.midX, y: bar.frame.maxY - 16)
        let topGrip = CGPoint(x: area.midX, y: area.maxY - 20)
        bar.handleDrag(.began(handle))
        bar.handleDrag(.moved(topGrip))
        require(abs(bar.frame.midX - topGrip.x) < 1 && abs(bar.frame.maxY - area.maxY + 4) < 1)
        bar.handleDrag(.ended(topGrip))
        require(settings.placement.side == .top && bar.frame.width > bar.frame.height)
        move(to: center)
        require(settings.placement.side == nil && settings.placement.horizontal)
        move(to: CGPoint(x: area.midX, y: area.minY + 8))
        require(settings.placement.side == .bottom && bar.frame.width > bar.frame.height)
        move(to: edge)
        require(settings.placement.side == side && bar.frame == full)
        require(bar.windowNumber == identity && bar.contentView === host)
        require(!settings.autoHide && settings.readings == .resources && !bar.tucked)
        require(!dashboard.demand.quickView && !dashboard.demand.processes)
        move(to: CGPoint(x: area.midX, y: area.maxY - 8))
        move(to: center)
        let restored = FloatingBarSettings(defaults: defaults)
        require(restored.placement.horizontal && restored.placement.side == nil)
        require(restored.enabled && !restored.autoHide && restored.placement == settings.placement)
        settings.placement = EdgePlacement(display: UInt32.max, side: .bottom)
        require(bar.frame.minY == bar.workArea.minY && bar.frame.width > bar.frame.height)
        settings.autoHide = true
        settings.readings = .custom
        settings.toggle(.diskUsed)
        settings.toggle(.recentIssues)
        require(dashboard.demand.diskCapacity && dashboard.demand.recentIssues)
        // Avoid the real pointer even on a screen with a bottom Dock.
        let top = NSEvent.mouseLocation.y < bar.workArea.midY
        settings.placement = EdgePlacement(side: top ? .top : .bottom)
        bar.scheduleHide(after: .milliseconds(5))
        try await Task.sleep(for: .milliseconds(300))
        require(bar.tucked && bar.frame.size == CGSize(width: 66, height: 9))
        require(!dashboard.demand.diskCapacity && !dashboard.demand.recentIssues)
        surface.refresh()
        require(surface.scene.hits.map(\.action) == ["reveal"])
        activatePanel("reveal", in: surface)
        require(dashboard.demand.diskCapacity && dashboard.demand.recentIssues)
        activatePanel("pin", in: surface)
        require(!settings.autoHide && !bar.tucked && bar.frame.height > 9)
        settings.autoHide = true
        bar.scheduleHide(after: .milliseconds(10))
        activatePanel("close", in: surface)
        require(!settings.enabled)
        try await Task.sleep(for: .milliseconds(225))
        require(!bar.isVisible && bar.contentView == nil && !bar.tucked)
        require(!dashboard.demand.diskCapacity && !dashboard.demand.recentIssues)
        require(!dashboard.demand.quickView && !dashboard.demand.processes)
        print(
            "Floating bar: migration, custom fields, ordering, rotation, four edges, drag, detach, auto-hide, demand, pin and display fallback passed"
        )
    }
}
