import CPeakmon
import CoreGraphics
import Foundation
import PeakmonBridge
import PeakmonMetrics
import PeakmonSensors

extension PopCoverCheck {
    static func checkActivityFrames(_ sample: DesktopSample) {
        let stream = CPUStream(maxAgeMs: 1500)
        var user: UInt64 = 0
        func push(_ i: UInt64) -> CPUFrame {
            let total = i * 1000
            user += (i * 137) % 1000
            return stream.push(
                CPUTicks(user: user, system: 0, idle: total - user, nice: 0), atMs: total)
        }
        for i in 0..<60 { _ = push(UInt64(i)) }
        let cpu = push(60)
        let typed = MiruiScene()
        let reference = MiruiScene()
        for (page, seconds) in [("quick", 60.0), ("overview", 300.0)] {
            let size = page == "quick" ? PopCoverLayout.standard.size : CGSize(width: 1000, height: 720)
            var data: [String: Any] = [
                "page": page, "quick": "standard", "native": true, "reduceMotion": true,
                "cpu": cpu.percent as Any, "gap": sample.activityGap,
            ]
            var json = [String: [[Any]]]()
            for (kind, key) in [
                (MetricKind.cpuTotal, "cpu"), (.gpuUtilization, "gpu"), (.powerSystem, "power"),
            ] {
                if kind == .cpuTotal && page == "quick" {
                    json[key] = cpu.trend.map { [Double($0.ageMs) / 1000, $0.percent, $0.startsSegment] }
                } else {
                    var previous: Double?
                    json[key] = (sample.lines[kind] ?? []).compactMap { bucket -> [Any]? in
                        let age = sample.timestamp.timeIntervalSince(bucket.lastSampleDate)
                        guard age >= 0 && age <= seconds else { return nil }
                        defer { previous = age }
                        return [age, bucket.last, previous.map { $0 - age > sample.activityGap } ?? true]
                    }
                }
            }
            for scale in [1, 2] {
                data["lines"] = MiruiActivity(
                    cpu: cpu, sample: sample, window: page == "quick" ? .quick : .dashboard)
                let result = SceneCheckFrame(typed, data, size: size, scale: scale)
                data["lines"] = json
                let expected = SceneCheckFrame(reference, data, size: size, scale: scale)
                require(result.bytes == expected.bytes && typed.hits == reference.hits)
                require(typed.readouts == reference.readouts)
            }
        }
        print("Live CPU, GPU and power buffers match JSON at both scales")
    }

