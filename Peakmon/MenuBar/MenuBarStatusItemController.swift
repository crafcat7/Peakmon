//
//  MenuBarStatusItemController.swift
//  Peakmon
//

import AppKit
import Combine
import PeakmonCore
import PeakmonUI
import SwiftUI

@MainActor
final class MenuBarStatusItemController: NSObject, NSPopoverDelegate {
    private let statusItem: NSStatusItem
    private let popover: NSPopover
    private let store: MetricsStore
    private let historyIssuesStore: HistoryIssuesStore
    private let runtime: MetricsRuntime
    private let onShowDashboard: () -> Void
    private struct WatchedDefaultsSnapshot: Equatable {
        let menuBarEnabled: Bool
        let popoverEnabled: Bool
        let languageRawValue: String
        let themeRawValue: String
        let useThemePalette: Bool
        let segmentsRawValue: String
        let slotHexes: [String]
    }

    private var cache = MenuBarLabelCache()
    private var menuBarEnabled = true
    private var popoverEnabled = true
    private var lastDefaultsSnapshot: WatchedDefaultsSnapshot?
    nonisolated(unsafe) private var updateTimer: Timer?
    nonisolated(unsafe) private var defaultsObserver: NSObjectProtocol?
    private var foregroundCancellable: AnyCancellable?
    private weak var observedStatusWindow: NSWindow?
    private var appearanceObservation: NSKeyValueObservation?

    init(
        store: MetricsStore,
        processesStore: ProcessesStore,
        historyIssuesStore: HistoryIssuesStore,
        runtime: MetricsRuntime,
        onShowDashboard: @escaping () -> Void,
        onShowHistory: @escaping (HistoryAnomalyEvent?) -> Void,
    ) {
        self.store = store
        self.historyIssuesStore = historyIssuesStore
        self.runtime = runtime
        self.onShowDashboard = onShowDashboard
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        popover = NSPopover()
        popover.behavior = .transient
        popover.animates = false
        popover.contentSize = CGSize(width: DashboardView.popoverWidth, height: DashboardView.popoverHeight)

        super.init()

        popover.delegate = self
        popover.contentViewController = NSHostingController(rootView:
            CardSettingsScope { [weak self] in
                DashboardView { [weak self] event in
                    self?.popover.performClose(nil)
                    onShowHistory(event)
                }
                .environment(store)
                .environment(processesStore)
                .environment(historyIssuesStore)
                .environment(runtime)
            }
        )
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(togglePopover(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.imagePosition = .imageOnly
            button.imageScaling = .scaleProportionallyDown
            button.toolTip = AppLanguage.current.localizedString(for: "Peakmon")
            button.setAccessibilityLabel(AppLanguage.current.localizedString(for: "Peakmon"))
        }
    }

    deinit {
        updateTimer?.invalidate()
        if let defaultsObserver {
            NotificationCenter.default.removeObserver(defaultsObserver)
        }
    }

    func start() {
        lastDefaultsSnapshot = currentDefaultsSnapshot()
        refreshSurfacePreferences()

        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.renderStatusItem()
            }
        }
        updateTimer = timer
        RunLoop.main.add(timer, forMode: .common)

        defaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: nil,
            queue: .main,
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleUserDefaultsDidChange()
            }
        }

        foregroundCancellable = StatusBarForeground.shared.$generation.dropFirst().sink { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.renderStatusItem(force: true)
            }
        }

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(statusWindowVisibilityChanged(_:)),
            name: NSWindow.didChangeOcclusionStateNotification,
            object: nil
        )
        renderStatusItem(force: true)
    }

    @objc
    private func statusWindowVisibilityChanged(_ notification: Notification) {
        guard let window = notification.object as? NSWindow,
              window === statusItem.button?.window, window.occlusionState.contains(.visible)
        else { return }
        renderStatusItem()
    }

    @objc
    private func togglePopover(_ sender: NSStatusBarButton) {
        guard menuBarEnabled else { return }
        guard popoverEnabled else {
            onShowDashboard()
            return
        }

        if popover.isShown {
            popover.performClose(sender)
        } else {
            popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    func togglePopoverFromHotKey() {
        guard menuBarEnabled, popoverEnabled else { return }
        guard let button = statusItem.button else { return }
        togglePopover(button)
    }

    func popoverWillShow(_ notification: Notification) {
        // DashboardView's visibility probe flips this after the
        // window is actually visible. Doing it here turns collectors
        // on during NSPopover.show and makes the open feel sticky.
    }

    func popoverDidClose(_ notification: Notification) {
        runtime.popoverVisible = false
        runtime.popoverNeedsProcesses = false
    }

    private func handleUserDefaultsDidChange() {
        let snapshot = currentDefaultsSnapshot()
        guard snapshot != lastDefaultsSnapshot else { return }
        lastDefaultsSnapshot = snapshot
        refreshSurfacePreferences()
        renderStatusItem(force: true)
    }

    private func currentDefaultsSnapshot() -> WatchedDefaultsSnapshot {
        let defaults = UserDefaults.standard
        let slots: [CardTintSlot] = [.cpu, .memory, .disk, .network, .gpu, .power]
        return WatchedDefaultsSnapshot(
            menuBarEnabled: AppSurfacePreferences.menuBarEnabled,
            popoverEnabled: AppSurfacePreferences.popoverEnabled,
            languageRawValue: AppLanguage.current.rawValue,
            themeRawValue: defaults.string(forKey: PeakmonTheme.storageKey) ?? PeakmonTheme.default.rawValue,
            useThemePalette: useThemePaletteEnabled(),
            segmentsRawValue: defaults.string(forKey: MenuBarComposition.storageKey) ?? "",
            slotHexes: slots.map { defaults.string(forKey: $0.storageKey) ?? $0.defaultHex },
        )
    }

    private func refreshSurfacePreferences() {
        menuBarEnabled = AppSurfacePreferences.menuBarEnabled
        popoverEnabled = AppSurfacePreferences.popoverEnabled
        statusItem.isVisible = menuBarEnabled
        if let button = statusItem.button {
            let appName = AppLanguage.current.localizedString(for: "Peakmon")
            button.toolTip = appName
            button.setAccessibilityLabel(appName)
        }

        guard menuBarEnabled, popoverEnabled else {
            if popover.isShown {
                popover.performClose(nil)
            }
            runtime.popoverVisible = false
            runtime.popoverNeedsProcesses = false
            if !menuBarEnabled {
                observeStatusWindow(nil)
                runtime.updateMenuBarSegments([])
            }
            return
        }
    }

    private func observeStatusWindow(_ window: NSWindow?) {
        if let window, window === observedStatusWindow {
            return
        }
        appearanceObservation = nil
        observedStatusWindow = nil

        // AppKit can move the button to a new window with a provisional appearance.
        guard let window, window.occlusionState.contains(.visible) else { return }
        observedStatusWindow = window
        appearanceObservation = window.observe(\.effectiveAppearance) { [weak self] _, _ in
            Task { @MainActor [weak self] in
                self?.renderStatusItem()
            }
        }
    }

    private func renderStatusItem(force: Bool = false) {
        guard menuBarEnabled, let button = statusItem.button else { return }

        let items = menuBarSegments()
        runtime.updateMenuBarSegments(items)

        // Let AppKit tint the first image until the window has joined the menu bar.
        observeStatusWindow(button.window)
        let useTemplate = observedStatusWindow == nil
        let palette = StatusBarForeground.shared.palette(statusButton: useTemplate ? nil : button)
        let theme = currentTheme()
        let tints = menuBarTints(theme: theme, usesLightText: palette.usesLightText)
        let signature = MenuBarLabelSignature.make(
            store: store,
            items: items,
            tints: tints,
            historyIssuesStore: historyIssuesStore,
            usesLightText: palette.usesLightText,
            appearanceGeneration: palette.generation,
            themeRawValue: theme.rawValue,
        )

        let image = cache.image(for: signature, force: force || button.image?.isTemplate != useTemplate) {
            Self.renderImage(
                store: store,
                items: items,
                tints: tints,
                historyIssuesStore: historyIssuesStore,
                palette: palette,
                theme: theme,
            )
        }

        guard let image else {
            button.image = nil
            button.title = "Peakmon"
            statusItem.length = NSStatusItem.variableLength
            return
        }

        guard button.image !== image else { return }
        image.isTemplate = useTemplate
        button.title = ""
        button.image = image
        button.imagePosition = .imageOnly
        statusItem.length = NSStatusItem.variableLength
    }

    private func currentTheme() -> PeakmonTheme {
        let raw = UserDefaults.standard.string(forKey: PeakmonTheme.storageKey) ?? PeakmonTheme.default.rawValue
        return PeakmonTheme(rawValue: raw) ?? .default
    }

    private func useThemePaletteEnabled() -> Bool {
        if UserDefaults.standard.object(forKey: PeakmonTheme.useThemePaletteKey) == nil {
            return true
        }
        return UserDefaults.standard.bool(forKey: PeakmonTheme.useThemePaletteKey)
    }

    private func menuBarSegments() -> [MenuBarSegment] {
        let raw = UserDefaults.standard.string(forKey: MenuBarComposition.storageKey)
            ?? MenuBarComposition.encode(MenuBarComposition.defaultSegments)
        return MenuBarComposition.decode(raw)
    }

    private func menuBarTints(theme: PeakmonTheme, usesLightText: Bool) -> [CardTintSlot: Color] {
        let scheme: ColorScheme = usesLightText ? .dark : .light
        let applyPalette = useThemePaletteEnabled() && theme != .liquidGlass
        let slots: [CardTintSlot] = [.cpu, .memory, .disk, .network, .gpu, .power]
        return Dictionary(uniqueKeysWithValues: slots.map { slot in
            let fallback = tint(for: slot)
            let resolved = applyPalette
                ? theme.slotColor(for: slot.rawValue, fallback: fallback, colorScheme: scheme)
                : fallback
            return (slot, resolved)
        })
    }

    private func tint(for slot: CardTintSlot) -> Color {
        let hex = UserDefaults.standard.string(forKey: slot.storageKey) ?? slot.defaultHex
        return Color(hex: hex) ?? slot.defaultColor
    }

    private static func renderImage(
        store: MetricsStore,
        items: [MenuBarSegment],
        tints: [CardTintSlot: Color],
        historyIssuesStore: HistoryIssuesStore,
        palette: StatusBarPalette,
        theme: PeakmonTheme,
    ) -> NSImage? {
        guard !items.isEmpty else { return nil }

        let composed = HStack(spacing: 6) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, segment in
                if index > 0 {
                    Rectangle()
                        .fill(palette.divider)
                        .frame(width: theme.isPixelArt ? 1.0 : 0.5, height: 16)
                }
                MenuBarSegmentBlock(
                    segment: segment,
                    store: store,
                    tints: tints,
                    historyIssuesStore: historyIssuesStore,
                )
            }
        }
        .font(theme.isPixelArt
              ? .system(size: 11, weight: .bold, design: .monospaced).monospacedDigit()
              : .system(size: 11, weight: .medium).monospacedDigit())
        .foregroundStyle(palette.foreground)
        .frame(height: 22)
        .fixedSize()
        .environment(\.peakmonTheme, theme)
        .environment(\.locale, AppLanguage.current.locale)

        let renderer = ImageRenderer(content: composed)
        renderer.scale = NSScreen.main?.backingScaleFactor ?? 2
        let image = renderer.nsImage
        image?.isTemplate = false
        return image
    }
}
