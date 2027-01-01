import CoreGraphics
import PeakmonBridge

extension PopCoverCheck {
    static func checkShellLayout() {
        for size in [
            CGSize(width: 790, height: 558), CGSize(width: 980, height: 706),
            CGSize(width: 1050, height: 740), CGSize(width: 1920, height: 1080),
        ] {
            for chinese in [false, true] {
                let l = MiruiLayout(size: size, chinese: chinese)
                let window = CGRect(origin: .zero, size: size)
                require(window.contains(l.content) && window.contains(l.navigation))
                require(abs(l.navigation.midX - size.width / 2) <= 0.5)
                require(l.navigation.maxY < l.headerHeight && l.headerHeight < l.content.minY)
                require(l.tabs.count == 3 && l.tabs.allSatisfy { l.navigation.contains($0) })
                require(zip(l.tabs, l.tabs.dropFirst()).allSatisfy { $0.maxX + 1 == $1.minX })
                require(l.activity.maxX + 2 * l.gutter + 1 == l.resources.minX)
                require(l.processes.height > 100)
                require(l.resources.maxY < l.processes.minY && l.processes.maxY == l.content.maxY)
                require(l.sidebar.maxX + 2 * l.gutter + 1 == l.detail.minX)
                require(l.detail.maxX == l.content.maxX)
                let scene = MiruiScene()
                let frame = SceneCheckFrame(
                    scene, ["page": "overview", "zh": chinese, "native": true], size: size, scale: 1)
                require(scene.material == l.navigation)
                require(scene.hits.allSatisfy { window.contains($0.rect) })
                for (i, action) in ["page:overview", "page:history", "page:settings"].enumerated() {
                    require(frame.hit(action) == l.tabs[i])
                    require(frame.click(action, in: scene) == action)
                }
                require(!scene.hits.contains { $0.action.hasPrefix("minutes:") })
                require(scene.readouts.contains { $0.label == "23:55:00" })
                require(l.processes.contains(frame.hit("search")))
                require(scene.event("click", x: Int(l.tabs[0].maxX), y: Int(l.tabs[0].midY)).isEmpty)
            }
        }
        print(
            "mirui shell: navigation, overview, history and hit bounds at four sizes in both locales passed")
    }
}
