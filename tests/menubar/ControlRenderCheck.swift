import CoreGraphics
import Foundation
import PeakmonBridge

/// Inspect the bytes presented to AppKit. Coordinates always come from the
/// same rendered frame as the pixels, including after resizing or changing tabs.
@MainActor
struct SceneCheckFrame {
    let image: CGImage
    let bytes: Data
    private let hits: [MiruiHit]
    private let scale: Int

    init(_ scene: MiruiScene, _ input: [String: Any]?, size: CGSize, scale: Int, line: UInt = #line) {
        guard let image = scene.render(input: input, size: size, scale: scale),
            let bytes = image.dataProvider?.data as Data?
        else { fatalError("Missing mirui frame at line \(line)") }
        self.image = image
        self.bytes = bytes
        hits = scene.hits
        self.scale = scale
        PopCoverCheck.require(
            image.width == Int(size.width) * scale && image.height == Int(size.height) * scale, line: line)
        PopCoverCheck.require(bytes.count == image.width * image.height * 4, line: line)
    }

    func hit(_ action: String, line: UInt = #line) -> CGRect {
        guard let hit = hits.first(where: { $0.action == action }) else {
            fatalError("No hit target for \(action) at line \(line)")
        }
        return hit.rect
    }

    func click(_ action: String, in scene: MiruiScene) -> String {
        let rect = hit(action)
        return scene.event("click", x: Int(rect.midX), y: Int(rect.midY))
    }

    func region(_ rect: CGRect) -> Data {
        let x = Int(rect.minX) * scale
        let y = Int(rect.minY) * scale
        let w = Int(rect.width) * scale
        let h = Int(rect.height) * scale
        precondition(x >= 0 && y >= 0 && w > 0 && h > 0 && x + w <= image.width && y + h <= image.height)
        var result = Data(capacity: w * h * 4)
        for row in y..<(y + h) {
            let i = (row * image.width + x) * 4
            result.append(bytes[i..<(i + 4 * w)])
        }
        return result
    }

    func hasInk(_ rect: CGRect) -> Bool {
        let data = region(rect)
        return stride(from: 0, to: data.count, by: 4).contains { i in
            data[i + 3] > 100 && data[i] < 190 && data[i + 1] < 190 && data[i + 2] < 190
        }
    }
}

extension PopCoverCheck {
    static func checkControlRendering() {
        let size = CGSize(width: 980, height: 706)
        for scale in [1, 2] {
            let scene = MiruiScene()
            var input: [String: Any] = [
                "native": true, "zh": true, "page": "overview", "reduceMotion": true,
                "theme": "Long imported theme name", "appearance": "system", "material": "glass",
            ]
            let first = SceneCheckFrame(scene, input, size: size, scale: scale)
            let history = first.hit("page:history")
            require(first.hasInk(CGRect(x: history.minX + 8, y: history.minY + 6, width: 18, height: 22)))
            require(first.hasInk(CGRect(x: history.minX + 32, y: history.minY + 6, width: 30, height: 22)))
            require(first.click("page:history", in: scene) == "page:history")
            input["page"] = "history"
            let selected = SceneCheckFrame(scene, input, size: size, scale: scale)
            require(first.region(history) != selected.region(history))
            require(selected.bytes == SceneCheckFrame(scene, nil, size: size, scale: scale).bytes)
            input["zh"] = false
            let english = SceneCheckFrame(scene, input, size: size, scale: scale)
            require(english.hit("page:history").width > history.width)
            input["dark"] = true
            let dark = SceneCheckFrame(scene, input, size: size, scale: scale)
            require(english.region(english.hit("page:history")) != dark.region(dark.hit("page:history")))
            input["page"] = "settings"
            let settings = SceneCheckFrame(scene, input, size: size, scale: scale)
            require(settings.click("floating", in: scene) == "floating")
            input["floating"] = true
            let on = SceneCheckFrame(scene, input, size: size, scale: scale)
            let toggle = settings.hit("floating")
            require(settings.region(toggle) != on.region(toggle))
            require(on.click("appearance:light", in: scene) == "appearance:light")
            require(on.click("overlay:themes", in: scene).isEmpty)
            _ = SceneCheckFrame(scene, nil, size: size, scale: scale)
            require(
                scene.hits.contains { $0.action == "import" }
                    && !scene.hits.contains { $0.action == "page:history" })
            require(scene.render(input: input, size: size, scale: 3) == nil)
            require(scene.render(input: input, size: .zero, scale: scale) == nil)
            require((first.image.dataProvider?.data as Data?) == first.bytes)
        }
        print("mirui controls, modal hit testing, labels, glyphs, themes and retained pixels passed")
    }
}
