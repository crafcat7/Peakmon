import AppKit
import IOSurface
import PeakmonBridge

extension PopCoverCheck {
    static func checkPresentation() {
        let layer = CALayer()
        let scene = MiruiScene()
        let size = PopCoverLayout.standard.size
        func present(_ n: Int, scale: Int = 2) {
            let input: [String: Any] = [
                "page": "quick", "native": true, "quick": "standard", "cpu": n, "dark": n >= 3,
            ]
            require(scene.present(to: layer, input: input, size: size, scale: scale))
            require(layer.contentsScale == CGFloat(scale))
        }
        func target() -> IOSurface {
            guard let s = layer.contents as? IOSurface else { fatalError("Missing IOSurface") }
            return s
        }
        present(1)
        let first = target()
        require(first.width == Int(size.width) * 2)
        require(first.pixelFormat == 0x4247_5241)
        let original = Data(bytes: first.baseAddress, count: first.allocationSize)
        IOSurfaceIncrementUseCount(first)
        present(2)
        let second = target()
        require(second !== first)
        IOSurfaceIncrementUseCount(second)
        present(3)
        require(target() !== first && target() !== second)
        // Two held slots and the currently displayed slot require a snapshot.
        present(4)
        require(layer.contents.map { CFGetTypeID($0 as CFTypeRef) == CGImage.typeID } == true)
        require(Data(bytes: first.baseAddress, count: first.allocationSize) == original)
        IOSurfaceDecrementUseCount(first)
        IOSurfaceDecrementUseCount(second)
        present(5)
        require(target() === first)
        present(6, scale: 1)
        require(target().width == Int(size.width))
        print("mirui presentation, held buffers, snapshot fallback, reuse and scale change passed")
    }
}
