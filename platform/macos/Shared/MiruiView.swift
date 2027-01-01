import AppKit
import PeakmonBridge

/// A window surface, not a second layout engine. AppKit supplies only presentation,
/// accessibility, native input and the material exposed by the navigation cutout.
@MainActor
final class MiruiView: NSView, @MainActor NSTextInputClient {
    let scene = MiruiScene()
    private let input: () -> [String: Any]
    private let action: (String) -> Void
    var drag: ((NSEvent) -> Void)?
    private var dragging = false
    private var pressed: String?
    private var tracking: NSTrackingArea?
    private let image = NSView()
    private var frost: NSVisualEffectView?
    private var marked = ""
    private var pointer: CGPoint?
    private var lastSize = CGSize.zero
    private var animation: Task<Void, Never>?
    private var pending = false
    private var hasSnapshot = false
    private var scroll = 0.0

    init(frame: NSRect, input: @escaping () -> [String: Any], action: @escaping (String) -> Void) {
        self.input = input
        self.action = action
        super.init(frame: frame)
        wantsLayer = true
        image.wantsLayer = true
        image.layer?.contentsGravity = .resize
        addSubview(image)
        setAccessibilityElement(false)
        setAccessibilityRole(.group)
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard !isHidden, frame.contains(point) else { return nil }
        return self
    }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            animation?.cancel()
            animation = nil
        } else {
            needsLayout = true
        }
    }
    override func layout() {
        super.layout()
        image.frame = bounds
        if bounds.size != lastSize { render(reload: !hasSnapshot) }
    }
    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        if window != nil { render(reload: !hasSnapshot) }
    }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        if window != nil { refresh() }
    }
    func refresh() { render(reload: true) }
    private func render(reload: Bool) {
        guard !bounds.isEmpty else { return }
        let scale = (window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 1) > 1 ? 2 : 1
        guard let layer = image.layer,
            scene.present(to: layer, input: reload ? input() : nil, size: bounds.size, scale: scale)
        else { return }
        hasSnapshot = true
        lastSize = bounds.size
        if !scene.material.isEmpty {
            if frost == nil {
                let effect = NSVisualEffectView()
                effect.blendingMode = .behindWindow
                effect.material = .popover
                effect.state = .active
                effect.wantsLayer = true
                effect.layer?.cornerRadius = 22
                effect.layer?.masksToBounds = true
                addSubview(effect, positioned: .below, relativeTo: image)
                frost = effect
            }
            if frost?.frame != scene.material { frost?.frame = scene.material }
        }
        if let frost, frost.isHidden != scene.material.isEmpty { frost.isHidden = scene.material.isEmpty }
        if scene.animating && animation == nil {
            animation = Task { @MainActor [weak self] in
                while self?.scene.animating == true && self?.window?.isVisible == true {
                    do { try await Task.sleep(for: .milliseconds(16)) } catch { return }
                    self?.render(reload: false)
                }
                self?.animation = nil
            }
        }
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(
            rect: .zero,
            options: [
                .activeAlways, .inVisibleRect,
                .mouseMoved, .mouseEnteredAndExited,
            ], owner: self)
        addTrackingArea(area)
        tracking = area
    }

    func handle(_ kind: String, x: Int = 0, y: Int = 0, text: String = "") {
        let cmd = scene.event(kind, x: x, y: y, text: text)
        if !cmd.isEmpty { action(cmd) }
        if kind == "hover" || kind == "scroll" {
            guard !pending else { return }
            pending = true
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(16))
                self?.pending = false
                if self?.window?.isVisible == true { self?.render(reload: false) }
            }
        } else {
            render(reload: !cmd.isEmpty || !hasSnapshot)
        }
    }
    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        pressed = scene.hits.last(where: { $0.rect.contains(p) })?.action
        dragging = pressed == "drag" && drag != nil
        if dragging {
            drag?(event)
            return
        }
        if pressed == nil && p.y < 50 && !scene.material.isEmpty {
            window?.performDrag(with: event)
            return
        }
        window?.makeFirstResponder(self)
    }
    override func mouseDragged(with event: NSEvent) {
        if dragging { drag?(event) }
    }
    override func mouseUp(with event: NSEvent) {
        defer {
            dragging = false
            pressed = nil
        }
        if dragging {
            drag?(event)
            return
        }
        let p = convert(event.locationInWindow, from: nil)
        guard pressed == scene.hits.last(where: { $0.rect.contains(p) })?.action else { return }
        handle("click", x: Int(p.x), y: Int(p.y))
    }
    override func mouseEntered(with event: NSEvent) { mouseMoved(with: event) }
    override func mouseMoved(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        if pointer != p {
            pointer = p
            handle("hover", x: Int(p.x), y: Int(p.y))
        }
    }
    override func mouseExited(with event: NSEvent) {
        pointer = nil
        handle("leave")
    }
    override func scrollWheel(with event: NSEvent) {
        scroll -= event.scrollingDeltaY / (event.hasPreciseScrollingDeltas ? 26 : 1)
        if abs(scroll) >= 1 {
            let steps = Int(scroll)
            scroll -= CGFloat(steps)
            handle("scroll", y: steps)
        }
    }
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.contains(.command) {
            switch event.charactersIgnoringModifiers {
            case "f" where scene.hits.contains(where: { $0.action == "search" }):
                window?.makeFirstResponder(self)
                if let hit = scene.hits.first(where: { $0.action == "search" }) {
                    handle("click", x: Int(hit.rect.midX), y: Int(hit.rect.midY))
                    handle("key", text: "SelectAll")
                }
            case "a" where scene.searching: handle("key", text: "SelectAll")
            case "v" where scene.searching:
                insertText(NSPasteboard.general.string(forType: .string) ?? "", replacementRange: NSRange())
            case "c" where scene.searching:
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(scene.query, forType: .string)
            default: return super.performKeyEquivalent(with: event)
            }
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
    override func keyDown(with event: NSEvent) {
        if hasMarkedText(), inputContext?.handleEvent(event) == true { return }
        let key: String
        switch event.keyCode {
        case 53: key = "Escape"
        case 36, 76: key = "Enter"
        case 48: key = event.modifierFlags.contains(.shift) ? "ShiftTab" : "Tab"
        case 126: key = "ArrowUp"
        case 125: key = "ArrowDown"
        case 51: key = "Backspace"
        case 117: key = "Delete"
        case 123: key = "ArrowLeft"
        case 124: key = "ArrowRight"
        case 115: key = "Home"
        case 119: key = "End"
        case 49 where !scene.searching: key = "Enter"
        default:
            if scene.searching { interpretKeyEvents([event]) } else { super.keyDown(with: event) }
            return
        }
        handle("key", text: key)
    }
    override func cancelOperation(_ sender: Any?) { handle("key", text: "Escape") }
    private func plain(_ value: Any) -> String {
        (value as? NSAttributedString)?.string ?? (value as? String ?? "")
    }
    func insertText(_ string: Any, replacementRange: NSRange) {
        marked = ""
        handle("input", text: plain(string))
    }
    func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
        marked = plain(string)
        handle("marked", text: marked)
    }
    func unmarkText() {
        marked = ""
        handle("marked")
    }
    func hasMarkedText() -> Bool { !marked.isEmpty }
    func markedRange() -> NSRange {
        NSRange(location: marked.isEmpty ? NSNotFound : scene.selection.location, length: marked.utf16.count)
    }
    func selectedRange() -> NSRange { scene.selection }
    func validAttributesForMarkedText() -> [NSAttributedString.Key] { [] }
    func attributedSubstring(forProposedRange range: NSRange, actualRange: NSRangePointer?)
        -> NSAttributedString?
    {
        let text = NSAttributedString(string: scene.query + marked)
        guard range.location != NSNotFound, NSMaxRange(range) <= text.length else { return nil }
        actualRange?.pointee = range
        return text.attributedSubstring(from: range)
    }
    func characterIndex(for point: NSPoint) -> Int { scene.query.utf16.count }
    func firstRect(forCharacterRange range: NSRange, actualRange: NSRangePointer?) -> NSRect {
        guard let window, let field = scene.hits.first(where: { $0.action == "search" }) else { return .zero }
        return window.convertToScreen(convert(field.rect, to: nil))
    }
    override func accessibilityChildren() -> [Any]? {
        guard let window else { return [] }
        let targets = scene.hits
        let text = scene.readouts.filter { item in
            !targets.contains {
                ($0.label == item.label || $0.action == "search") && $0.rect.intersects(item.rect)
            }
        }
        return (targets + text).map { hit in
            let element = SceneElement()
            element.setAccessibilityParent(self)
            element.setAccessibilityFrame(window.convertToScreen(convert(hit.rect, to: nil)))
            if hit.action.isEmpty {
                element.setAccessibilityRole(.staticText)
                element.setAccessibilityValue(hit.label)
                return element
            }
            element.setAccessibilityRole(hit.action == "search" ? .textField : .button)
            element.setAccessibilityLabel(hit.label)
            if hit.action == "search" { element.setAccessibilityValue(scene.query) }
            element.press = { [weak self] in
                self?.window?.makeFirstResponder(self)
                self?.handle("click", x: Int(hit.rect.midX), y: Int(hit.rect.midY))
            }
            return element
        }
    }
}

private final class SceneElement: NSAccessibilityElement {
    var press: (() -> Void)?
    override func accessibilityPerformPress() -> Bool {
        guard let press else { return false }
        press()
        return true
    }
}
