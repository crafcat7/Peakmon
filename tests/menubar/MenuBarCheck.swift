import AppKit
import PeakmonBridge
import PeakmonMetrics
import PeakmonSensors

@MainActor
extension PopCoverCheck {
    static func checkMenuBarSchedule() async throws {
        let origin = DispatchTime.now()
        var tick = origin
        for _ in 0..<60 {
            tick = MenuBarSchedule.nextTick(
                after: tick, interval: 1, started: tick + 0.015, now: tick + 0.035)
        }
        require(tick == origin + .seconds(60))
        require(
            MenuBarSchedule.nextTick(after: tick, interval: 2, started: tick, now: tick + 0.01) == tick + 2)
        require(
            MenuBarSchedule.nextTick(after: tick, interval: 1, started: tick, now: tick + 0.99) == tick + 1)
        let late = tick + 4
        require(MenuBarSchedule.nextTick(after: tick, interval: 1, started: tick, now: late) == late + 1)
        let delayed = tick + 0.9
        require(
            MenuBarSchedule.nextTick(after: tick, interval: 1, started: delayed, now: tick + 0.99) == delayed
                + 1)

        var polls: [DispatchTime] = []
        var expirations = 0
        let clock = MenuBarSchedule(poll: { polls.append($0) }, expire: { expirations += 1 })
        defer { clock.stop() }
        clock.start()
        require(polls.count == 1)
        var frames = 0
        clock.finish(for: polls[0], interval: 1) { frames += 1 }
        // Simulate a stalled second collection. Only the watchdog may fire.
        try await Task.sleep(for: .milliseconds(4300))
        require(polls.count == 2 && polls[1] == polls[0] + 1 && expirations == 1)
        clock.finish(for: polls[1], interval: 1) { frames += 1 }
        require(frames == 1)
        try await Task.sleep(for: .milliseconds(1200))
        require(polls.count == 3)
        clock.stop()
        clock.finish(for: polls[2], interval: 1) { frames += 1 }
        require(frames == 1 && expirations == 1)
        clock.start()
        require(polls.count == 4)
        print("Menu bar: fixed cadence, no overlapping polls, expiry, stop and restart passed")
    }

    /// Exercise the rendered table and its accessibility text, including missing data.
    private static func columnValues(
        _ fields: [[String: Any]], disk: Bool = false, sort: String,
        ascending: Bool = false, query: String = "", column: String = "pid"
    ) -> [String] {
        let input: [String: Any] = [
            "page": "overview", "native": true, "diskTable": disk, "processes": fields,
        ]
        let scene = MiruiScene()
        let size = CGSize(width: 1060, height: 900)
        let frame = SceneCheckFrame(scene, input, size: size, scale: 1)
        if sort != (disk ? "written" : "cpu") {
            require(frame.click("sort:" + sort, in: scene).isEmpty)
        }
        if ascending { require(frame.click("sort:" + sort, in: scene).isEmpty) }
        if !query.isEmpty {
            require(frame.click("search", in: scene).isEmpty)
            scene.event("input", text: query)
        }
        let result = SceneCheckFrame(scene, nil, size: size, scale: 1)
        let header = result.hit("sort:" + column)
        return scene.readouts.filter {
            $0.rect.midY > header.maxY && $0.rect.midX >= header.minX && $0.rect.midX < header.maxX
        }.map(\.label)
    }

