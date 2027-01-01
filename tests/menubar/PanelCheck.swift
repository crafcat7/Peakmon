import AppKit
import PeakmonBridge
import PeakmonMetrics
import PeakmonSensors

extension NSStatusBarButton {
    var statusSurface: NSImageView? {
        subviews.compactMap { $0 as? NSImageView }.first { $0.layer?.mask != nil }
    }

    var statusTemplate: NSImage? { statusSurface?.image ?? image }

    var statusPixels: Data? {
        guard let surface = statusSurface else { return image?.tiffRepresentation }
        guard let contents = surface.layer?.mask?.contents else { return nil }
        return (contents as! CGImage).dataProvider?.data as Data?
    }
}

@MainActor
extension PopCoverCheck {
    /// Route through the exact rectangles declared by Rust. No synthetic
    /// mouse/keyboard events are sent outside this test process.
    static func activatePanel(_ action: String, in view: MiruiView, line: UInt = #line) {
        view.layoutSubtreeIfNeeded()
        view.refresh()
        guard let hit = view.scene.hits.first(where: { $0.action == action }) else {
            print("Missing panel action", action, view.scene.hits.map(\.action))
            require(false, line: line)
            return
        }
        require(!hit.label.isEmpty && view.bounds.contains(hit.rect), line: line)
        view.handle("click", x: Int(hit.rect.midX), y: Int(hit.rect.midY))
    }

    private static func checkStatusUpdates(_ status: CPUStatusItem, item: NSStatusItem) {
        let stream = CPUStream(maxAgeMs: 1500)
        let button = item.button!
        let width = item.length
        func show(_ user: UInt64, _ total: UInt64) {
            let frame = stream.push(
                CPUTicks(user: user, system: 0, idle: total - user, nice: 0), atMs: total)
            status.display(frame, timestamp: Date())
            require(button.image?.isTemplate == true && item.length == width)
            require(button.toolTip == "Peakmon\nCPU \(frame.popCover)")
            require(button.accessibilityLabel() == "Peakmon")
            require(button.accessibilityValue() as? String == "CPU \(frame.popCover)")
        }
        _ = stream.push(CPUTicks(user: 0, system: 0, idle: 0, nice: 0), atMs: 0)
        show(110, 1000)  // 11.0%
        let first = button.image
        let pixels = first?.tiffRepresentation
        show(222, 2000)  // 11.2% changes only the detailed reading.
        require(first === button.image && button.toolTip?.contains("11.2%") == true)
        show(1102, 3000)  // 88.0% changes pixels without changing width.
        let high = button.image?.tiffRepresentation
        require(pixels != nil && pixels != button.image?.tiffRepresentation)
        require(first?.tiffRepresentation == pixels)
        show(1212, 4000)
        require(button.image?.tiffRepresentation == pixels)
        let beforeSleep = button.image
        status.screensAsleep = true
        show(1402, 5000)
        show(2282, 6000)
        require(button.image === beforeSleep)
        status.screensAsleep = false
        require(button.image?.tiffRepresentation == high)
        status.screensAsleep = true
        status.display(nil, timestamp: Date())
        status.screensAsleep = false
        require(button.image?.tiffRepresentation != high)
    }

