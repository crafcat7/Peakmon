import CoreGraphics
import PeakmonBridge

extension PopCoverCheck {
    static func checkMetricRows() {
        for scale in [1, 2] {
            for compact in [false, true] {
                let scene = MiruiScene()
                let size = compact ? PopCoverLayout.standard.size : CGSize(width: 1000, height: 720)
                let input: [String: Any] = [
                    "page": compact ? "quick" : "overview", "native": true, "solid": true, "zh": true,
                    "activityMetrics": [0, 1, 2], "cpu": 82.7, "gpu": 42.5, "power": 31.2,
                ]
                let first = SceneCheckFrame(scene, input, size: size, scale: scale)
                for (index, key) in ["cpu", "gpu", "power"].enumerated() {
                    let action = "metric:" + (compact ? key : String(index))
                    let row = first.hit(action)
                    require(first.click(action, in: scene) == action)
                    let icon =
                        compact
                        ? CGRect(x: row.minX + 13, y: row.midY - 8, width: 16, height: 16)
                        : CGRect(x: row.minX, y: row.midY - 24, width: 16, height: 16)
                    let value =
                        compact
                        ? CGRect(x: row.maxX - 77, y: row.minY, width: 72, height: row.height)
                        : CGRect(x: row.minX, y: row.midY - 5, width: row.width, height: 34)
                    require(first.hasInk(icon) && first.hasInk(value))
                    var state = input
                    state[key] = nil
                    let missing = SceneCheckFrame(scene, state, size: size, scale: scale)
                    state[key] = 0
                    let zero = SceneCheckFrame(scene, state, size: size, scale: scale)
                    require(first.region(value) != missing.region(value))
                    require(zero.region(value) != missing.region(value))
                    require(zero.region(icon) == first.region(icon))
                }
            }
        }
    }
}