    static func checkProcessGPU() {
        let tasks = [
            ProcessSnapshot(pid: 1, name: "CPU", cpuPercent: 55, memoryBytes: 100),
            ProcessSnapshot(pid: 2, name: "Metal", cpuPercent: 12, memoryBytes: 250, energyImpact: 123.45),
            ProcessSnapshot(pid: 3, name: "Idle", cpuPercent: 2, memoryBytes: 50, energyImpact: 0),
        ]
        let gpu: [Int32: ProcessGPUUsage] = [
            2: ProcessGPUUsage(name: "Metal", percent: 75),
            3: ProcessGPUUsage(name: "Idle", percent: 0),
            4: ProcessGPUUsage(name: "WindowServer", percent: 20),
        ]
        let rows = MiruiProcesses(tasks, gpu: gpu, disk: false).fields
        func pids(_ sort: String, _ ascending: Bool = false) -> [Int] {
            columnValues(rows, sort: sort, ascending: ascending).compactMap(Int.init)
        }
        require(pids("cpu") == [1, 2, 3, 4])
        require(pids("gpu") == [2, 4, 3, 1])
        require(pids("gpu", true) == [3, 4, 2, 1])
        require(pids("bytes", true) == [3, 1, 2, 4])
        require(pids("energy") == [2, 3, 1, 4])
        require(pids("energy", true) == [3, 2, 1, 4])
        require(rows.first { $0["name"] as? String == "Metal" }?["energy"] as? Double == 123.45)
        require(Format.value(nil) == "—" && Format.value(0) == "0.0" && Format.value(123.48) == "123.5")
        require(columnValues(rows, sort: "gpu", query: "window", column: "cpu") == ["—"])
        require(columnValues(rows, sort: "gpu", query: "window", column: "gpu") == ["20.0%"])
        require(columnValues(rows, sort: "gpu", query: "1", column: "gpu") == ["—"])
        require(columnValues(rows, sort: "gpu", query: "3", column: "gpu") == ["0.0%"])
    }

    static func checkProcessDisk() {
        let first = ProcessDiskUsage(readBytes: 800, writtenBytes: 10, readRate: 0, writeRate: 200)
        let second = ProcessDiskUsage(readBytes: 100, writtenBytes: 80, readRate: 5, writeRate: 1)
        let tasks = [
            ProcessSnapshot(pid: 1, name: "First", cpuPercent: 1, memoryBytes: 0, disk: first),
            ProcessSnapshot(pid: 2, name: "Second", cpuPercent: 0, memoryBytes: 0, disk: second),
            ProcessSnapshot(pid: 3, name: "Unknown", cpuPercent: 0, memoryBytes: 0),
        ]
        let rows = MiruiProcesses(tasks, gpu: [:], disk: true).fields
        func pids(_ sort: String, _ ascending: Bool = false, query: String = "") -> [Int] {
            columnValues(rows, disk: true, sort: sort, ascending: ascending, query: query).compactMap(
                Int.init)
        }
        require(pids("read") == [1, 2, 3])
        require(pids("written") == [2, 1, 3])
        require(pids("readRate") == [2, 1, 3])
        require(pids("readRate", true) == [1, 2, 3])
        require(pids("writeRate") == [1, 2, 3])
        require(pids("writeRate", true, query: "sec") == [2])
        let totals: [UInt64?] = [nil, 0, 307_200, 768_761_856, 11_804_930_048, 999_999_993]
        let fields = totals.enumerated().map { i, bytes in
            var row: [String: Any] = ["pid": i]
            row["read"] = bytes
            return row
        }
        require(
            columnValues(fields, disk: true, sort: "pid", ascending: true, column: "read")
                == ["—", "0 B", "307 KB", "768.8 MB", "11.80 GB", "1.00 GB"])
        require(MetricKind.diskReadRate.displayValue(125_000) == "125 KB/s")
        require(MetricKind.diskWriteRate.displayValue(nil) == "—")
    }

