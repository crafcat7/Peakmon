//
//  MainWindowVisibility.swift
//  Peakmon
//
//  Tracks whether the unified `Window("main")` scene is doing
//  useful work (visible, on-screen, not minimised, key or at least
//  not occluded). `DashboardSurface` reads this and stops rebuilding
//  its SwiftUI subtree when the window is hidden — the single
//  largest CPU win on long sessions.
//
//  The menu-bar entry and popover keep ticking (they paint a few
//  glyphs), but the Dashboard's ~8 sparklines + process table +
//  gradients would otherwise re-render every second behind another
//  app, costing ~17% of an M-class core. When inactive, the surface
//  swaps in a `Color.clear` placeholder so store updates trigger no
//  body re-eval; becoming visible rebuilds from the current (still
//  fresh) store state.
//

import AppKit
import SwiftUI

/// Observable wrapper around the AppKit notifications that signal
/// whether the main window is painting. A single `shared` instance
/// since there's exactly one `Window("main")` and SwiftUI exposes no
/// per-window visibility binding.
@MainActor
@Observable
final class MainWindowVisibility {
    static let shared = MainWindowVisibility()
    static let windowID = "main"

    /// Start drawing when a window is requested, before AppKit orders it on screen.
    private(set) var isMainWindowActive = false

    private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var presentationCheck: Task<Void, Never>?

    private init() {}

    func install(openingMainWindow: Bool) {
        guard observers.isEmpty else { return }
        isMainWindowActive = openingMainWindow
        let center = NotificationCenter.default

        // Becoming key can precede the first visible frame. Only the window's
        // own visibility events should replace the initial launch decision.
        let names: [Notification.Name] = [
            NSWindow.didChangeOcclusionStateNotification,
            NSWindow.didMiniaturizeNotification,
            NSWindow.didDeminiaturizeNotification,
            NSWindow.willCloseNotification,
        ]
        for name in names {
            observers.append(center.addObserver(
                forName: name,
                object: nil,
                queue: .main
            ) { notification in
                guard let window = notification.object as? NSWindow else { return }
                Task { @MainActor in
                    guard window.identifier?.rawValue == Self.windowID else { return }
                    Self.shared.update(name == NSWindow.willCloseNotification ? nil : window)
                }
            })
        }
    }

    func show(using openWindow: OpenWindowAction) {
        isMainWindowActive = true
        openWindow(id: Self.windowID)
        ActivationPolicyController.shared.activateRegular()

        // A locked session can suppress presentation without sending any
        // occlusion event. Bound the optimistic foreground period in that case.
        presentationCheck?.cancel()
        presentationCheck = Task {
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            update(NSApp.windows.first { $0.identifier?.rawValue == Self.windowID })
        }
    }

    private func update(_ window: NSWindow?) {
        presentationCheck?.cancel()
        presentationCheck = nil
        isMainWindowActive = window.map {
            $0.isVisible && !$0.isMiniaturized && $0.occlusionState.contains(.visible)
        } ?? false
    }
}
