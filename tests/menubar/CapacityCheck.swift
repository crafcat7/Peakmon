import CPeakmon
import Foundation
import PeakmonBridge

@MainActor
enum CapacityCheck {
    static func run() {
        PopCoverCheck.checkCapacityRendering()
        for scale in [1, 2] {
            let width = 240 * scale
            let height = 10 * scale
            func render(_ used: Double?, _ total: Double?) -> Data? {
                let ratio = (used ?? .nan) / (total ?? .nan)
                let bar = PeakmonCapacity(
                    ratio: ratio, width: UInt32(width), height: UInt32(height),
                    scale: UInt32(scale), segments: 40, tint: 0x102030, track: 0xf1f2f3)
                var pixels = Data(count: width * height * 4)
                let ok = pixels.withUnsafeMutableBytes { output in
                    peakmon_mirui_capacity_v1(
                        bar, output.bindMemory(to: UInt8.self).baseAddress, UInt32(output.count))
                }
                return ok == 1 ? pixels : nil
            }
            let idle = render(0, 50)
            precondition(idle?.count == width * height * 4)
            precondition(render(nil, 50) == idle && render(40, nil) == idle && render(10, 0) == idle)
            precondition(render(.nan, 50) == idle && render(75, 50) == render(50, 50))
            let half = render(25, 50)
            precondition(half?[0] == 16 && half?[width * 2] == 241)
            precondition(half?[(6 * scale - 1) * 4 + 3] == 0)
        }
    }
}

extension PopCoverCheck {
    static func checkCapacityRendering() {
        let size = CGSize(width: 1000, height: 720)
        for scale in [1, 2] {
            let scene = MiruiScene()
            func draw(_ ratio: Double?) -> SceneCheckFrame {
                var memory: [String: Any] = ["name": "Memory", "icon": "memory", "metric": 1]
                memory["ratio"] = ratio
                return SceneCheckFrame(
                    scene, ["page": "overview", "native": true, "resources": [memory]], size: size,
                    scale: scale)
            }
            let idle = draw(nil)
            let row = idle.hit("metric:1")
            // The entire capacity row, including the meter, opens its metric.
            let bar = CGRect(x: row.minX, y: row.minY + 29, width: row.width, height: 10)
            require(row.contains(bar))
            let left = CGRect(x: bar.minX, y: bar.minY, width: bar.width / 3, height: 10)
            let right = left.offsetBy(dx: bar.width * 2 / 3, dy: 0)
            let empty = draw(0)
            let half = draw(0.5)
            let full = draw(1)
            require(empty.region(bar) == idle.region(bar))
            require(empty.region(left) != half.region(left) && half.region(left) == full.region(left))
            require(empty.region(right) == half.region(right) && full.region(right) != half.region(right))
        }
    }
}
