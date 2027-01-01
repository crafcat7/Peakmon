import CoreGraphics
import PeakmonBridge

extension PopCoverCheck {
    static func checkFloatingRendering() {
        for horizontal in [true, false] {
            let size = horizontal ? CGSize(width: 338, height: 54) : CGSize(width: 60, height: 266)
            for scale in [1, 2] {
                let scene = MiruiScene()
                for resources in [false, true] {
                    var input: [String: Any] = [
                        "page": horizontal ? "bar" : "narrow", "native": true, "solid": true,
                        "barReadings": resources ? "resources" : "activity",
                        "cpu": 79.4, "gpu": 0, "memoryPercent": 100, "power": 65.7, "download": "7.8 MB/s",
                    ]
                    let frame = SceneCheckFrame(scene, input, size: size, scale: scale)
                    require(frame.click("pin", in: scene) == "pin")
                    require(frame.click("close", in: scene) == "close")
                    let fields = resources ? ["cpu", "memory", "network"] : ["cpu", "gpu", "power"]
                    for key in fields {
                        let r = frame.hit("metric:" + key)
                        let icon =
                            horizontal
                            ? CGRect(x: r.minX + 7, y: r.midY - 8, width: 16, height: 16)
                            : CGRect(x: r.midX - 8, y: r.minY + 9, width: 16, height: 16)
                        let value =
                            horizontal
                            ? CGRect(x: r.minX + 31, y: r.minY, width: r.width - 31, height: r.height)
                            : CGRect(x: r.minX, y: r.minY + 30, width: r.width, height: 20)
                        require(frame.hasInk(icon) && frame.hasInk(value))
                        // Even long power and transfer rates must clear the next icon.
                        let gutter =
                            horizontal
                            ? CGRect(x: r.maxX - 7, y: r.minY, width: 7, height: r.height)
                            : CGRect(x: r.minX, y: r.maxY - 6, width: r.width, height: 6)
                        require(!frame.hasInk(gutter))
                        if !horizontal {
                            // Center the number and unit together under the icon.
                            let columns = (Int(value.minX)..<Int(value.maxX)).filter { x in
                                frame.hasInk(
                                    CGRect(x: CGFloat(x), y: value.minY, width: 1, height: value.height))
                            }
                            if let first = columns.first, let last = columns.last {
                                require(abs(CGFloat(first + last + 1) / 2 - r.midX) <= 2)
                            }
                        }
                        var missing = input
                        missing[key == "network" ? "download" : (key == "memory" ? "memoryPercent" : key)] =
                            nil
                        let placeholder = SceneCheckFrame(scene, missing, size: size, scale: scale)
                        require(frame.region(value) != placeholder.region(value))
                        require(placeholder.click("metric:" + key, in: scene) == "metric:" + key)
                    }
                    input["dark"] = true
                    let dark = SceneCheckFrame(scene, input, size: size, scale: scale)
                    require(dark.bytes != frame.bytes)
                    input["tucked"] = true
                    let tucked = SceneCheckFrame(scene, input, size: size, scale: scale)
                    require(tucked.click("reveal", in: scene) == "reveal" && scene.hits.count == 1)
                }
            }
        }
        print("mirui floating bar with five readings, rotation, missing data, pin and reveal passed")
    }
}