    private static func checkProcessDeltas() {
        let size = CGSize(width: 1000, height: 720)
        let patched = MiruiScene()
        let full = MiruiScene()
        let gpu = [Int32(9): ProcessGPUUsage(name: "GPU-only", percent: 10)]
        let first = MiruiProcesses(
            [
                ProcessSnapshot(pid: 1, name: "Exited", cpuPercent: 3, memoryBytes: 1),
                ProcessSnapshot(pid: 2, name: "Old", cpuPercent: 2, memoryBytes: 1, energyImpact: 4),
            ], gpu: gpu, disk: false)
        let next = MiruiProcesses(
            [
                ProcessSnapshot(pid: 2, name: "Replacement", cpuPercent: 8, memoryBytes: 5),
                ProcessSnapshot(pid: 3, name: "New", cpuPercent: 6, memoryBytes: 2),
            ], gpu: gpu, disk: false)
        func compare(_ rows: MiruiProcesses, disk: Bool = false) {
            var input: [String: Any] = [
                "page": "overview", "native": true, "reduceMotion": true, "processes": rows,
                "diskTable": disk,
            ]
            let a = SceneCheckFrame(patched, input, size: size, scale: 1)
            input["processes"] = rows.fields
            let b = SceneCheckFrame(full, input, size: size, scale: 1)
            require(a.bytes == b.bytes && patched.readouts == full.readouts && patched.hits == full.hits)
        }
        compare(first)
        compare(first)
        compare(next)
        for scene in [patched, full] {
            scene.event("query", text: "gpu-only")
            _ = SceneCheckFrame(scene, nil, size: size, scale: 1)
        }
        compare(next)
        require(patched.readouts.contains { $0.label == "GPU-only" })
        for scene in [patched, full] { scene.event("query") }
        // A rejected frame or a different page must not poison the next snapshot.
        let invalid: [String: Any] = ["page": "overview", "processes": first]
        require(patched.render(input: invalid, size: CGSize(width: 16385, height: 1), scale: 1) == nil)
        compare(next)
        for scene in [patched, full] {
            _ = SceneCheckFrame(scene, ["page": "settings"], size: size, scale: 1)
        }
        compare(first)
        compare(MiruiProcesses([], gpu: gpu, disk: false))
        compare(MiruiProcesses([], gpu: [9: ProcessGPUUsage(name: "GPU-only", percent: 99)], disk: false))
        compare(MiruiProcesses([], gpu: gpu, disk: true))
        compare(MiruiProcesses([], gpu: [:], disk: false))
        let io = ProcessDiskUsage(readBytes: 0, writtenBytes: .max, readRate: nil, writeRate: 0)
        let tasks = [
            ProcessSnapshot(pid: 1, name: "Old", cpuPercent: 2, memoryBytes: 4),
            ProcessSnapshot(
                pid: 1, name: "工具 🐈", cpuPercent: 0, memoryBytes: 0, threadCount: 0,
                energyImpact: 0, disk: io),
            ProcessSnapshot(pid: 2, name: "A \"helper\"", cpuPercent: 124.8, memoryBytes: 9),
        ]
        compare(MiruiProcesses(tasks, gpu: gpu, disk: true), disk: true)
        compare(MiruiProcesses(tasks, gpu: gpu, disk: false))
        let bad = ProcessSnapshot(pid: 1, name: "Bad", cpuPercent: .nan, memoryBytes: 0)
        let frame: [String: Any] = [
            "page": "overview", "processes": MiruiProcesses([bad], gpu: [:], disk: false),
        ]
        require(patched.render(input: frame, size: size, scale: 1) == nil)
        compare(first)
    }

    private static func checkStatusTemplate() {
        func composite(_ image: CGImage) -> Data {
            let rect = CGRect(x: 0, y: 0, width: image.width, height: image.height)
            let row = image.width * 4
            let context = CGContext(
                data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                bytesPerRow: row, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue
                    | CGImageAlphaInfo.premultipliedFirst.rawValue)!
            context.setFillColor(red: 0.9, green: 0.7, blue: 0.6, alpha: 1)
            context.fill(rect)
            context.draw(image, in: rect)
            return Data(bytes: context.data!, count: row * image.height)
        }
        let scene = MiruiScene()
        let reference = MiruiScene()
        let cpu = MenuBarReadout([.cpuPercent], frame: nil, sample: nil).statusInput
        let all = MenuBarReadout(MenuBarSegment.allCases, frame: nil, sample: nil).statusInput
        require(scene.renderStatus([], scale: 2) == nil)
        require(scene.renderStatus(cpu, scale: 0) == nil)
        require(scene.renderStatus(cpu, scale: 3) == nil)
        for scale in [1, 2, 1] {
            for fields in [cpu, all, cpu] {
                guard let mask = scene.renderStatus(fields, scale: scale),
                    let expected = reference.render(
                        input: ["page": "status", "status": fields],
                        size: CGSize(width: scene.statusWidth, height: 20), scale: scale),
                    let pixels = mask.dataProvider?.data, let original = expected.dataProvider?.data
                else {
                    require(false)
                    return
                }
                require(mask.width == reference.statusWidth * scale && mask.height == 20 * scale)
                require(mask.alphaInfo == .premultipliedFirst && expected.alphaInfo == .last)
                require(CFEqual(pixels, original))
                require(composite(mask) == composite(expected))
            }
        }
    }

