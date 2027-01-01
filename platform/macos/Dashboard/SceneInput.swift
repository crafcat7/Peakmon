import AppKit
import PeakmonBridge
import PeakmonMetrics

extension ThemePack.Palette {
    fileprivate var fields: [String: String] {
        ["canvas": canvas, "ink": ink, "secondary": secondary, "divider": divider, "accent": accent]
    }
}

extension DashboardController {
    var page: String {
        switch tab {
        case .overview: "overview"
        case .settings: "settings"
        case .history: historySelection == .frameRate ? "fps" : "history"
        }
    }

    private var dark: Bool {
        switch appearance {
        case .dark: true
        case .light: false
        case .system: NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        }
    }

    private var metrics: [MetricKind] {
        var kinds: [MetricKind] = [
            .cpuTotal, .gpuUtilization, .memoryUsedPercent, .memoryPressureLevel, .memorySwapUsed,
            .diskReadRate, .diskWriteRate, .netInRate, .netOutRate, .powerSystem, .thermalCPU, .thermalGPU,
        ]
        for kind in [MetricKind.fanLeftRPM, .fanRightRPM] where sample?.observed.contains(kind) == true {
            kinds.append(kind)
        }
        return kinds
    }

    /// Keep host-specific units and time bases at the feed boundary. No view
    /// coordinates, font settings, renderer choices or hit boxes cross this API.
    func sceneInput(_ page: String) -> [String: Any] {
        let workspace = NSWorkspace.shared
        let opaque =
            workspace.accessibilityDisplayShouldReduceTransparency
            || workspace.accessibilityDisplayShouldIncreaseContrast
        let isDark = dark
        let quick = page == "quick"
        let bar = page == "bar" || page == "narrow"
        var data: [String: Any] = [
            "page": page, "native": true, "dark": isDark,
            "language": language.rawValue,
            "opaque": opaque, "solid": opaque || themes.material == .solid,
            "reduceMotion": workspace.accessibilityDisplayShouldReduceMotion,
        ]
        if !quick && !bar {
            data["device"] = MacDetails.current.model
            data["details"] = MacDetails.current.details
        }
        if page == "overview" || page == "history" {
            let now = sample?.timestamp ?? timestamp
            data["clock"] = Int(now.timeIntervalSince1970) + TimeZone.current.secondsFromGMT(for: now)
        }
        if let theme = themes.active, !workspace.accessibilityDisplayShouldIncreaseContrast {
            let palette = isDark ? theme.dark : theme.light
            data["palette"] = palette.fields
            if let mark = theme.decoration {
                data["decoration"] = ["form": mark.form.rawValue, "mark": mark.mark] as [String: Any]
            }
            let host: UInt32 = isDark ? 0x1c1d1c : 0xfaf9f5
            if let bg = UInt32(palette.canvas.dropFirst(), radix: 16),
                let ink = UInt32(palette.ink.dropFirst(), radix: 16),
                ThemeSchema.contrast(ink, host) < 4.5 || ThemeSchema.contrast(bg, host) > 1.6
            {
                data["solid"] = true
                data["opaque"] = true
            }
        }
        if page == "settings" {
            settings(&data)
            return data
        }
        if page == "history" || page == "fps" {
            history(&data, fps: page == "fps")
            return data
        }

        // The options and metric picker replace the activity area entirely.
        if quick && (statusQuick == .menu || statusQuick == .metrics) { return data }
        let readings = sample?.values ?? [:]
        let cpu = sample?.cpu ?? frame
        data["cpu"] = cpu?.percent
        data["gpu"] = readings[.gpuUtilization]
        data["power"] = readings[.powerSystem]
        if bar { return data }
        data["lines"] = MiruiActivity(cpu: cpu, sample: sample, window: quick ? .quick : .dashboard)
        if !quick || statusQuick == .resources { data["resources"] = resources(readings) }
        if quick {
            if statusQuick == .processes {
                data["processes"] =
                    sample?.processes.prefix(3).map {
                        ["pid": $0.pid, "name": $0.name, "cpu": $0.cpuPercent] as [String: Any]
                    } ?? []
            }
            return data
        }
        data["gap"] = sample?.activityGap ?? 1.6
        data["activityMetrics"] = [0, 1, 9]
        data["diskTable"] = processDisk
        data["processes"] = MiruiProcesses(
            sample?.processes ?? [], gpu: sample?.processGPU ?? [:], disk: processDisk)
        data["summary"] = [
            [localized("Average"), MetricKind.cpuTotal.displayValue(cpu?.summary?.average)],
            [localized("Minimum"), MetricKind.cpuTotal.displayValue(cpu?.summary?.minimum)],
            [localized("Peak"), MetricKind.cpuTotal.displayValue(cpu?.summary?.maximum)],
            [localized("User"), MetricKind.cpuTotal.displayValue(cpu?.trend.last?.user)],
            [localized("System"), MetricKind.cpuTotal.displayValue(cpu?.trend.last?.system)],
            [localized("Idle"), MetricKind.cpuTotal.displayValue(cpu?.trend.last?.idle)],
        ]
        data["cpuNote"] = localized("1 minute")
        data["sensors"] = sensors(readings)
        data["sensorNote"] = localized(
            "System power is read directly from SMC. Supply readings may overlap and cannot be added.")
        return data
    }

