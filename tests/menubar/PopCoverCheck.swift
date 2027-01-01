import AppKit
import CPeakmon
import PeakmonBridge
import PeakmonMetrics
import PeakmonSensors

/// Exercise the real button target and panel in a separate test process.
/// The test does not post mouse or keyboard events to the user's desktop.
@main
@MainActor
struct PopCoverCheck {
    static func require(_ condition: Bool, line: UInt = #line) {
        guard condition else {
            FileHandle.standardError.write(Data("PopCover check failed at line \(line).\n".utf8))
            exit(1)
        }
    }

    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        Task {
            do {
                try await run()
                app.terminate(nil)
            } catch {
                print(error)
                exit(1)
            }
        }
        app.run()
    }

    static func checkForeground() {
        let stream = CPUStream(maxAgeMs: 1000)
        let base = CPUTicks(user: 0, system: 0, idle: 0, nice: 0)
        let warm = stream.push(base, atMs: 0)
        let idle = stream.push(CPUTicks(user: 0, system: 0, idle: 10, nice: 0), atMs: 500)
        let busy = CPUTicks(user: 647, system: 0, idle: 363, nice: 0)
        let live = stream.push(busy, atMs: 1000)
        let stale = stream.push(busy, atMs: 2001)
        let missing = stream.push(nil, atMs: 2100)
        require(idle.popCover == "0.0%" && live.popCover == "64.7%")
        for scale in [1, 2] {
            for dark in [false, true] {
                let scene = MiruiScene()
                func draw(_ frame: CPUFrame) -> SceneCheckFrame {
                    let lines = frame.trend.map {
                        [Double($0.ageMs) / 1000, $0.percent, $0.startsSegment] as [Any]
                    }
                    var data: [String: Any] = [
                        "page": "quick", "native": true, "dark": dark, "lines": ["cpu": lines],
                    ]
                    data["cpu"] = frame.percent
                    return SceneCheckFrame(scene, data, size: PopCoverLayout.standard.size, scale: scale)
                }
                let ready = draw(live)
                let row = ready.hit("metric:cpu")
                let snapshot = ready.region(row)
                for frame in [warm, stale, missing, idle] { require(snapshot != draw(frame).region(row)) }
                require(draw(live).region(row) == snapshot)
                require(ready.region(row) == snapshot)
            }
        }
        checkTrend()
    }

    static func checkTrend() {
        let stream = CPUStream(maxAgeMs: 1000)
        func ticks(_ second: UInt64) -> CPUTicks {
            CPUTicks(user: second, system: 0, idle: second * 9, nice: 0)
        }
        for second: UInt64 in 0...60 {
            _ = stream.push(second == 26 ? nil : ticks(second), atMs: second * 1000)
        }
        let frame = stream.push(ticks(61), atMs: 61_000)
        let cached = stream.push(ticks(61), atMs: 61_500)
        require(frame.percent == 10 && cached.percent == frame.percent)
        require(frame.trend.first?.ageMs == 60_000 && cached.trend.last?.ageMs == 500)
        checkTrendBuffers(frame, cached)
        for scale in [1, 2] {
            for dark in [false, true] {
                func draw(_ sample: CPUFrame, maximum: Int = 25) -> Data? {
                    var plot = TrendBuffer()
                    return plot.draw(sample, scale: scale, dark: dark, maximum: maximum)
                }
                guard let data = draw(frame) else {
                    require(false)
                    return
                }
                require(data.count == 258 * 86 * scale * scale * 4)
                require(draw(frame) == data)
                func pixel(_ x: Int, _ y: Int) -> Int { (y * scale * 258 * scale + x * scale) * 4 }
                // 10% at a 25% ceiling lies at y=50.8. Missing seconds 26–27
                // leave the line and gradient transparent around x=108.
                require(data[pixel(30, 50) + 3] > 140 && data[pixel(30, 62) + 3] > 0)
                require(data[pixel(108, 50) + 3] == 0 && data[pixel(108, 62) + 3] == 0)
                require(data[pixel(254, 51) + 1] == (dark ? 219 : 105))
                guard let moved = draw(cached), let rescaled = draw(cached, maximum: 50) else {
                    require(false)
                    return
                }
                require(moved != data && rescaled != moved)
                require(rescaled[pixel(252, 66) + 3] == 255)
            }
        }
    }

    static func checkTrendBuffers(_ first: CPUFrame, _ next: CPUFrame) {
        var buffers = TrendBuffer()
        func address(_ frame: CPUFrame) -> Int {
            guard let pixels = buffers.draw(frame, scale: 2, dark: false, maximum: 100) else {
                require(false)
                return 0
            }
            return pixels.withUnsafeBytes { Int(bitPattern: $0.baseAddress) }
        }
        // With no images retained, a third draw should reuse the first buffer.
        let a = address(first)
        let b = address(next)
        require(a != b && address(next) == a && address(first) == b)

    }

    static func checkCompanion(_ folder: URL) throws {
        guard let root = ProcessInfo.processInfo.environment["PEAKMON_THEMES"] else { return }
        let source = URL(fileURLWithPath: root, isDirectory: true)
        let registry = ThemeRegistry(directory: folder.appending(path: "themes"))
        let domain = "org.peakmon.theme-check." + UUID().uuidString
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let dashboard = DashboardController(themes: registry, defaults: defaults)
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let status = CPUStatusItem(item: item, dashboard: dashboard) { _, _ in }
        defer { status.remove() }
        let scene = MiruiScene()
        var frames = 0
        for name in ["metro", "minecraft", "terraria", "isaac"] {
            registry.load(source.appending(path: "palettes/\(name).peaktheme.json"))
            guard let plain = registry.preview else {
                require(false)
                return
            }
            registry.apply(plain)
            registry.load(source.appending(path: "themes/\(name)/\(name).peaktheme.json"))
            guard let pack = registry.preview, let decor = pack.decoration else {
                require(false)
                return
            }
            require(pack.id == "themes.\(name)" && plain.id == pack.id && registry.active == plain)
            registry.apply(pack)
            require(registry.active == pack && registry.packs.count == 1 && decor.mark.count == 16)
            status.display(nil, timestamp: Date())
            require(item.button?.statusTemplate?.isTemplate == true && item.button?.title.isEmpty == true)
            for dark in [false, true] {
                for language in AppLanguage.allCases {
                    dashboard.language = language
                    for page in ["quick", "overview", "history", "settings"] {
                        let sizes =
                            page == "quick"
                            ? [PopCoverLayout.standard.size]
                            : [CGSize(width: 790, height: 558), CGSize(width: 1050, height: 740)]
                        for size in sizes {
                            var data = dashboard.sceneInput(page)
                            data["dark"] = dark
                            let palette = dark ? pack.dark : pack.light
                            data["palette"] = try JSONSerialization.jsonObject(
                                with: JSONEncoder().encode(palette))
                            _ = SceneCheckFrame(scene, data, size: size, scale: 2)
                            require(!scene.hits.isEmpty)
                            frames += 1
                        }
                    }
                }
            }
            registry.remove(pack.id)
            require(registry.active == nil && registry.packs.isEmpty)
        }
        print(
            "Companion: 4 text-only status items, \(frames) offscreen layouts, replacement and restore passed"
        )
    }

    static func checkThemes() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let registry = ThemeRegistry(directory: folder)
        require(registry.selectedID == "peakmon.default" && registry.selectedName == "Default")
        let url = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appending(
            path: "tests/contract/paper.peaktheme.json")
        registry.load(url)
        let pack = try ThemePack.read(Data(contentsOf: url))
        require(registry.active == nil && registry.preview == pack)
        registry.preview = nil
        require(registry.packs.isEmpty)
        registry.apply(pack)
        require(registry.active == pack && registry.packs.count == 1)
        require(registry.selectedName == pack.name)
        try await Task.sleep(for: .milliseconds(1200))
        require(ThemeRegistry(directory: folder).active == pack)
        registry.apply(pack)
        require(registry.packs.count == 1)
        registry.remove(pack.id)
        require(registry.selectedID == "peakmon.default" && registry.packs.isEmpty)
        // Unconfirmed writes are reversed on restart.
        let restored = ThemeRegistry(directory: folder)
        require(restored.active == pack)
        let invalid = folder.appending(path: "bad.peaktheme.json")
        try Data(repeating: 0, count: 16385).write(to: invalid)
        restored.load(invalid)
        require(restored.preview == nil && restored.error != nil && restored.active == pack)
        restored.apply(nil)
        require(restored.active == nil && restored.packs == [pack])
        require(restored.selectedName == "Default" && restored.selectedID == "peakmon.default")
        try checkCompanion(folder)
        print("Themes: preview, cancel, apply, recovery, size limit, restore and removal passed")
    }

    static func run() async throws {
        checkForeground()
        checkMetricRows()
        checkProcessRendering()
        CapacityCheck.run()
        checkTimelineRendering()
        checkShellLayout()
        checkControlRendering()
        checkPresentation()
        checkFloatingRendering()
        checkMenuBar()
        require(ThemeSchema.contrast(0xFFFFFF, 0) == 21)
        require(ThemeSchema.contrast(0x2c695f, 0x2c695f) == 1)
        require(MetricKind.memorySwapUsed.formatted(1_162_084_352).hasSuffix("GB"))
        require(MetricKind.memoryPressureLevel.formatted(1) == String(localized: "Normal"))
        require(MetricKind.memoryPressureLevel.formatted(2) == String(localized: "Warning"))
        require(MetricKind.memoryPressureLevel.formatted(4) == String(localized: "Critical"))
        require(MetricKind.memoryPressureLevel.formatted(8) == "—")
        require(MetricKind.powerSystem.displayValue(nil) == "—")
        require(MetricKind.powerSystem.displayValue(0) == "0.0 W")
        require(MetricKind.thermalGPU.formatted(65).hasSuffix("°C"))
        require(MetricKind.netInRate.formatted(2_000_000).hasSuffix("MB/s"))
        try await checkMenuBarSchedule()
        try await checkPanels()
        try await checkSceneWindow()
        try await checkFloatingBar()
        // Offscreen theme snapshots enqueue a large batch of AppKit layout work.
        // Keep it out of the timed window-transition checks.
        try await checkThemes()
    }

    // Dispatch directly to the test window. A search should not steal focus on open.
    static func checkProcessSearch(_ dashboard: DashboardController, window: NSWindow) async throws {
        func key(_ characters: String, _ code: UInt16, _ modifiers: NSEvent.ModifierFlags = []) -> NSEvent {
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: modifiers,
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, characters: characters, charactersIgnoringModifiers: characters,
                isARepeat: false, keyCode: code)!
        }
        window.contentView?.layoutSubtreeIfNeeded()
        require(!(window.firstResponder is NSTextView))
        require(window.performKeyEquivalent(with: key("f", 3, .command)))
        guard let editor = window.firstResponder as? MiruiView else {
            require(false)
            return
        }
        require(editor.scene.searching)
        editor.insertText("Peakmon", replacementRange: editor.selectedRange())
        require(dashboard.processFilter == "Peakmon")
        window.sendEvent(key("\u{1b}", 53))
        require(dashboard.processFilter.isEmpty && editor.scene.searching)
        window.sendEvent(key("\u{1b}", 53))
        require(!editor.scene.searching)
        print("Process search: initial focus, Command-F, query and dismiss passed")
    }

    static func checkSceneWindow() async throws {
        let domain = "org.peakmon.language-check." + UUID().uuidString
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let dash = DashboardController(defaults: defaults)
        let feed = DesktopFeed(database: nil)
        await feed.reset()
        dash.openCPU(nil, timestamp: Date())
        defer { dash.window?.close() }
        guard let win = dash.window, let host = dash.host else {
            require(false)
            return
        }
        func sample() async throws {
            let tick = try await feed.next(dash.demand)
            dash.sample = tick
            dash.update(tick.cpu, timestamp: tick.timestamp)
        }
        func click(_ name: String, line: UInt = #line) {
            guard let hit = host.scene.hits.first(where: { $0.action == name }) else {
                require(false, line: line)
                return
            }
            // Include the real AppKit title bar in event dispatch. Calling
            // MiruiView.handle directly would miss toolbar interception.
            let pt = host.convert(NSPoint(x: hit.rect.midX, y: hit.rect.midY), to: nil)
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = NSEvent.mouseEvent(
                    with: type, location: pt, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: win.windowNumber,
                    context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
                win.sendEvent(event)
            }
        }
        try await sample()
        try await sample()
        let elements = host.accessibilityChildren() as? [NSAccessibilityElement] ?? []
        require(
            elements.contains {
                $0.accessibilityRole() == .staticText && $0.accessibilityValue() as? String == "Peakmon"
            })
        require(elements.contains { $0.accessibilityRole() == .textField })
        try await checkProcessSearch(dash, window: win)
        require(!host.scene.hits.contains { $0.action.hasPrefix("minutes:") })
        dash.openCPU(dash.frame, timestamp: Date())
        require(!host.scene.hits.contains { $0.action.hasPrefix("minutes:") })
        click("table:disk")
        require(dash.demand.processDisk)
        try await sample()
        click("sort:read")
        click("table:overview")
        click("page:history")
        click("metric:1")
        click("hours:6")
        require(dash.demand.metric == .gpuUtilization && dash.demand.history == .sixHours)
        try await sample()
        click("page:fps")
        require(dash.historySelection == .frameRate && dash.demand.history == nil)
        click("page:settings")
        require(host.scene.hits.contains { $0.action == "update:check" })
        let releases = Data(
            #"[{"tag_name":"v2.0.0-beta","draft":false,"prerelease":true}]"#.utf8)
        let next = try AppRelease.newerRelease(in: releases, current: "2.0.0-alpha")
        require(next?.absoluteString == "https://github.com/crafcat7/Peakmon/releases/tag/v2.0.0-beta")
        let stable = try AppRelease.newerRelease(in: releases, current: "2.0.0")
        require(stable == nil)
        for (code, settings, memory) in [
            ("ja", "設定", "メモリ"), ("ko", "설정", "메모리"),
            ("en", "Settings", "Memory"), ("zh", "设置", "内存"),
        ] {
            click("language:" + code)
            require(defaults.string(forKey: "appLanguage") == code)
            require(host.scene.hits.contains { $0.action == "page:settings" && $0.label == settings })
            for page in ["overview", "history", "settings", "quick", "bar", "narrow"] {
                require(dash.sceneInput(page)["language"] as? String == code)
            }
            let restored = DashboardController(defaults: defaults)
            require(restored.localized("Memory") == memory)
            require(restored.sceneInput("settings")["language"] as? String == code)
        }
        click("overlay:menu")
        click("dismiss")
        click("overlay:themes")
        click("dismiss")
        click("page:overview")
        require(dash.demand.detailed && !dash.demand.processDisk)
        print("Live five-minute dashboard, disk table, history, FPS navigation and settings passed")
    }
}

/// Exercise the standalone C plot with two alternating caller-owned buffers.
private struct TrendBuffer {
    private var front = Data()
    private var back = Data()

    mutating func draw(_ frame: CPUFrame, scale: Int, dark: Bool, maximum: Int) -> Data? {
        let points = frame.trend.map {
            PeakmonCPUPlotPoint(
                age_ms: $0.ageMs, percent: $0.percent, starts_segment: $0.startsSegment ? 1 : 0)
        }
        let count = 258 * 86 * scale * scale * 4
        if back.count != count { back = Data(count: count) }
        let ok = back.withUnsafeMutableBytes { output in
            points.withUnsafeBufferPointer { samples in
                let plot = PeakmonCPUPlot(
                    width: 258, height: 86, scale: UInt32(scale), dark: dark ? 1 : 0,
                    maximum: UInt32(maximum), count: UInt32(samples.count), points: samples.baseAddress)
                return peakmon_mirui_trend_v2(
                    plot, dark ? 0x85dbc7 : 0x2c695f, 1, output.bindMemory(to: UInt8.self).baseAddress,
                    UInt32(output.count))
            }
        }
        guard ok == 1 else { return nil }
        swap(&front, &back)
        return front
    }
}
