import AppKit

/// AppKit supplies only the desktop backdrop. The inner view always displays
/// the RGBA scene, including the solid fallback and the collapsed edge tab.
@MainActor
final class OverlayHost: NSView {
    let scene: MiruiView
    private var material: OverlayMaterial?
    private var backdrop: NSView?

    init(frame: NSRect, input: @escaping () -> [String: Any], action: @escaping (String) -> Void) {
        scene = MiruiView(frame: frame, input: input, action: action)
        super.init(frame: frame)
        scene.autoresizingMask = [.width, .height]
        autoresizingMask = [.width, .height]
    }

    required init?(coder: NSCoder) { nil }

    func refresh(material requested: OverlayMaterial) {
        let workspace = NSWorkspace.shared
        let opaque =
            workspace.accessibilityDisplayShouldReduceTransparency
            || workspace.accessibilityDisplayShouldIncreaseContrast
        let next: OverlayMaterial = opaque ? .solid : requested
        if material != next {
            material = next
            if #available(macOS 26, *), let glass = backdrop as? NSGlassEffectView {
                glass.contentView = nil
            }
            scene.removeFromSuperview()
            backdrop?.removeFromSuperview()
            backdrop = nil
            scene.frame = bounds
            if next == .solid {
                addSubview(scene)
            } else if #available(macOS 26, *), next == .glass {
                let glass = NSGlassEffectView(frame: bounds)
                glass.style = .regular
                glass.cornerRadius = 24
                glass.autoresizingMask = [.width, .height]
                glass.contentView = scene
                // Clip the glass halo before AppKit derives the window shadow
                // from its alpha. Otherwise the shadow can trace square corners.
                glass.wantsLayer = true
                glass.layer?.cornerRadius = glass.cornerRadius
                glass.layer?.masksToBounds = true
                backdrop = glass
                addSubview(glass)
            } else {
                let frost = NSVisualEffectView(frame: bounds)
                frost.material = .popover
                frost.blendingMode = .behindWindow
                frost.state = .active
                frost.autoresizingMask = [.width, .height]
                frost.wantsLayer = true
                frost.layer?.cornerRadius = 24
                frost.layer?.masksToBounds = true
                backdrop = frost
                addSubview(frost)
                addSubview(scene)
            }
        }
        scene.refresh()
    }
}