    private func resources(_ v: [MetricKind: Double]) -> [[String: Any]] {
        var out = [[String: Any]]()
        for (kind, icon, total) in [
            (MetricKind.memoryUsed, "memory", Double(ProcessInfo.processInfo.physicalMemory) as Double?),
            (.diskUsed, "disk", v[.diskTotal]),
        ] {
            var row: [String: Any] = [
                "name": localized(kind.titleKey), "icon": icon,
                "value": kind.displayValue(v[kind]) + "  /  " + kind.displayValue(total),
                "metric": kind == .memoryUsed ? 2 : 5,
                "highlight": emphasizedMetric == (kind == .memoryUsed ? .memoryUsedPercent : .diskUsed),
            ]
            if let used = v[kind], let total, total > 0 { row["ratio"] = min(1, max(0, used / total)) }
            out.append(row)
        }
        let down = "↓ " + MetricKind.netInRate.displayValue(v[.netInRate])
        let up = "↑ " + MetricKind.netOutRate.displayValue(v[.netOutRate])
        out.append([
            "icon": "network", "name": localized("Network"), "down": down, "up": up,
            "value": down + "  " + up, "metric": 7,
            "highlight": emphasizedMetric == .netInRate || emphasizedMetric == .netOutRate,
        ])
        if sample?.observed.contains(.batteryLevel) == true {
            let source =
                v[.batteryPowerSource].map {
                    localized($0 == 0 ? "On battery" : $0 == 1 ? "Charging" : "Connected")
                } ?? ""
            let charge = v[.batteryLevel].map { Format.value($0, digits: 0) + "%" } ?? "—"
            out.append([
                "icon": "battery", "name": localized("Battery"), "value": source + "   " + charge,
                "highlight": emphasizedMetric == .batteryLevel,
            ])
        }
        let detail = [MetricKind.thermalCPU, .fanLeftRPM].filter { sample?.observed.contains($0) == true }
            .map { $0.displayValue(v[$0]) }.joined(separator: "   ")
        out.append([
            "icon": "temp", "name": localized("Sensors"), "value": detail.isEmpty ? "—" : detail,
            "highlight": emphasizedMetric == .fanLeftRPM || emphasizedMetric == .fanRightRPM,
        ])
        return out
    }

    private func sensors(_ v: [MetricKind: Double]) -> [[String]] {
        let fields: [(MetricKind, String)] = [
            (.powerSystem, "System power"), (.powerCPUSupply, "CPU supply"),
            (.powerGPUClusters, "GPU clusters"),
            (.powerGPUShared, "GPU shared supply"), (.powerDRAMSupply, "Memory supply"),
            (.powerDisplayBacklight, "Display backlight"),
            (.thermalCPU, "CPU temperature"), (.thermalGPU, "GPU temperature"), (.fanLeftRPM, "Left fan"),
            (.fanRightRPM, "Right fan"),
            (.memoryPressureLevel, "Memory pressure"), (.memoryWired, "Wired memory"),
            (.memoryCompressed, "Compressed memory"),
            (.memorySwapUsed, "Swap used"), (.gpuMemoryInUse, "GPU memory"), (.diskReadRate, "Disk read"),
            (.diskWriteRate, "Disk write"),
            (.batteryHealth, "Battery health"), (.batteryCycleCount, "Cycle count"),
            (.batteryTemperature, "Battery temperature"),
        ]
        return fields.compactMap { kind, name in
            guard
                sample?.observed.contains(kind) == true
                    || [.powerSystem, .thermalCPU, .memoryPressureLevel, .diskReadRate, .diskWriteRate]
                        .contains(kind)
            else { return nil }
            return [localized(name), kind.displayValue(v[kind], language: language)]
        }
    }