    static func checkMenuBar() {
        checkStatusTemplate()
        checkProcessDeltas()
        checkProcessGPU()
        checkProcessDisk()
        let domain = "org.peakmon.menubar." + UUID().uuidString
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        require(MenuBarSettings(defaults: defaults).segments == [.cpuPercent])
        defaults.set("cpuGraph,networkRate,unknown,cpuPercent,download", forKey: "menuBarSegments")
        let menu = MenuBarSettings(defaults: defaults)
        let selection = menu.segments
        require(selection == [.cpuPercent, .download, .upload])
        require(defaults.string(forKey: "menuBarSegments") == "cpuPercent,download,upload")
        menu.move(.upload, to: 0)
        require(MenuBarSettings(defaults: defaults).segments == [.upload, .cpuPercent, .download])
        menu.toggle(.cpuPercent)
        menu.toggle(.download)
        menu.toggle(.upload)
        require(menu.segments == [.upload])
        defaults.set(
            "diskGraph,diskRate,upload,networkGraph,powerGraph,memoryGraph,gpuGraph",
            forKey: "menuBarSegments")
        require(
            MenuBarSettings(defaults: defaults).segments == [
                .diskRead, .diskWrite, .upload, .download, .powerWatts, .memoryPercent, .gpuPercent,
            ])
        defaults.removeObject(forKey: "menuBarSegments")
        defaults.set(MetricKind.gpuUtilization.rawValue, forKey: "menuBarMetric")
        require(MenuBarSettings(defaults: defaults).segments == [.gpuPercent])
        require(MenuBarSegment.number(for: .powerPackage) == nil)
        require(MetricUnit.percent.fixedChartMaximum == 100)
        require(MetricUnit.watts.fixedChartMaximum == nil)
        require(Format.networkBits(nil) == "—" && Format.networkBits(.nan) == "—")
        require(Format.networkBits(-1) == "—" && Format.networkBits(.infinity) == "—")
        require(Format.networkBits(0) == "0.00 b/s")
        require(Format.networkBits(1_000) == "8.00 kb/s")
        require(Format.networkBits(1_418_750) == "11.35 Mb/s")
        require(Format.networkBits(125_000_000) == "1.00 Gb/s")

        let rates: [(Double?, String)] = [
            (nil, "—"), (.nan, "—"), (.infinity, "—"), (-1, "—"), (0, "0B"), (825, "825B"),
            (1000, "1.0K"), (86000, "86K"), (999499, "999K"), (999500, "1.0M"),
            (2_400_000, "2.4M"), (9_960_000, "10M"), (999_000_000, "999M"), (1e9, "1.0G"),
        ]
        for (raw, expected) in rates {
            require(MenuBarReadout.compact(raw, kind: .netInRate) == expected)
            require(MenuBarReadout.compact(raw, kind: .diskWriteRate) == expected)
        }

        let stream = CPUStream(maxAgeMs: 1500)
        _ = stream.push(CPUTicks(user: 0, system: 0, idle: 0, nice: 0), atMs: 0)
        let scene = MiruiScene()
        func label(_ segments: [MenuBarSegment], _ frame: CPUFrame? = nil, scale: Int = 2) -> NSImage {
            let readout = MenuBarReadout(segments, frame: frame, sample: nil)
            guard let image = readout.render(using: scene, scale: scale)?.template else {
                require(false)
                return NSImage(size: .zero)
            }
            require(image.isTemplate && image.size.height == 20 && image.size.width > 0)
            return image
        }
        let blank = label(selection)
        require(label([.upload]).tiffRepresentation != label([.diskRead]).tiffRepresentation)
        require(label(MenuBarSegment.allCases, scale: 1).size.width > blank.size.width)
        require(label(MenuBarSegment.allCases).size.width > blank.size.width)
        require(label([.download, .upload, .cpuPercent]).size.width == blank.size.width)
        require(label([.cpuPercent, .download, .upload, .gpuPercent]).size.width > blank.size.width)
        require(
            label([.cpuPercent, .memoryPercent]).size.width < label([.cpuPercent]).size.width
                + label([.memoryPercent]).size.width)
        let used = 666_024_616_447.0
        require(MetricKind.diskUsed.displayValue(used) == "666.02 GB")
        require(MetricKind.diskTotal.displayValue(994_662_584_320) == "994.66 GB")
        require(MetricKind.diskUsed.scaled(1_000_000_000) == 1)
        require(MenuBarReadout.compact(used, kind: .diskUsed) == "666GB")
        require(MenuBarReadout.compact(862 * 1_073_741_824, kind: .diskUsed) == "926GB")
        require(MenuBarReadout.compact(1_500_000_000_000, kind: .diskUsed) == "1.50TB")
        require(MetricKind.memoryUsed.displayValue(64 * 1_073_741_824) == "64.00 GB")
        require(MetricKind.memoryUsed.displayValue(48_046_014_464) == "44.75 GB")
        // Process footprints keep their compact precision.
        require(Format.amount(48_046_014_464) == "44.7 GB")
        require(MenuBarReadout.compact(69.916, kind: .memoryUsedPercent) == "70%")
        require(MetricKind.diskReadRate.displayValue(2_000_000) == "2.00 MB/s")

        let pairs: [(MenuBarSegment, MenuBarSegment)] = [
            (.download, .upload), (.diskRead, .diskWrite), (.leftFan, .rightFan),
            (.powerWatts, .cpuTemperature),
        ]
        for (first, second) in pairs {
            let pair = label([first, second])
            let reversed = label([second, first])
            require(pair.size == reversed.size && pair.tiffRepresentation != nil)
            require(pair.tiffRepresentation != reversed.tiffRepresentation)
            require(
                label([.cpuPercent, first, second]).size.width
                    < label([first, .cpuPercent, second]).size.width)
            require(
                label([.cpuPercent, first, second]).size.width
                    == label([second, first, .cpuPercent]).size.width)
        }
        let adjacent: [MenuBarSegment] = [.download, .upload, .diskRead, .diskWrite, .leftFan, .rightFan]
        let apart: [MenuBarSegment] = [.download, .diskRead, .leftFan, .upload, .diskWrite, .rightFan]
        require(label(adjacent).size.width < label(apart).size.width)
        let blankCPU = label([.cpuPercent])
        var ticks: UInt64 = 0
        for (index, percent) in [0, 7, 25, 100].enumerated() {
            ticks += UInt64(percent)
            let total = UInt64((index + 1) * 100)
            let frame = stream.push(
                CPUTicks(user: ticks, system: 0, idle: total - ticks, nice: 0),
                atMs: total * 10)
            let reading = MenuBarReadout(selection, frame: frame, sample: nil)
            require(label(selection, frame).size.width == blank.size.width)
            let single = label([.cpuPercent], frame)
            require(single.size.width == blankCPU.size.width)
            require(single.tiffRepresentation != blankCPU.tiffRepresentation)
            require(reading.statusInput.first?["value"] == "\(percent)%")
            require(
                label([.cpuPercent, .download], frame).size.width
                    == label([.cpuPercent, .download]).size.width)
            require(reading.details.first == "CPU \(frame.popCover)")
        }
        print(
            "Menu bar: selection, stacking, reordering, compact rates, missing readings and stable width passed"
        )
    }
}
