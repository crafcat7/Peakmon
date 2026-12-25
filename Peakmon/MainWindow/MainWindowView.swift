//
//  MainWindowView.swift
//  Peakmon
//
//  Root view of the unified `Window("main")` scene: a top nav
//  (`MainWindowTopBar`) floating over a detail surface.
//

import PeakmonCore
import PeakmonUI
import SwiftUI

struct MainWindowView: View {
    @Binding var selection: MainWindowSelection
    @Environment(HistoryIssuesStore.self) private var historyIssuesStore

    @State private var lastSettingsCategory: SettingsCategory = .general
    @State private var historyRange: HistoryRange = .oneHour
    @State private var historyMetric: HistoryMetricDefinition = .cpu

    var body: some View {
        mainContent
            .modifier(MainWindowMaterialBackground())
            .onChange(of: tabOf(selection)) { previousTab, currentTab in
                if previousTab == .history, currentTab != .history {
                    historyIssuesStore.clearHistoryFocus()
                }
            }
    }

    private var mainContent: some View {
        ZStack(alignment: .top) {
            detailSurface
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            MainWindowTopBar(selection: topTabBinding)
                .padding(.top, 12)
                .zIndex(10)
        }
        .frame(
            minWidth: 880,
            idealWidth: 1000,
            maxWidth: .infinity,
            minHeight: 600,
            idealHeight: 680,
            maxHeight: .infinity,
        )
    }

    private var topTabBinding: Binding<MainWindowTab> {
        Binding(
            get: {
                switch selection {
                case .dashboard: .dashboard
                case .history: .history
                case .frameRate: .frameRate
                case .settings: .settings
                }
            },
            set: { newTab in
                withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                    switch newTab {
                    case .dashboard:
                        selection = .dashboard
                    case .history:
                        selection = .history
                    case .frameRate:
                        selection = .frameRate
                    case .settings:
                        selection = .settings(lastSettingsCategory)
                    }
                }
            },
        )
    }

    private var settingsCategoryBinding: Binding<SettingsCategory> {
        Binding(
            get: {
                if case let .settings(category) = selection {
                    return category
                }
                return lastSettingsCategory
            },
            set: { newCategory in
                lastSettingsCategory = newCategory
                selection = .settings(newCategory)
            },
        )
    }

    @ViewBuilder
    private var detailSurface: some View {
        Group {
            switch selection {
            case .dashboard:
                DashboardSurface { event in
                    historyIssuesStore.requestHistoryFocus(for: event)
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                        selection = .history
                    }
                }
                .transition(.opacity)
            case .history:
                HistorySurface(
                    range: $historyRange,
                    selectedDefinition: $historyMetric,
                )
                .transition(.opacity)
            case .frameRate:
                FrameRateSurface()
                    .transition(.opacity)
            case .settings:
                SettingsSurface(selection: settingsCategoryBinding)
                    .transition(.opacity)
            }
        }
        .padding(.top, 50)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: tabOf(selection))
    }

    private func tabOf(_ selection: MainWindowSelection) -> MainWindowTab {
        switch selection {
        case .dashboard: .dashboard
        case .history: .history
        case .frameRate: .frameRate
        case .settings: .settings
        }
    }
}

/// Supplies either the native translucent window backdrop (Liquid Glass)
/// or the active stylized canvas backdrop (Minecraft blocks, Terraria bricks, Metro flat tile).
private struct MainWindowMaterialBackground: ViewModifier {
    @Environment(\.peakmonTheme) private var theme

    @ViewBuilder
    func body(content: Content) -> some View {
        if theme == .liquidGlass {
            if #available(macOS 15.0, *) {
                content
                    .containerBackground(.ultraThinMaterial, for: .window)
            } else {
                content
                    .background(.regularMaterial)
            }
        } else {
            if #available(macOS 15.0, *) {
                content
                    .background { PeakmonThemeBackdropView().allowsHitTesting(false) }
                    .containerBackground(for: .window) {
                        PeakmonThemeBackdropView().allowsHitTesting(false)
                    }
            } else {
                content
                    .background { PeakmonThemeBackdropView().allowsHitTesting(false) }
            }
        }
    }
}