    private func history(_ data: inout [String: Any], fps: Bool) {
        let kinds = metrics
        data["metrics"] = kinds.map {
            localized(
                $0 == .memoryUsedPercent
                    ? "Memory usage" : $0 == .memoryPressureLevel ? "Memory pressure" : $0.titleKey)
        }
        data["metricIcons"] = [
            "cpu", "gpu", "memory", "memory", "memory", "disk", "disk", "down", "up", "power", "temp", "temp",
            "temp", "temp",
        ]
        data["recording"] = fpsSession != nil
        if fps {
            guard let sample, fpsSession == nil || sample.fpsSession == fpsSession else { return }
            let session = sample.fps
            data["source"] = session.source.map { localized($0.name) }
            data["unavailable"] = sample.fpsUnavailable
            let rates = session.readings.lazy.map(\.framesPerSecond)
            data["stats"] = [rates.last, session.averageFPS, rates.min(), rates.max()].map {
                $0.map { Format.value($0) + " FPS" } ?? "—"
            }
            data["fps"] = session.readings.enumerated().map { i, reading -> [Any] in
                let start = session.startedAt ?? reading.intervalStart
                let gap =
                    i > 0
                    && reading.intervalStart.timeIntervalSince(session.readings[i - 1].intervalEnd) > 0.1
                return [
                    max(0, 60 - reading.intervalEnd.timeIntervalSince(start)), reading.framesPerSecond, gap,
                ]
            }
            return
        }
        guard case .metric(let kind) = historySelection else { return }
        data["metric"] = kinds.firstIndex(of: kind) ?? 0
        data["hours"] = Int(historyRange.duration / 3600)
        data["unit"] = kind.suffix
        guard let sample, sample.range == historyRange else {
            data["loading"] = true
            return
        }
        data["events"] = sample.events.sorted { $0.endDate > $1.endDate }.map { event -> [String: Any] in
            let processes = event.processes.map {
                "\($0.name)    \($0.pid)    \(Format.value($0.cpuPercent))%    \(Format.amount(Double($0.memoryBytes)))"
            }
            return [
                "name": localized(event.metricKind.titleKey),
                "time": event.startDate.cpuClock + " – " + event.endDate.cpuClock,
                "value": event.metricKind.displayValue(event.peakValue, language: language),
                "metric": kinds.firstIndex(of: event.metricKind) ?? 0,
                "start": sample.timestamp.timeIntervalSince(event.startDate),
                "end": sample.timestamp.timeIntervalSince(event.endDate),
                "detail": ([localized(event.reason)] + processes).joined(separator: "\n"),
                "id": event.id.uuidString,
            ]
        }
        guard sample.metric == kind else {
            data["loading"] = true
            return
        }
        let window = HistoryWindow(sample.history, range: historyRange, now: sample.timestamp, fit: false)
        let pressure = kind == .memoryPressureLevel
        let levels = pressure ? MemoryPressureLevel.allCases.map(\.rawValue) : []
        if pressure {
            data["levels"] = levels.map { Format.pressure($0, language: language) }
            data["stepped"] = true
        }
        data["stats"] = [window.buckets.last?.last, window.mean, window.minimum, window.peak].map {
            kind.displayValue($0, language: language)
        }
        let slow =
            kind.unit == .rpm || kind.unit == .celsius || kind == .diskReadRate || kind == .diskWriteRate
        let gap = max(slow ? 31 : sample.activityGap, historyRange.bucketInterval * 1.6)
        data["tolerance"] = gap / 2
        var factor = 1.0
        if kind.unit == .bytes || kind.unit == .bytesPerSecond {
            var unit = "B"
            for next in ["KB", "MB", "GB", "TB"] where (window.peak ?? 0) >= factor * kind.byteBase {
                factor *= kind.byteBase
                unit = next
            }
            data["unit"] = " " + unit + (kind.unit == .bytes ? "" : "/s")
        }
        func scaled(_ n: Double) -> Double { pressure ? Double(levels.firstIndex(of: n) ?? 0) : n / factor }
        var previous: Double?
        data["history"] = window.buckets.map { bucket -> [Any] in
            let age = sample.timestamp.timeIntervalSince(bucket.lastSampleDate)
            let separated = previous.map { $0 - age > gap } ?? true
            previous = age
            return [
                age, scaled(pressure ? bucket.last : bucket.avg), separated, scaled(bucket.min),
                scaled(bucket.max),
            ]
        }
    }