    static func checkTimelineRendering() {
        struct ChartPoint {
            let age, value: Double
            let gap: Bool
            var low: Double? = nil
            var high: Double? = nil
        }
        var samples: [PeakmonTimelinePoint] = []
        var front = Data()
        var back = Data()
        func chart(
            _ points: [ChartPoint], _ seconds: Double, scale: Int, stepped: Bool = false,
            live: Bool = false
        ) -> Data? {
            samples.removeAll(keepingCapacity: true)
            samples.reserveCapacity(points.count)
            func normalized(_ value: Double) -> Double {
                min(1, max(0, value / 100)) * 100
            }
            var previous: Double?
            for sample in points {
                let low = sample.low ?? sample.value
                let high = sample.high ?? sample.value
                guard sample.age.isFinite, sample.value.isFinite, low.isFinite, high.isFinite, low <= high,
                    sample.age <= (previous ?? .infinity)
                else { return nil }
                // Older history buckets and readings outside the recording
                // interval must not turn into synthetic samples on the edges.
                guard (0...seconds).contains(sample.age) else { continue }
                let age = UInt64((sample.age * 1000).rounded())
                let gap = sample.gap || (previous.map { $0 - sample.age > 61 } ?? true)
                previous = sample.age
                var point = PeakmonTimelinePoint(
                    age_ms: age, value: normalized(sample.value),
                    low: normalized(low), high: normalized(high), starts_segment: gap ? 1 : 0)
                // Timestamps may collide after rounding. Preserve the last value
                // and the extrema of the bucket, without losing an earlier break.
                if let last = samples.last, last.age_ms == age {
                    point.low = min(last.low, point.low)
                    point.high = max(last.high, point.high)
                    point.starts_segment |= last.starts_segment
                    samples.removeLast()
                }
                samples.append(point)
            }
            let count = 248 * 108 * scale * scale * 4
            if back.count != count { back = Data(count: count) }
            let ok = back.withUnsafeMutableBytes { output in
                samples.withUnsafeBufferPointer { source in
                    let plot = PeakmonTimeline(
                        window_ms: UInt64((seconds * 1000).rounded()),
                        width: UInt32(248), height: UInt32(108), scale: UInt32(scale),
                        dark: 0, tint: 0x2C695F,
                        live: live && (previous ?? .infinity) <= 61 ? 1 : 0,
                        stepped: stepped ? 1 : 0, count: UInt32(source.count),
                        points: source.baseAddress)
                    return peakmon_mirui_timeline_v1(
                        plot, output.bindMemory(to: UInt8.self).baseAddress, UInt32(output.count))
                }
            }
            guard ok == 1 else { return nil }
            swap(&front, &back)
            return front
        }
        for scale in [1, 2] {
            let series = [
                ChartPoint(age: 60, value: 25, gap: true),
                ChartPoint(age: 15, value: 75, gap: false, low: 10, high: 90),
            ]
            guard let bytes = chart(series, 60, scale: scale, stepped: true) else {
                require(false)
                return
            }
            require(bytes.count == scale * scale * 248 * 108 * 4)
            require(bytes == chart(series, 60, scale: scale, stepped: true))
            let retained = Array(bytes)
            func alpha(_ x: Int, _ y: Int) -> UInt8 { bytes[(y * scale * (248 * scale) + x * scale) * 4 + 3] }
            require(alpha(60, 79) > 110 && alpha(60, 63) < 80)
            require(alpha(184, 17) > 25)
            require(chart(series, 60, scale: scale) != bytes)
            for seconds in [60, 300, 900, 3600, 21600, 86400] {
                let step = seconds == 86400 ? 60 : seconds == 21600 ? 10 : 1
                let samples: [ChartPoint] = stride(from: seconds, through: 0, by: -step).map { t in
                    ChartPoint(age: Double(t), value: t == 0 ? 99 : 25, gap: t == step * 3)
                }
                guard let data = chart(samples, Double(seconds), scale: scale, live: true)
                else {
                    require(false)
                    return
                }
                require(data.count == scale * scale * 248 * 108 * 4)
                require(data[(5 * scale * 248 * scale + 244 * scale) * 4 + 3] > 180)
            }
            let outside = [
                ChartPoint(age: 61, value: 92, gap: false),
                ChartPoint(age: -1, value: 39, gap: false),
            ]
            let grid = chart([], 60, scale: scale)
            require(grid != nil && chart(outside, 60, scale: scale, live: true) == grid)
            let merged = [
                ChartPoint(age: 1.0001, value: 80, gap: false),
                ChartPoint(age: 1.0, value: 20, gap: false),
            ]
            let bucket = [ChartPoint(age: 1, value: 20, gap: false, low: 20, high: 80)]
            let expected = chart(bucket, 60, scale: scale)
            require(expected != nil && chart(merged, 60, scale: scale) == expected)
            require(
                chart([ChartPoint(age: 0, value: .nan, gap: false)], 60, scale: scale) == nil)
            require(bytes.elementsEqual(retained))
            let scene = MiruiScene()
            let size = CGSize(width: 1000, height: 720)
            let points: [[Any]] = [[300, 10, true], [150, 40, false], [0, 25, false]]
            let input: [String: Any] = [
                "page": "overview", "activityMetrics": [0, 1, 2],
                "cpu": 25.0, "lines": ["cpu": points],
            ]
            let frame = SceneCheckFrame(scene, input, size: size, scale: scale)
            let row = frame.hit("metric:0")
            let chartEnd = MiruiLayout(size: size, chinese: false).activity.maxX
            let x = Int((row.maxX + chartEnd) / 2)
            scene.event("hover", x: x, y: Int(row.midY))
            let hover = SceneCheckFrame(scene, nil, size: size, scale: scale)
            require(hover.region(row) != frame.region(row))
            require(scene.readouts.contains { $0.label == "40.0" && row.intersects($0.rect) })
            scene.event("leave")
            let restored = SceneCheckFrame(scene, nil, size: size, scale: scale)
            require(restored.bytes == frame.bytes)
            let original = Array(frame.region(row))
            for hours in [1, 6, 24] {
                let history: [String: Any] = [
                    "page": "history", "hours": hours, "unit": "%", "metrics": ["CPU"],
                    "history": [[hours * 3600, 25, true, 10, 90], [0, 65, false, 40, 97]] as [[Any]],
                ]
                let plot = SceneCheckFrame(scene, history, size: size, scale: scale)
                let action = "hours:" + String(hours)
                require(plot.click(action, in: scene) == action)
            }
            require(frame.region(row).elementsEqual(original))
        }
        print("mirui timelines: hover, 1 min to 24 h, peak envelopes, pressure steps, pixel lifetime passed")
    }
}
