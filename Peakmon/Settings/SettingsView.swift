//
//  SettingsView.swift
//  Peakmon
//
//  Settings pages (`GeneralPage` and `DisplayPage`) upgraded with
//  theme-authentic switches, dropdowns, segmented pickers, action
//  buttons, and dividers across all 5 visual themes.
//

import PeakmonCore
import PeakmonUI
import ServiceManagement
import SwiftUI

// MARK: - Categories

enum SettingsCategory: String, CaseIterable, Identifiable, Hashable {
    case general
    case display

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: "General"
        case .display: "Display"
        }
    }

    var systemImage: String {
        switch self {
        case .general: "gearshape.fill"
        case .display: "paintpalette.fill"
        }
    }

    var subtitle: String {
        switch self {
        case .general: "Sampling, shortcuts, diagnostics, and startup behavior."
        case .display: "Choose what Peakmon shows and how cards are arranged."
        }
    }

    var tint: Color {
        switch self {
        case .general: .blue
        case .display: .purple
        }
    }
}

// MARK: - General

struct GeneralPage: View {
    @Environment(\.peakmonTheme) private var theme
    @AppStorage("samplingIntervalSeconds") private var samplingInterval: Double = 1.0
    @AppStorage("silentLaunch") private var silentLaunch = false
    @AppStorage(HistoryIssueNotificationService.enabledKey) private var anomalyNotificationsEnabled = false
    @AppStorage(AppSurfacePreferences.menuBarEnabledKey) private var menuBarEnabled = true
    @AppStorage(AppSurfacePreferences.popoverEnabledKey) private var popoverEnabled = true
    @AppStorage(AppLanguage.storageKey) private var languageRawValue = AppLanguage.default.rawValue
    @State private var loginController = LaunchAtLoginController()

