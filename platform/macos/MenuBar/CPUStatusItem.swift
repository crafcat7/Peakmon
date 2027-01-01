import AppKit
import PeakmonBridge
import PeakmonMetrics

/// The button owns tracking, accessibility and the highlight background.
/// AppKit tints a fixed template. Only mirui's alpha mask changes each second.
private final class StatusMaskView: NSImageView {
    private let cutout = CALayer()

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func install(on button: NSStatusBarButton, size: NSSize, scale: Int) {
        setAccessibilityElement(false)
        frame = NSRect(
            x: button.bounds.midX - size.width / 2, y: button.bounds.midY - size.height / 2,
            width: size.width, height: size.height)
        autoresizingMask = [.minXMargin, .maxXMargin, .minYMargin, .maxYMargin]
        imageScaling = .scaleNone
        wantsLayer = true
        let fill = NSImage(size: size, flipped: false) { rect in
            NSColor.black.setFill()
            rect.fill()
            return true
        }
        fill.isTemplate = true
        image = fill
        button.addSubview(self)
        cutout.frame = bounds
        cutout.contentsScale = CGFloat(scale)
        layer?.mask = cutout
    }

    func isInstalled(on button: NSStatusBarButton) -> Bool {
        superview === button && layer?.mask === cutout
    }

    func present(_ image: MenuBarImage) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        cutout.contents = image.mask
        CATransaction.commit()
    }
}

@MainActor
final class CPUStatusItem: NSObject {
    private var settings: MenuBarSettings { dashboard.menuBar }
    private let scene = MiruiScene()
    private var lastFields: [MenuBarReadout.Field] = []
    private var lastScale = 0
    private var surface: StatusMaskView?
    private var singleScreen = NSScreen.screens.count == 1
    var screensAsleep = false {
        didSet { if oldValue && !screensAsleep { updateButton() } }
    }
    private let item: NSStatusItem
    private let dashboard: DashboardController
    private let defaults: UserDefaults
    private var popCover: PopCoverPanel?
    private var latest: CPUFrame?
    private var timestamp = Date()
    private var lastDetail: String?
    private let openCPU: (CPUFrame?, Date) -> Void

    init(
        item: NSStatusItem, dashboard: DashboardController, defaults: UserDefaults = .standard,
        openCPU: @escaping (CPUFrame?, Date) -> Void
    ) {
        self.item = item
        self.dashboard = dashboard
        self.defaults = defaults
        self.openCPU = openCPU
        super.init()
        item.autosaveName = "Peakmon2.CPU"
        guard let button = item.button else { return }
        button.target = self
        button.action = #selector(clicked(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.image = nil
        button.title = ""
        button.imagePosition = .imageOnly
        settings.changed = { [weak self] in self?.configureButton() }
        configureButton()
    }

    func selectMetric(_ kind: MetricKind) {
        if let segment = MenuBarSegment.number(for: kind) { settings.set([segment]) }
    }

    func displaysChanged(count: Int) {
        singleScreen = count == 1
        lastFields = []
        updateButton()
    }

    func updateLanguage() {
        configureButton()
        popCover?.update(latest, timestamp: timestamp)
    }

    private func configureButton() {
        item.button?.setAccessibilityHelp(dashboard.localized("Open quick view"))
        item.button?.setAccessibilityLabel("Peakmon")
        lastFields = []
        lastDetail = nil
        updateButton()
    }

    @objc private func clicked(_ sender: NSStatusBarButton) {
        if let event = NSApp.currentEvent,
            event.type == .rightMouseUp || event.modifierFlags.contains(.control)
        {
            showPopCover(layout: .menu)
        } else if popCover?.isVisible == true {
            popCover?.dismiss()
        } else {
            showPopCover()
        }
    }

    func showPopCover(layout: PopCoverLayout? = nil) {
        guard let button = item.button else { return }
        let panel = popCover ?? PopCoverPanel(dashboard: dashboard, defaults: defaults, openCPU: openCPU)
        popCover = panel
        panel.present(from: button, frame: latest, timestamp: timestamp, layout: layout)
    }

    func display(_ frame: CPUFrame?, timestamp: Date) {
        if frame == nil { popCover?.dismiss() }
        latest = frame
        self.timestamp = timestamp
        popCover?.update(frame, timestamp: timestamp)
        updateButton()
    }

    private func updateButton() {
        guard let button = item.button else { return }
        let readout = MenuBarReadout(
            settings.segments, frame: latest, sample: dashboard.sample, language: dashboard.language)
        let scale = (button.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2) > 1 ? 2 : 1
        // Only a system-wide display sleep is conclusive. Other displays can
        // still show a replica when the button's own window is occluded.
        if !screensAsleep,
            scale != lastScale || surface?.isInstalled(on: button) == false
                || !readout.fields.elementsEqual(lastFields, by: { $0.value == $1.value }),
            let image = readout.render(using: scene, scale: scale)
        {
            let resetWidth = lastFields.isEmpty || scale != lastScale
            present(image, on: button, resetWidth: resetWidth)
            lastFields = readout.fields
            lastScale = scale
        }
        let details = readout.details
        let value = details.joined(separator: "\n")
        if lastDetail != value {
            button.toolTip = "Peakmon\n" + value
            button.setAccessibilityValue(value)
            lastDetail = value
        }
    }

    private func present(_ image: MenuBarImage, on button: NSStatusBarButton, resetWidth: Bool) {
        let measure = resetWidth || button.image?.size != image.size
        if measure {
            surface?.removeFromSuperview()
            surface = nil
            // Preserve the native insets and intrinsic size even when AppKit
            // lays out the button again. The live mask supplies all the ink.
            if singleScreen {
                let spacer = NSImage(size: image.size, flipped: false) { _ in true }
                spacer.isTemplate = true
                button.image = spacer
            } else {
                button.image = image.template
            }
            let width = ceil(button.intrinsicContentSize.width)
            if resetWidth || width > item.length {
                item.length = width
                dashboard.menuBarWidth = item.length
            }
            // Other screens can show AppKit snapshots, not this live layer.
            guard singleScreen else { return }
            let view = StatusMaskView()
            view.install(on: button, size: image.size, scale: image.scale)
            surface = view
        }
        if let surface, surface.isInstalled(on: button) {
            surface.present(image)
            return
        }
        surface?.removeFromSuperview()
        surface = nil
        button.image = image.template
    }

    func remove() {
        popCover?.dismiss()
        NSStatusBar.system.removeStatusItem(item)
    }
}

extension Optional where Wrapped == CPUFrame {
    func displayValue(in language: AppLanguage) -> String {
        switch self?.state {
        case .ready: self?.popCover ?? "—"
        case .warmingUp, nil: language.localized("Measuring…")
        case .stale: language.localized("Reading expired")
        case .unavailable: language.localized("Unavailable")
        }
    }
}