    private func settings(_ data: inout [String: Any]) {
        data["appVersion"] = AppRelease.version
        data["updateState"] = updateState.rawValue
        data["appearance"] = appearance.rawValue
        data["material"] = themes.material.rawValue
        data["theme"] = themes.selectedName
        data["themes"] = themes.packs.map(\.name)
        let selectedID = themes.selectedID
        data["themeIndex"] = themes.packs.firstIndex { $0.id == selectedID }
        data["themeSwatches"] = themes.packs.map { [$0.light.accent, $0.dark.accent, $0.dark.canvas] }
        data["message"] = themes.message(in: language)
        if let preview = themes.preview {
            data["preview"] = preview.name
            data["previewPalette"] = [preview.light.fields, preview.dark.fields]
            let installed = themes.packs.first { $0.id == preview.id }
            data["previewInstalled"] = installed != nil
            data["replace"] = installed != nil && installed != preview
        }
        data["order"] = menuBar.segments.map(\.rawValue)
        data["menuLabel"] = menuBar.segments.map { localized($0.titleKey) }.joined(separator: " · ")
        data["choices"] = MenuBarSegment.allCases.map { ["id": $0.rawValue, "name": localized($0.titleKey)] }
        data["menuWidth"] = Int(menuBarWidth)
        data["status"] =
            MenuBarReadout(
                menuBar.segments, frame: frame, sample: sample, language: language
            ).statusInput
        data["floating"] = barSettings.enabled
        data["autoHide"] = barSettings.autoHide
        data["side"] = barSettings.placement.side?.rawValue ?? "free"
        data["readings"] = barSettings.readings.rawValue
        // The bar can be closed from its own window while the editor is open.
        if barSettings.readings == .custom { data["barOrder"] = barSettings.segments.map(\.rawValue) }
    }

    func dispatch(_ command: String) {
        let parts = command.components(separatedBy: ":")
        let value = parts.last ?? ""
        let bar = barSettings
        switch parts.first {
        case "update":
            if value == "check" { checkForUpdates() }
            if value == "open" { openRelease() }
        case "page":
            switch value {
            case "settings": tab = .settings
            case "overview": tab = .overview
            case "history": tab = .history
            case "fps":
                selectHistory(.frameRate)
                tab = .history
            default: break
            }
        case "hours": historyRange = HistoryRange(rawValue: value + "h") ?? .oneHour
        case "metric":
            guard let n = Int(value), metrics.indices.contains(n) else { return }
            selectHistory(.metric(metrics[n]))
            tab = .history
        case "observe": fpsSession = fpsSession == nil ? UUID() : nil
        case "table": processDisk = value == "disk"
        case "language":
            if let selection = AppLanguage(rawValue: value) { language = selection }
        case "appearance": appearance = Appearance(rawValue: value) ?? .system
        case "material": themes.material = OverlayMaterial(rawValue: value) ?? .glass
        case "floating": bar.enabled.toggle()
        case "autoHide": bar.autoHide.toggle()
        case "readings":
            if let mode = FloatingBarSettings.Readings(rawValue: value) { bar.readings = mode }
        case "barReset": bar.resetCustom()
        case "barToggle":
            if let field = MenuBarSegment(rawValue: value) { bar.toggle(field) }
        case "barMove":
            if parts.count == 3, let index = Int(parts[1]), value == "up" || value == "down" {
                bar.move(index, up: value == "up")
            }
        case "side":
            bar.placement = EdgePlacement(
                display: window?.screen?.edgeDisplayID, side: EdgePlacement.Side(rawValue: value),
                freeHorizontal: value == "free" ? bar.placement.horizontal : nil)
        case "menuReset": menuBar.set([.cpuPercent])
        case "toggle": if let item = MenuBarSegment(rawValue: value) { menuBar.toggle(item) }
        case "move":
            if parts.count == 3, let i = Int(parts[1]), menuBar.segments.indices.contains(i) {
                menuBar.move(menuBar.segments[i], to: i + (value == "up" ? -1 : 1))
            }
        case "theme":
            if let i = Int(value), themes.packs.indices.contains(i) {
                themes.error = nil
                themes.preview = themes.packs[i]
            }
        case "reset": themes.apply(nil)
        case "apply": if let pack = themes.preview { themes.apply(pack) }
        case "cancel": themes.preview = nil
        case "remove": if let pack = themes.preview { themes.remove(pack.id) }
        case "import": themes.choose()
        case "back": if themes.preview != nil { themes.preview = nil } else { window?.performClose(nil) }
        default: return
        }
        if ["material", "reset", "apply", "remove"].contains(parts.first ?? "") { updateBarAppearance() }
    }
}