    private static func checkStatusMask(_ status: CPUStatusItem, item: NSStatusItem) {
        let button = item.button!
        let width = item.length
        let stream = CPUStream(maxAgeMs: 1500)
        func show(_ user: UInt64, _ total: UInt64) {
            let frame = stream.push(
                CPUTicks(user: user, system: 0, idle: total - user, nice: 0), atMs: total)
            status.display(frame, timestamp: Date())
            require(item.length == width && button.statusTemplate?.isTemplate == true)
            require(button.accessibilityValue() as? String == "CPU \(frame.popCover)")
        }
        status.displaysChanged(count: 1)
        _ = stream.push(CPUTicks(user: 0, system: 0, idle: 0, nice: 0), atMs: 0)
        show(110, 1000)
        guard let surface = button.statusSurface, let mask = surface.layer?.mask,
            let initial = mask.contents, let pixels = button.statusPixels
        else { return require(false) }
        let spacer = button.image
        require(spacer?.size == surface.frame.size && !surface.isAccessibilityElement())
        require(surface.hitTest(NSPoint(x: surface.frame.midX, y: surface.frame.midY)) == nil)
        require(mask.frame == surface.bounds && mask.contentsScale == button.window?.backingScaleFactor)
        show(222, 2000)
        require(mask.contents as AnyObject? === initial as AnyObject)
        require(button.toolTip?.contains("11.2%") == true)
        show(1102, 3000)
        let high = button.statusPixels
        require(high != nil && high != pixels && button.statusSurface === surface && button.image === spacer)
        require((initial as! CGImage).dataProvider?.data as Data? == pixels)
        status.screensAsleep = true
        show(1212, 4000)
        require(button.statusPixels == high)
        status.screensAsleep = false
        require(button.statusPixels == pixels)
        status.displaysChanged(count: 2)
        require(button.image?.isTemplate == true && button.statusSurface == nil && surface.superview == nil)
        status.displaysChanged(count: 1)
        require(button.statusSurface != nil && button.statusPixels == pixels)
        button.statusSurface?.layer?.mask = nil
        show(1322, 5000)  // Even an unchanged reading must recover a lost layer.
        require(button.statusSurface == nil && button.image?.isTemplate == true)
        status.display(nil, timestamp: Date())
        status.displaysChanged(count: NSScreen.screens.count)
    }

    private static func checkRememberedSection(
        _ panel: PopCoverPanel, view: MiruiView, button: NSStatusBarButton, desktop: CPUDesktop,
        domain: String
    ) {
        let defaults = UserDefaults(suiteName: domain)!
        let dashboard = desktop.dashboard
        let top = panel.frame.maxY
        let key = "popCoverSection"
        func check(_ shown: PopCoverPanel, _ layout: PopCoverLayout, line: UInt = #line) {
            let host = shown.contentView as? OverlayHost
            host?.layoutSubtreeIfNeeded()
            require(shown.isVisible && dashboard.statusQuick == layout, line: line)
            require(shown.frame.maxY == top && shown.frame.size == layout.size, line: line)
            require(host?.scene.bounds.size == layout.size, line: line)
            if #available(macOS 26, *), let glass = host?.subviews.first as? NSGlassEffectView {
                require(glass.layer?.masksToBounds == true && glass.layer?.cornerRadius == 24, line: line)
                require(glass.cornerRadius == 24 && shown.hasShadow, line: line)
            }
            let demand = dashboard.demand
            require(demand.quickView && demand.processes == (layout == .processes), line: line)
            require(demand.diskCapacity == (layout == .resources || layout == .metrics), line: line)
        }
        check(panel, .standard)
        require(defaults.object(forKey: key) == nil)
        activatePanel("quick:resources", in: view)
        activatePanel("close", in: view)
        require(!panel.isVisible && !dashboard.demand.quickView && !dashboard.demand.diskCapacity)
        require(defaults.string(forKey: key) == "resources")
        button.performClick(nil)
        check(panel, .resources)
        activatePanel("quick:menu", in: view)
        activatePanel("quick:metrics", in: view)
        check(panel, .metrics)
        activatePanel("quick:menu", in: view)
        activatePanel("quick:standard", in: view)  // Return from the menu.
        check(panel, .resources)
        activatePanel("quick:standard", in: view)  // Collapse the resource section.
        require(defaults.string(forKey: key) == "standard")
        activatePanel("quick:processes", in: view)
        desktop.status.showPopCover(layout: .menu)
        check(panel, .menu)
        panel.cancelOperation(nil)
        check(panel, .processes)
        button.performClick(nil)
        require(!panel.isVisible && !dashboard.demand.processes)

        // A right-click opening a hidden panel owns its own navigation stack.
        desktop.status.showPopCover(layout: .menu)
        activatePanel("quick:metrics", in: view)
        panel.cancelOperation(nil)
        check(panel, .menu)
        panel.cancelOperation(nil)
        require(!panel.isVisible && !dashboard.demand.quickView && !dashboard.demand.processes)
        require(defaults.string(forKey: key) == "processes")