    private var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1.0"
    }

    private var build: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0"
    }

    private let samplingOptions: [PeakmonPickerOption<Double>] = [
        .init("0.5 s", value: 0.5),
        .init("1 s", value: 1.0),
        .init("2 s", value: 2.0),
        .init("5 s", value: 5.0),
    ]

    private var languageOptions: [PeakmonPickerOption<String>] {
        AppLanguage.allCases.map { .init($0.displayNameKey, value: $0.rawValue) }
    }

    var body: some View {
        SettingsPage {
            SettingsOverviewRow {
                SettingsSection(
                    "Monitoring",
                    systemImage: "gauge.with.dots.needle.50percent",
                    iconTint: .blue,
                ) {
                    VStack(alignment: .leading, spacing: 14) {
                        settingsGroupLabel("SAMPLING")

                        HStack {
                            Text("Refresh every")
                            Spacer()
                            PeakmonDropdownPicker(
                                "Refresh every",
                                selection: $samplingInterval,
                                options: samplingOptions,
                            )
                        }

                        PeakmonDivider()

                        settingsGroupLabel("DIAGNOSTICS")

                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Anomaly notifications")
                                Text("Notify when History detects a new CPU, memory, power, thermal, disk, or network issue.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Toggle("", isOn: $anomalyNotificationsEnabled)
                                .labelsHidden()
                                .peakmonSwitch()
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            } secondary: {
                SettingsSection(
                    "App Controls",
                    systemImage: "switch.2",
                    iconTint: .indigo,
                ) {
                    VStack(alignment: .leading, spacing: 12) {
                        settingsGroupLabel("SURFACES")

                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Menu Bar")
                                Text("Show live metrics in the macOS menu bar.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Toggle("", isOn: $menuBarEnabled)
                                .labelsHidden()
                                .peakmonSwitch()
                        }

                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Popover")
                                Text(popoverDescription)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Toggle("", isOn: $popoverEnabled)
                                .labelsHidden()
                                .peakmonSwitch()
                                .disabled(!menuBarEnabled)
                                .opacity(menuBarEnabled ? 1 : 0.45)
                        }

                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Language")
                                Text("Choose the language used by Peakmon.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            PeakmonDropdownPicker(
                                "Language",
                                selection: $languageRawValue,
                                options: languageOptions,
                            )
                        }

                        PeakmonDivider()

                        settingsGroupLabel("SHORTCUTS")

                        HStack(spacing: 10) {
                            Label("Show Dashboard", systemImage: "macwindow")
                            Spacer()
                            DashboardHotKeyRecorder()
                        }

                        HStack(spacing: 10) {
                            Label("Show Popover", systemImage: "rectangle.on.rectangle")
                            Spacer()
                            PopoverHotKeyRecorder()
                                .disabled(!menuBarEnabled || !popoverEnabled)
                                .opacity(menuBarEnabled && popoverEnabled ? 1 : 0.5)
                        }

                        PeakmonDivider()

                        settingsGroupLabel("STARTUP")

                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Launch at login")
                                if let loginFootnote {
                                    Text(loginFootnote)
                                        .font(.caption)
                                        .foregroundStyle(loginController.requiresApproval ? .orange : .secondary)
                                }
                            }
                            Spacer()
                            if loginController.requiresApproval {
                                Button("Open Login Items") {
                                    SMAppService.openSystemSettingsLoginItems()
                                }
                                .peakmonActionButton()
                            }
                            Toggle("", isOn: Binding(
                                get: { loginController.isEnabled },
                                set: { loginController.setEnabled($0) },
                            ))
                            .labelsHidden()
                            .peakmonSwitch()
                        }
                        .frame(maxWidth: .infinity)

                        if let lastError = loginController.lastError {
                            Text(lastError)
                                .font(.caption)
                                .foregroundStyle(.red)
                        }

                        PeakmonDivider()

                        HStack(spacing: 10) {
                            Text("Silent launch")
                            Spacer()
                            Toggle("", isOn: $silentLaunch)
                                .labelsHidden()
                                .peakmonSwitch()
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            } tertiary: {
                SettingsSection(
                    "About",
                    systemImage: "info.circle",
                    iconTint: .purple,
                ) {
                    VStack(spacing: 10) {
                        AppIconArtwork()
                            .frame(width: 88, height: 88)
                            .shadow(color: .purple.opacity(0.22), radius: 10, y: 4)

                        Text("Peakmon")
                            .font(theme.isPixelArt ? .peakmonPixel(size: 16) : .title3.weight(.semibold))

                        Text("Version \(version) · Build \(build)")
                            .font(theme.isPixelArt ? .peakmonPixel(size: 9.5) : .caption.monospacedDigit())
                            .foregroundStyle(.secondary)

                        Text("A focused, native macOS system monitor for your menu bar.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)

                        Spacer(minLength: 6)

                        AppUpdateSettings()

                        if let repoURL = URL(string: "https://github.com/crafcat7/Peakmon"),
                           let issuesURL = URL(string: "https://github.com/crafcat7/Peakmon/issues")
                        {
                            VStack(spacing: 8) {
                                Link(destination: repoURL) {
                                    Label("GitHub", systemImage: "link")
                                        .frame(maxWidth: .infinity)
                                }
                                .peakmonActionButton()

                                Link(destination: issuesURL) {
                                    Label("Report Issue", systemImage: "exclamationmark.bubble")
                                        .frame(maxWidth: .infinity)
                                }
                                .peakmonActionButton()
                            }
                        }

                        Text("© 2026 crafcat7")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                    .frame(maxWidth: .infinity, alignment: .top)
                }
            }
        }
        .onAppear { loginController.refresh() }
        .onChange(of: menuBarEnabled) { _, enabled in
            if !enabled {
                popoverEnabled = false
            }
        }
        .onChange(of: anomalyNotificationsEnabled) { _, enabled in
            guard enabled else { return }
            Task {
                let granted = await HistoryIssueNotificationService.requestAuthorization()
                if !granted {
                    anomalyNotificationsEnabled = false
                }
            }
        }
    }

    private var popoverDescription: LocalizedStringKey {
        if !menuBarEnabled {
            "Enable the menu bar first; the popover needs it as an anchor."
        } else if popoverEnabled {
            "Show the compact metrics panel from the menu bar or its shortcut."
        } else {
            "Menu bar clicks open the full Dashboard instead."
        }
    }

    private var loginFootnote: LocalizedStringKey? {
        if loginController.requiresApproval {
            "Approval required in System Settings → Login Items."
        } else {
            nil
        }
    }

    private func settingsGroupLabel(_ title: String) -> some View {
        Text(LocalizedStringKey(title))
            .font(theme.isPixelArt ? .peakmonPixel(size: 9.0) : .caption2.weight(.semibold))
            .foregroundStyle(theme.isPixelArt ? Color(red: 0.90, green: 0.82, blue: 0.66) : .secondary)
            .tracking(0.5)
            .textCase(theme == .metro ? .lowercase : .uppercase)
    }
}

// MARK: - Display

struct DisplayPage: View {
    @Environment(MetricsStore.self) private var store
    @Environment(\.cardSettings) private var cardSettings
    @AppStorage(MenuBarComposition.storageKey)
    private var segmentsRaw = MenuBarComposition.encode(MenuBarComposition.defaultSegments)
    @AppStorage("processesSortByMemory") private var processesSortByMemory = false

    private var selectedSegments: [MenuBarSegment] {
        MenuBarComposition.decode(segmentsRaw)
    }

    private var availableSegments: [MenuBarSegment] {
        let selected = Set(selectedSegments)
        return MenuBarSegment.allCases.filter { !selected.contains($0) }
    }

    var body: some View {
        SettingsPage {
            ThemeGallerySection()

            SettingsSection(
                "Menu Bar",
                systemImage: "menubar.rectangle",
                iconTint: .blue,
            ) {
                VStack(alignment: .leading, spacing: 20) {
                    MenuBarLivePreview(segments: selectedSegments, store: store)

                    MenuBarSegmentList(
                        title: "Visible",
                        items: selectedSegments,
                        emptyHint: nil,
                        reorderable: true,
                        onToggle: toggle,
                        onMove: moveBefore,
                    )

                    MenuBarSegmentList(
                        title: "Available",
                        items: availableSegments,
                        emptyHint: "All items are visible.",
                        reorderable: false,
                        onToggle: toggle,
                    )
                }
            }

            SettingsSection("Card Layout", systemImage: "rectangle.grid.2x2", iconTint: .purple) {
                DisplayCardPreview(
                    order: cardSettings.orderBinding(),
                    visibility: cardSettings.visibilityMap(),
                    tints: cardSettings.tintMap(),
                )
            }

            SettingsSection("Cards", systemImage: "slider.horizontal.3", iconTint: .indigo) {
                SettingsAdaptiveGrid(minimumColumnWidth: 330) {
                    ForEach(cardSettings.order()) { slot in
                        cardTile(for: slot)
                    }
                }
            }
        }
    }

    private func toggle(_ segment: MenuBarSegment) {
        var current = selectedSegments
        if let idx = current.firstIndex(of: segment) {
            current.remove(at: idx)
        } else {
            current.append(segment)
        }
        segmentsRaw = MenuBarComposition.encode(current)
    }

    private func moveBefore(source: MenuBarSegment, target: MenuBarSegment) {
        var current = selectedSegments
        guard let fromIndex = current.firstIndex(of: source) else { return }
        current.remove(at: fromIndex)
        guard let toIndex = current.firstIndex(of: target) else {
            current.append(source)
            segmentsRaw = MenuBarComposition.encode(current)
            return
        }
        current.insert(source, at: toIndex)
        segmentsRaw = MenuBarComposition.encode(current)
    }

    @ViewBuilder
    private func cardTile(for slot: CardTintSlot) -> some View {
        if slot == .processes {
            processesTile
        } else {
            metricTile(.init(
                slot: slot,
                iconTint: cardSettings.tint(slot),
                isOn: cardSettings.visibilityBinding(slot),
                series: chartSeries(for: slot),
            ))
        }
    }

    private func chartSeries(for slot: CardTintSlot) -> [ChartSeries] {
        switch slot {
        case .cpu: [.cpuTotal, .cpuUser, .cpuSystem]
        case .disk: [.diskRead, .diskWrite]
        case .network: [.netIn, .netOut]
        case .power: [.powerCPU, .powerGPU, .powerDRAM]
        case .memory, .battery, .gpu, .processes: []
        }
    }

    @ViewBuilder
    private var processesTile: some View {
        SettingsCardTile(
            title: "Top Processes",
            systemImage: "list.bullet.rectangle",
            tint: cardSettings.tint(.processes),
            isOn: cardSettings.visibilityBinding(.processes),
        ) {
            VStack(spacing: 0) {
                CardTintRow(slot: .processes, hideIcon: true)
                PeakmonDivider().padding(.vertical, 6)
                HStack(spacing: 10) {
                    Image(systemName: "arrow.up.arrow.down")
                        .foregroundStyle(.secondary)
                        .frame(width: 18)
                    Text("Sort by")
                    Spacer()
                    PeakmonSegmentedPicker(
                        selection: $processesSortByMemory,
                        options: [
                            .init("CPU", value: false),
                            .init("RAM", value: true),
                        ],
                    )
                }
                .frame(maxWidth: .infinity)
                .contentShape(.rect)

                Text("Sampled every 2 seconds via libproc.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 8)
            }
        }
    }

    @ViewBuilder
    private func metricTile(_ config: MetricSectionConfig) -> some View {
        SettingsCardTile(
            title: config.slot.title,
            systemImage: config.slot.systemImage,
            tint: config.iconTint,
            isOn: config.isOn,
        ) {
            VStack(spacing: 0) {
                CardTintRow(slot: config.slot, hideIcon: true)
                if !config.series.isEmpty {
                    PeakmonDivider().padding(.vertical, 6)
                    ChartSeriesRow(series: config.series)
                }
            }
        }
    }
}

private struct MetricSectionConfig {
    let slot: CardTintSlot
    let iconTint: Color
    let isOn: Binding<Bool>
    let series: [ChartSeries]
}