        // Use a fresh panel and a second handle on the isolated preferences.
        var handedOff = false
        let rebuilt = PopCoverPanel(dashboard: dashboard, defaults: defaults) { _, _ in handedOff = true }
        defer { rebuilt.dismiss() }
        func reopen() {
            rebuilt.present(from: button, frame: panel.latest, timestamp: panel.timestamp)
        }
        reopen()
        check(rebuilt, .processes)
        guard let rebuiltView = (rebuilt.contentView as? OverlayHost)?.scene else { return require(false) }
        activatePanel("page:overview", in: rebuiltView)
        require(handedOff && !rebuilt.isVisible && !dashboard.demand.processes)
        reopen()
        check(rebuilt, .processes)
        rebuilt.cancelOperation(nil)
        check(rebuilt, .standard)
        require(defaults.string(forKey: key) == "standard")
        rebuilt.dismiss()
        for invalid in ["metrics", "menu", "unknown"] {
            defaults.set(invalid, forKey: key)
            reopen()
            check(rebuilt, .standard)
            rebuilt.dismiss()
            require(defaults.string(forKey: key) == invalid)
        }
        defaults.removeObject(forKey: key)
        button.performClick(nil)
        check(panel, .standard)
    }

    private static func checkDockIcon() {
        // A missing application icon also returns a valid image (the generic grid).
        guard let data = NSApp.applicationIconImage?.tiffRepresentation,
            let bitmap = NSBitmapImageRep(data: data)
        else {
            require(false)
            return
        }
        // Sample inside the green p and blue m at either backing scale.
        func color(_ x: Int, _ y: Int) -> NSColor {
            bitmap.colorAt(x: x * bitmap.pixelsWide / 256, y: y * bitmap.pixelsHigh / 256)?
                .usingColorSpace(.sRGB) ?? .clear
        }
        let green = color(70, 120)
        let blue = color(160, 120)
        require(green.greenComponent > green.redComponent + 0.1 && green.greenComponent > green.blueComponent)
        require(blue.blueComponent > blue.redComponent + 0.15 && blue.blueComponent > blue.greenComponent)
    }

    private static func checkDockRestore(_ dashboard: DashboardController, window: NSWindow) async throws {
        func waitForWindow(_ condition: () -> Bool, line: UInt = #line) async throws {
            let deadline = ContinuousClock.now + .seconds(3)
            while !condition() && ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(25))
            }
            require(condition(), line: line)
        }
        dashboard.tab = .history
        try await waitForWindow { NSApp.activationPolicy() == .regular && dashboard.demand.history != nil }
        checkDockIcon()
        window.performMiniaturize(nil)
        try await waitForWindow { window.isMiniaturized }
        require(NSApp.activationPolicy() == .regular && dashboard.demand.history == nil)
        checkDockIcon()
        require(dashboard.bringToFront())
        try await waitForWindow { !window.isMiniaturized && window.isVisible }
        require(NSApp.activationPolicy() == .regular && dashboard.window === window)
        require(dashboard.tab == .history && dashboard.demand.history != nil)
        dashboard.tab = .overview
    }

    static func checkPanels() async throws {
        let domain = "org.peakmon.check." + UUID().uuidString
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        defaults.set(true, forKey: "floatingBar")
        defaults.set(true, forKey: "edgeBarEnabled")
        defaults.set(false, forKey: "edgeBarAutoHide")
        let settings = FloatingBarSettings(defaults: defaults)
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let desktop = CPUDesktop(item: item, barSettings: settings, defaults: defaults)
        let dashboard = desktop.dashboard
        defer {
            settings.enabled = false
            dashboard.window?.close()
            desktop.status.remove()
        }
        desktop.status.displaysChanged(count: 2)
        checkStatusUpdates(desktop.status, item: item)
        checkStatusMask(desktop.status, item: item)
        let sampler = DesktopFeed(database: nil)
        var panelDemand = DesktopDemand()
        panelDemand.quickView = true
        let button = item.button!
        let initial = try await sampler.next(panelDemand).cpu
        desktop.display(initial)
        let initialWidth = item.length
        let blank = button.statusPixels
        require(button.title.isEmpty && initial.trend.isEmpty && blank != nil)
        require(dashboard.menuBarWidth == initialWidth)
        let first = try await sampler.next(panelDemand).cpu
        desktop.display(first)
        require(first.state == .ready && initialWidth == item.length)
        require(button.statusTemplate?.isTemplate == true)
        require(button.statusPixels != blank && button.title.isEmpty)
        require(button.toolTip?.contains("CPU \(first.popCover)") == true)
        // A healthy CPU frame may not fill a missing system power slot.
        desktop.status.selectMetric(.powerSystem)
        let unavailable = button.statusPixels
        require(button.toolTip?.contains("—") == true)
        desktop.status.selectMetric(.powerPackage)
        desktop.display(first)
        require(button.statusPixels == unavailable)
        require(defaults.string(forKey: "menuBarMetric") == "power.system")
        let feed = DesktopFeed(database: nil)
        var demand = DesktopDemand()
        demand.quickView = true
        _ = try await feed.next(demand)  // Baseline for Mach and network counter deltas.
        let reading = try await feed.next(demand)
        require(reading.cpu.state == .ready)
        checkActivityFrames(reading)
        desktop.publish(reading)
        let watts = MetricKind.powerSystem.displayValue(reading.values[.powerSystem])
        require(button.statusTemplate?.isTemplate == true && button.toolTip?.contains(watts) == true)
        dashboard.menuBar.set([.cpuPercent, .download, .upload])
        require(!dashboard.demand.quickView && !dashboard.demand.detailed && !dashboard.demand.processes)
        require(!dashboard.demand.diskCapacity)
        let combinedWidth = item.length
        let combo = button.statusTemplate
        require(combo?.isTemplate == true && button.imagePosition == .imageOnly && button.title.isEmpty)
        require(combinedWidth > initialWidth && combinedWidth == dashboard.menuBarWidth)
        require(
            button.toolTip?.contains(MetricKind.netOutRate.displayValue(reading.values[.netOutRate])) == true)
        require(
            button.toolTip?.contains(MetricKind.netInRate.displayValue(reading.values[.netInRate])) == true)
        require(
            button.accessibilityValue() as? String
                == MenuBarReadout(
                    dashboard.menuBar.segments, frame: reading.cpu, sample: reading
                ).details.joined(separator: "\n"))
        desktop.publish(reading)
        require(button.statusTemplate === combo)
        dashboard.menuBar.toggle(.upload)
        require(button.statusTemplate?.isTemplate == true && dashboard.menuBarWidth == item.length)
        let down = MetricKind.netInRate.displayValue(reading.values[.netInRate])
        require(button.toolTip?.contains(down) == true)
        require(button.toolTip?.split(separator: "\n").count == 3)
        dashboard.menuBar.toggle(.upload)
        require(button.statusTemplate?.isTemplate == true && item.length == combinedWidth)
        dashboard.menuBar.set([.cpuPercent, .download, .upload, .diskRead, .diskWrite, .leftFan, .rightFan])
        require(!dashboard.demand.diskCapacity)
        dashboard.menuBar.toggle(.diskUsed)
        require(dashboard.demand.diskCapacity)
        dashboard.menuBar.toggle(.diskUsed)
        require(!dashboard.demand.diskCapacity)
        let wide = item.length
        require(dashboard.menuBarWidth == wide && wide > combinedWidth)
        desktop.display(nil)
        require(item.length == wide && dashboard.menuBarWidth == wide)
        dashboard.menuBar.set([.cpuPercent, .download, .upload])
        require(dashboard.menuBarWidth == combinedWidth && button.statusTemplate?.size == combo?.size)
        require(button.toolTip?.contains(MetricKind.netInRate.displayValue(nil)) == true)
        require(ceil(button.intrinsicContentSize.width) == combinedWidth)
        desktop.status.selectMetric(.powerSystem)
        require(button.statusPixels == unavailable)
        desktop.status.selectMetric(.cpuTotal)
        desktop.display(first)
        require(button.statusTemplate?.isTemplate == true && initialWidth == item.length)
        let next = try await sampler.next(panelDemand).cpu
        dashboard.menuBar.set([.cpuPercent, .download, .upload])
        // Let the remote status item settle during the next real poll. Stage the frame
        // so dismiss, hidden publication and reopen run in one turn of the main actor.
        let hidden = try await sampler.next(panelDemand).cpu
        button.performClick(nil)
        guard let panel = NSApp.windows.compactMap({ $0 as? PopCoverPanel }).first(where: \.isVisible),
            let host = panel.contentView as? OverlayHost,
            let window = button.window, let screen = window.screen
        else {
            require(false)
            return
        }
        let view = host.scene
        let anchor = window.convertToScreen(button.convert(button.bounds, to: nil))
        require(panel.isVisible && screen.visibleFrame.contains(panel.frame))
        require(
            panel.frame.maxY <= anchor.minY && panel.frame.minX <= anchor.midX
                && panel.frame.maxX >= anchor.midX)
        require(panel.latest?.revision == first.revision && panel.latest?.trend.count == 1)
        panel.resignKey()
        require(panel.isVisible && dashboard.demand.quickView)
        panel.makeKey()
        desktop.display(next)
        view.refresh()
        require(panel.latest?.revision == next.revision && panel.latest?.trend.last?.percent == next.percent)
        require(view.scene.hits.contains { $0.action == "metric:cpu" && $0.label.contains(next.popCover) })
        let top = panel.frame.maxY
        let bars = NSApp.windows.compactMap { $0 as? FloatingBar }.filter(\.isVisible)
        require(bars.count == 1 && bars.first === desktop.floatingBar)
        require(NSApp.activationPolicy() == .accessory && !dashboard.bringToFront())
        let independentFrame = desktop.floatingBar.frame
        // With no new sample or pointer action, all three visible surfaces must update.
        let originalLanguage = dashboard.language
        dashboard.dispatch("language:en")
        let floating = (desktop.floatingBar.contentView as? OverlayHost)?.scene
        for (code, resources, title, move, down, up) in [
            ("ja", "リソース", "Peakmon フローティングバー", "移動", "受信", "送信"),
            ("ko", "리소스", "Peakmon 플로팅 바", "이동", "다운로드", "업로드"),
        ] {
            dashboard.dispatch("language:" + code)
            require(view.scene.hits.contains { $0.action == "quick:resources" && $0.label == resources })
            require(desktop.floatingBar.title == title)
            require(floating?.scene.hits.contains { $0.action == "drag" && $0.label.contains(move) } == true)
            require(button.toolTip?.contains(down) == true && button.toolTip?.contains(up) == true)
            require(desktop.floatingBar.frame == independentFrame && panel.latest?.revision == next.revision)
        }
        dashboard.language = originalLanguage
        checkRememberedSection(panel, view: view, button: button, desktop: desktop, domain: domain)
        for layout in [PopCoverLayout.resources, .processes, .standard, .menu, .standard] {
            activatePanel("quick:" + layout.rawValue, in: view)
            view.layoutSubtreeIfNeeded()
            require(panel.isVisible && panel.frame.size == layout.size && panel.frame.maxY == top)
            require(dashboard.statusQuick == layout && view.bounds.size == layout.size)
            require(desktop.floatingBar.isVisible && desktop.floatingBar.frame == independentFrame)
            require(dashboard.demand.quickView && dashboard.demand.processes == (layout == .processes))
            require(dashboard.demand.diskCapacity == (layout == .resources))
            require(panel.latest?.revision == next.revision)
        }
        require(button.statusTemplate?.isTemplate == true)
        require(button.toolTip?.contains("CPU \(next.popCover)") == true)
        desktop.status.showPopCover(layout: .menu)
        activatePanel("quick:metrics", in: view)
        require(panel.frame.size == PopCoverLayout.metrics.size)
        require(dashboard.demand.diskCapacity && dashboard.demand.recentIssues)
        activatePanel("toggle:gpuPercent", in: view)
        require(dashboard.menuBar.segments == [.cpuPercent, .download, .upload, .gpuPercent])
        activatePanel("menuReset", in: view)
        require(dashboard.menuBar.segments == [.cpuPercent])
        view.refresh()
        require(!view.scene.hits.contains { $0.action == "toggle:cpuPercent" })
        activatePanel("quick:menu", in: view)
        require(!dashboard.demand.diskCapacity && !dashboard.demand.recentIssues)
        activatePanel("quick:standard", in: view)
        require(panel.isVisible && panel.latest?.revision == next.revision)
        button.performClick(nil)
        require(!panel.isVisible && !dashboard.demand.quickView && !dashboard.demand.processes)
        require(desktop.floatingBar.isVisible)
        settings.enabled = false
        desktop.display(hidden)
        if panel.isVisible || panel.latest?.revision != next.revision {
            print(
                "Unexpected PopCover update while hidden: published", hidden.revision,
                "expected", next.revision, "actual", panel.latest?.revision as Any,
                "visible", panel.isVisible, "layout", dashboard.statusQuick as Any)
        }
        require(!panel.isVisible && panel.latest?.revision == next.revision)
        button.performClick(nil)
        require(panel.isVisible && panel.latest?.revision == hidden.revision)
        require(panel.latest?.trend.count == 3)
        panel.cancelOperation(nil)
        require(!panel.isVisible)
        button.performClick(nil)
        let clicked = panel.timestamp
        activatePanel("metric:cpu", in: view)
        guard let main = dashboard.window else {
            require(false)
            return
        }
        require(!panel.isVisible && main.isVisible && main.styleMask.contains(.fullSizeContentView))
        require(dashboard.frame?.revision == hidden.revision && dashboard.timestamp == clicked)
        require(dashboard.frame?.trend == hidden.trend && dashboard.frame?.dashboard == hidden.popCover)
        try await checkDockRestore(dashboard, window: main)
        // Both windows receive the same poll, even after a tab switch.
        let shared = try await sampler.next(panelDemand).cpu
        button.performClick(nil)
        require(panel.isVisible && main.isVisible)
        desktop.display(shared)
        require(panel.latest?.revision == shared.revision && dashboard.frame?.revision == shared.revision)
        require(panel.timestamp == dashboard.timestamp && dashboard.frame?.trend == panel.latest?.trend)
        require(dashboard.frame?.dashboard == panel.latest?.popCover)
        dashboard.tab = .history
        dashboard.historyRange = .sixHours
        dashboard.selectHistory(.metric(.gpuUtilization), eventID: UUID())
        require(dashboard.demand.metric == .gpuUtilization && dashboard.demand.history == .sixHours)
        dashboard.selectHistory(.frameRate)
        require(dashboard.demand.history == nil && dashboard.demand.fpsSession == nil)
        require(dashboard.selectedEvent == nil)
        let observation = UUID()
        dashboard.fpsSession = observation
        require(dashboard.demand.fpsSession == observation && dashboard.demand.history == nil)
        dashboard.selectHistory(.metric(.powerSystem))
        require(dashboard.demand.fpsSession == observation && dashboard.demand.history == .sixHours)
        require(dashboard.demand.metric == .powerSystem)
        dashboard.selectHistory(.frameRate)
        dashboard.fpsSession = nil
        require(dashboard.demand.history == nil && dashboard.demand.fpsSession == nil)
        activatePanel("page:overview", in: view)
        require(!panel.isVisible && dashboard.window === main && dashboard.tab == .overview)
        main.close()
        require(!main.isVisible && dashboard.window == nil)
        require(NSApp.activationPolicy() == .accessory && !dashboard.bringToFront())
        let later = try await sampler.next(panelDemand).cpu
        desktop.display(later)
        require(button.toolTip?.contains("CPU \(later.popCover)") == true && dashboard.frame == nil)
        button.performClick(nil)
        activatePanel("metric:gpu", in: view)
        require(dashboard.window?.isVisible == true && dashboard.frame?.trend == later.trend)
        require(NSApp.activationPolicy() == .regular)
        checkDockIcon()
        print("Dock: panels only, pm icon, open, minimize, restore history, close and reopen passed")
        desktop.display(nil)
        require(dashboard.frame == nil && !panel.isVisible && button.statusPixels == blank)
        print("PopCover and Dashboard toggle, anchor, mirui actions, handoff, close, reopen and reset passed")
    }
}
