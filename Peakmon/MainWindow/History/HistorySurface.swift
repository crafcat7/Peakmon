//
//  HistorySurface.swift
//  Peakmon
//
//  Local diagnostics timeline for recent system history, fully themed
//  across Liquid Glass, Minecraft, Terraria, Binding of Isaac, and Metro!
//

import PeakmonCore
import PeakmonUI
import SwiftUI

private struct HistoryRecorderEnvironmentKey: EnvironmentKey {
    static let defaultValue = HistoryRecorder()
}
extension EnvironmentValues {
    var historyRecorder: HistoryRecorder {
        get { self[HistoryRecorderEnvironmentKey.self] }
        set { self[HistoryRecorderEnvironmentKey.self] = newValue }
    }
}

struct HistorySurface: View {
    @Environment(\.historyRecorder) private var recorder
    @Environment(MetricsRuntime.self) private var runtime
    @Environment(HistoryIssuesStore.self) private var issuesStore

    @Binding var range: HistoryRange
    @Binding var selectedDefinition: HistoryMetricDefinition
    private let visibilityOverride: Bool?

    @State private var snapshot: HistorySnapshot
    @State private var isRefreshing = false
    @State private var visibility = MainWindowVisibility.shared
    @State private var lastScrolledNavigationRevision = -1

    init(
        range: Binding<HistoryRange>,
        selectedDefinition: Binding<HistoryMetricDefinition>,
        initialSnapshot: HistorySnapshot = .empty,
        visibilityOverride: Bool? = nil,
    ) {
        _range = range
        _selectedDefinition = selectedDefinition
        _snapshot = State(initialValue: initialSnapshot)
        self.visibilityOverride = visibilityOverride
    }

    private var isSurfaceActive: Bool {
        visibilityOverride ?? visibility.isMainWindowActive
    }

    var body: some View {
        Group {
            if isSurfaceActive {
                activeContent
            } else {
                Color.clear
            }
        }
        .onDisappear {
            runtime.historyVisible = false
        }
        .onChange(of: isSurfaceActive, initial: true) { _, value in
            runtime.historyVisible = value
        }
        .onChange(of: issuesStore.navigationRevision, initial: true) { _, _ in
            guard let focusedMetric = issuesStore.focusedMetric else { return }
            selectedDefinition = focusedMetric
        }
        .task(id: refreshKey) {
            guard visibilityOverride == nil, visibility.isMainWindowActive else { return }
            await refreshLoop(for: range)
        }
    }

    private var activeContent: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HistoryMetricPicker(
                        metrics: snapshot.summaries,
                        selection: $selectedDefinition,
                        range: $range,
                        capturedAt: snapshot.capturedAt,
                        isRefreshing: isRefreshing,
                        onRefresh: {
                            Task { await refreshOnce(for: range) }
                        },
                    )

                    HistoryMetricDetailPanel(
                        metric: snapshot.metric(for: selectedDefinition),
                        definition: selectedDefinition,
                        range: range,
                        capturedAt: snapshot.capturedAt,
                    )

                    HistoryEventPanel(
                        events: snapshot.events(for: selectedDefinition),
                        supportsAnomalies: !selectedDefinition.anomalyKinds.isEmpty,
                        focusedEventID: issuesStore.focusedEventID,
                    )
                }
                .frame(maxWidth: 1_600, alignment: .topLeading)
                .padding(.horizontal, 24)
                .padding(.top, 12)
                .padding(.bottom, 36)
                .frame(maxWidth: .infinity, alignment: .top)
            }
            .task(id: focusScrollKey) {
                await scrollToFocusedIssue(using: proxy)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var refreshKey: String {
        "\(range.rawValue)-\(selectedDefinition.rawValue)-\(isSurfaceActive)"
    }

    private var focusScrollKey: String {
        guard let focusedEventID = issuesStore.focusedEventID else {
            return "\(issuesStore.navigationRevision)-none"
        }
        let isAvailable = snapshot.events.contains { $0.id == focusedEventID }
        return "\(issuesStore.navigationRevision)-\(isAvailable)"
    }

    private func refreshLoop(for range: HistoryRange) async {
        await refreshOnce(for: range)
        while !Task.isCancelled {
            do {
                try await Task.sleep(for: refreshInterval(for: range))
            } catch {
                return
            }
            await refreshOnce(for: range)
        }
    }

    private func refreshInterval(for range: HistoryRange) -> Duration {
        switch range {
        case .oneHour:
            .seconds(5)
        case .sixHours:
            .seconds(10)
        case .twentyFourHours:
            .seconds(60)
        }
    }

    private func refreshOnce(for range: HistoryRange) async {
        isRefreshing = true
        defer { isRefreshing = false }
        let definition = selectedDefinition
        let next = await HistoryQueryService(recorder: recorder).read(
            range: range,
            selected: definition,
        )
        guard !Task.isCancelled, self.range == range, selectedDefinition == definition else { return }
        snapshot = next
    }

    private func scrollToFocusedIssue(using proxy: ScrollViewProxy) async {
        let revision = issuesStore.navigationRevision
        guard revision != lastScrolledNavigationRevision,
              let focusedEventID = issuesStore.focusedEventID,
              snapshot.events.contains(where: { $0.id == focusedEventID })
        else { return }

        await Task.yield()
        guard !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.2)) {
            proxy.scrollTo(focusedEventID, anchor: .center)
        }
        lastScrolledNavigationRevision = revision
    }
}

private extension HistoryMetricDefinition {
    var cardRole: PeakmonCardRole {
        switch self {
        case .cpu: .cpu
        case .memory: .memory
        case .power: .power
        case .gpu: .gpu
        case .disk: .disk
        case .network: .network
        case .temperature: .power
        case .fan: .generic
        }
    }
}

private extension HistoryMetricSnapshot {
    func sparklineSeries(for theme: PeakmonTheme, onLiveTile: Bool = false) -> [HistoryTimeSparklineSeries] {
        let metroPalette: [Color] = [.white, Color.white.opacity(0.70), Color(hex: "#FFE082") ?? .yellow]
        return visibleSeries.enumerated().map { idx, item in
            let color: Color = (theme == .metro && onLiveTile)
                ? metroPalette[min(idx, metroPalette.count - 1)]
                : item.definition.tint.themedColor(for: theme)
            return HistoryTimeSparklineSeries(
                id: item.definition.kind.rawValue,
                label: item.definition.label,
                buckets: item.buckets,
                color: color,
                fillOpacity: visibleSeries.count > 1 ? 0.12 : 0.18,
            )
        }
    }
}

extension HistoryMetricTint {
    var color: Color {
        switch self {
        case .blue: .blue
        case .green: .green
        case .orange: .orange
        case .indigo: .indigo
        case .teal: .teal
        case .mint: .mint
        case .red: .red
        case .cyan: .cyan
        case .pink: .pink
        case .purple: .purple
        }
    }

    func themedColor(for theme: PeakmonTheme) -> Color {
        switch theme {
        case .liquidGlass:
            return color
        case .minecraft:
            return switch self {
            case .blue, .cyan, .teal: Color(hex: "#4CC8FF") ?? .cyan
            case .green, .mint: Color(hex: "#58EC4C") ?? .green
            case .orange: Color(hex: "#FFAA26") ?? .orange
            case .red, .pink: Color(hex: "#F24040") ?? .red
            case .indigo, .purple: Color(hex: "#B06CFF") ?? .purple
            }
        case .terraria:
            return switch self {
            case .blue, .cyan, .teal: Color(hex: "#4CC3FF") ?? .cyan
            case .green, .mint: Color(hex: "#52E888") ?? .green
            case .orange: Color(hex: "#FFC43D") ?? .yellow
            case .red, .pink: Color(hex: "#FF5C8D") ?? .pink
            case .indigo, .purple: Color(hex: "#B578FF") ?? .purple
            }
        case .isaac:
            return switch self {
            case .blue, .cyan, .teal: Color(hex: "#5CB8F8") ?? .cyan
            case .green, .mint: Color(hex: "#58D454") ?? .green
            case .orange: Color(hex: "#E8A838") ?? .orange
            case .red, .pink: Color(hex: "#E03238") ?? .red
            case .indigo, .purple: Color(hex: "#9E7CE8") ?? .purple
            }
        case .metro:
            return switch self {
            case .blue, .indigo: Color(hex: "#0078D7") ?? .blue
            case .cyan, .teal, .mint: Color(hex: "#00ABA9") ?? .teal
            case .green: Color(hex: "#16B85E") ?? .green
            case .orange: Color(hex: "#DA532C") ?? .orange
            case .red, .pink: Color(hex: "#E81123") ?? .red
            case .purple: Color(hex: "#8E6CEF") ?? .purple
            }
        }
    }
}

extension HistoryRange {
    var solidLineTolerance: TimeInterval {
        switch self {
        case .oneHour:
            45
        case .sixHours:
            3 * 60
        case .twentyFourHours:
            10 * 60
        }
    }

    var bridgeLineTolerance: TimeInterval {
        switch self {
        case .oneHour:
            5 * 60
        case .sixHours:
            20 * 60
        case .twentyFourHours:
            75 * 60
        }
    }

    var hoverSnapTolerance: TimeInterval {
        max(solidLineTolerance * 2, bucketInterval * 6)
    }
}

private struct HistoryMetricPicker: View {
    @Environment(\.peakmonTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme

    let metrics: [HistoryMetricSummary]
    @Binding var selection: HistoryMetricDefinition
    @Binding var range: HistoryRange
    let capturedAt: Date
    let isRefreshing: Bool
    let onRefresh: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                headerTitle

                Spacer(minLength: 12)

                rangeSwitcher

                Button(action: onRefresh) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 26, height: 26)
                        .background(
                            theme.isPixelArt ? Color.black.opacity(0.38) : Color.clear,
                            in: .rect(cornerRadius: theme.resolvedCornerRadius(7)),
                        )
                        .overlay {
                            if theme.isPixelArt {
                                Rectangle().strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
                            }
                        }
                        .rotationEffect(isRefreshing ? .degrees(360) : .zero)
                }
                .buttonStyle(.plain)
                .disabled(isRefreshing)
                .help("Refresh")
            }

            ViewThatFits(in: .horizontal) {
                metricRow(Array(HistoryMetricDefinition.allCases))
                    .frame(minWidth: 1_260)

                VStack(spacing: 8) {
                    metricRow(Array(HistoryMetricDefinition.allCases.prefix(4)))
                    metricRow(Array(HistoryMetricDefinition.allCases.dropFirst(4)))
                }
            }
        }
        .padding(16)
        .peakmonGlassSurface(role: .banner)
        .peakmonSurfaceStroke(Color.gray.opacity(0.18), cornerRadius: 14, lineWidth: 0.5)
        .peakmonSurfaceClip(cornerRadius: 14)
    }

    @ViewBuilder
    private var headerTitle: some View {
        if theme == .isaac {
            HStack(spacing: 8) {
                IsaacParchmentTag(
                    title: "System timeline",
                    systemImage: "chart.xyaxis.line",
                    tint: theme.primaryAccent(for: colorScheme),
                )
                PeakmonPixelSprite("isaac_chest", size: 21)
            }
        } else {
            HStack(spacing: 8) {
                PeakmonIconBadge(
                    systemImage: "chart.xyaxis.line",
                    tint: theme.primaryAccent(for: colorScheme),
                    boxSize: 22,
                    glyphSize: 11,
                    role: .disk,
                )
                Text("System timeline")
                    .font(theme.isPixelArt ? .peakmonPixel(size: 12.5) : .headline)
                    .textCase(theme == .metro ? .lowercase : nil)
                    .shadow(color: theme.isPixelArt ? .black.opacity(0.9) : .clear, radius: 0, x: 1.5, y: 1.5)
            }
        }
    }

    private var rangeSwitcher: some View {
        let radius = theme.resolvedCornerRadius(99)
        let accent = theme.primaryAccent(for: colorScheme)

        return HStack(spacing: 3) {
            ForEach(HistoryRange.allCases, id: \.self) { item in
                let isSelected = range == item
                Button {
                    range = item
                } label: {
                    Text(LocalizedStringKey(item.displayName))
                        .font(theme.isPixelArt ? .peakmonPixel(size: 10) : .system(size: 12, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected
                            ? (theme == .minecraft ? Color(red: 1.0, green: 0.88, blue: 0.36) : Color.primary)
                            : Color.secondary)
                        .shadow(color: theme.isPixelArt ? .black.opacity(0.85) : .clear, radius: 0, x: 1, y: 1)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: radius, style: .continuous)
                                    .fill(theme == .minecraft ? Color(red: 0.30, green: 0.21, blue: 0.13) : accent.opacity(0.20))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                                            .strokeBorder(accent.opacity(theme == .liquidGlass ? 0.25 : 0.85), lineWidth: theme == .liquidGlass ? 0.6 : 1.5)
                                    }
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(
            theme.isPixelArt ? Color.black.opacity(0.42) : Color.secondary.opacity(0.10),
            in: .rect(cornerRadius: radius),
        )
        .overlay {
            if theme.usesSharpGeometry {
                Rectangle()
                    .strokeBorder(
                        theme == .terraria
                            ? Color(red: 0.94, green: 0.75, blue: 0.30).opacity(0.55)
                            : Color.black.opacity(0.65),
                        lineWidth: 1.5,
                    )
                    .allowsHitTesting(false)
            }
        }
    }

    private func metricRow(_ definitions: [HistoryMetricDefinition]) -> some View {
        HStack(spacing: 8) {
            ForEach(definitions, id: \.self) { definition in
                Button {
                    var transaction = Transaction()
                    transaction.animation = nil
                    withTransaction(transaction) {
                        selection = definition
                    }
                } label: {
                    metricCard(for: definition)
                }
                .buttonStyle(HistoryMetricPickerButtonStyle(
                    tint: definition.tint.themedColor(for: theme),
                    isSelected: selection == definition,
                ))
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func metricCard(for definition: HistoryMetricDefinition) -> some View {
        let metric = metrics.first { $0.definition == definition }
        let isSelected = selection == definition
        let hasData = metric != nil
        let tint = definition.tint.themedColor(for: theme)

        return HStack(spacing: 9) {
            PeakmonIconBadge(
                systemImage: definition.systemImage,
                tint: hasData ? tint : .gray,
                boxSize: 22,
                glyphSize: 11,
                role: definition.cardRole,
            )

            VStack(alignment: .leading, spacing: 3) {
                Text(LocalizedStringKey(definition.title))
                    .font(theme.isPixelArt
                          ? .peakmonPixel(size: 9.5)
                          : .caption.weight(isSelected ? .semibold : .medium))
                    .foregroundStyle(hasData ? .secondary : .tertiary)
                    .textCase(theme == .metro ? .lowercase : nil)
                    .lineLimit(1)

                Text(metricHeadline(for: metric, definition: definition))
                    .font(theme.isPixelArt
                          ? .peakmonPixel(size: 11.5)
                          : .callout.monospacedDigit().weight(.semibold))
                    .foregroundStyle(hasData ? .primary : .secondary)
                    .shadow(color: theme.isPixelArt ? .black.opacity(0.85) : .clear, radius: 0, x: 1, y: 1)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }

            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
    }

    private func metricHeadline(
        for metric: HistoryMetricSummary?,
        definition: HistoryMetricDefinition,
    ) -> String {
        guard let metric else { return "--" }
        return formatMetricValue(metric.latest, unit: definition.unit)
    }
}

private struct HistoryMetricPickerButtonStyle: ButtonStyle {
    @Environment(\.peakmonTheme) private var theme
    let tint: Color
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        let radius = theme.resolvedCornerRadius(10)
        configuration.label
            .background(
                backgroundColor(isPressed: configuration.isPressed),
                in: .rect(cornerRadius: radius),
            )
            .overlay(alignment: .leading) {
                if theme == .metro, isSelected {
                    Rectangle().fill(tint).frame(width: 3)
                }
            }
            .overlay {
                borderOverlay(radius: radius, isPressed: configuration.isPressed)
            }
            .scaleEffect(configuration.isPressed && !theme.isPixelArt ? 0.985 : 1)
    }

    @ViewBuilder
    private func borderOverlay(radius: CGFloat, isPressed: Bool) -> some View {
        switch theme {
        case .liquidGlass:
            if isSelected || isPressed {
                RoundedRectangle(cornerRadius: radius)
                    .stroke(tint.opacity(isPressed ? 0.45 : 0.30), lineWidth: 0.7)
            }
        case .minecraft:
            ZStack {
                Rectangle()
                    .strokeBorder(
                        isSelected ? Color(red: 0.38, green: 0.88, blue: 0.24) : Color.black.opacity(0.72),
                        lineWidth: isSelected ? 2.0 : 1.5,
                    )
                if isSelected {
                    Rectangle()
                        .inset(by: 2)
                        .strokeBorder(Color(red: 1.0, green: 0.88, blue: 0.36).opacity(0.75), lineWidth: 1)
                }
            }
        case .terraria:
            Rectangle()
                .strokeBorder(
                    isSelected
                        ? Color(red: 0.96, green: 0.78, blue: 0.30)
                        : Color(red: 0.50, green: 0.58, blue: 0.82).opacity(0.28),
                    lineWidth: isSelected ? 1.8 : 1.0,
                )
        case .isaac:
            Rectangle()
                .strokeBorder(
                    isSelected
                        ? Color(red: 0.88, green: 0.78, blue: 0.62)
                        : Color(red: 0.06, green: 0.04, blue: 0.04),
                    lineWidth: isSelected ? 2.0 : 1.5,
                )
        case .metro:
            Rectangle()
                .strokeBorder(
                    isSelected ? tint.opacity(0.65) : Color.primary.opacity(0.10),
                    lineWidth: isSelected ? 1.5 : 1.0,
                )
        }
    }

    private func backgroundColor(isPressed: Bool) -> Color {
        switch theme {
        case .minecraft:
            return isSelected ? Color(red: 0.28, green: 0.20, blue: 0.13) : Color.black.opacity(0.34)
        case .terraria:
            return isSelected ? tint.opacity(0.22) : Color(red: 0.06, green: 0.08, blue: 0.20).opacity(0.45)
        case .isaac:
            return isSelected ? Color(red: 0.18, green: 0.13, blue: 0.12) : Color.black.opacity(0.24)
        case .liquidGlass, .metro:
            if isPressed {
                return tint.opacity(isSelected ? 0.20 : 0.12)
            }
            return isSelected ? tint.opacity(0.13) : Color.clear
        }
    }
}

private struct HistoryMetricDetailPanel: View {
    @Environment(\.peakmonTheme) private var theme

    let metric: HistoryMetricSnapshot?
    let definition: HistoryMetricDefinition
    let range: HistoryRange
    let capturedAt: Date

    var body: some View {
        let role = definition.cardRole
        let themedTint = definition.tint.themedColor(for: theme)

        return VStack(alignment: .leading, spacing: theme == .minecraft ? 16 : 14) {
            detailHeader(role: role, tint: themedTint)

            if let metric {
                HistoryMetricHero(metric: metric, definition: definition)

                HistoryTimeSparklineView(
                    series: metric.sparklineSeries(for: theme, onLiveTile: role.metroLiveTileColor != nil),
                    range: range,
                    capturedAt: capturedAt,
                    mode: definition.chartMode,
                    unit: definition.unit,
                    lineWidth: 2.2,
                    yMin: 0,
                    yMax: definition.yMax,
                    thresholdBands: definition.thresholdBands,
                )
                .frame(height: 284)

                panelDivider

                HistorySamplingDiagnosticsStrip(
                    diagnostics: metric.diagnostics(in: range, at: capturedAt),
                )
            } else {
                VStack(spacing: 10) {
                    PeakmonIconBadge(
                        systemImage: "chart.xyaxis.line",
                        tint: themedTint,
                        boxSize: 32,
                        glyphSize: 16,
                        role: role,
                    )
                    Text("No data in this range")
                        .font(theme.isPixelArt ? .peakmonPixel(size: 11.5) : .callout.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 332, alignment: .center)
            }
        }
        .padding(.top, theme == .minecraft ? 9.5 : (theme.isPixelArt ? 12 : 20))
        .padding(.horizontal, 20)
        .padding(.bottom, 18)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .peakmonGlassSurface(
            tint: themedTint,
            tintOpacity: 0.08,
            showsMaterialHeader: true,
            role: role,
        )
        .environment(\.peakmonCardRole, role)
        .peakmonSurfaceStroke(Color.gray.opacity(0.18), cornerRadius: 14, lineWidth: 0.5)
        .peakmonSurfaceClip(cornerRadius: 14)
    }

    @ViewBuilder
    private func detailHeader(role: PeakmonCardRole, tint: Color) -> some View {
        switch theme {
        case .minecraft:
            HStack(spacing: 0) {
                HStack(spacing: 7) {
                    PeakmonIconBadge(
                        systemImage: definition.systemImage,
                        tint: tint,
                        boxSize: 17,
                        glyphSize: 10,
                        role: role,
                    )
                    Text(LocalizedStringKey(definition.title))
                        .peakmonCardTitle()
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(role.minecraftBodyColor(isDark: true))
                .overlay {
                    ZStack {
                        Rectangle().strokeBorder(Color.black.opacity(0.92), lineWidth: 2)
                        Rectangle().inset(by: 2).strokeBorder(Color.white.opacity(0.28), lineWidth: 1)
                    }
                }
                Spacer()
            }
            .frame(height: 29)

        case .isaac:
            HStack(spacing: 10) {
                IsaacParchmentTag(
                    title: definition.title,
                    systemImage: definition.systemImage,
                    tint: tint,
                )
                PeakmonPixelSprite(role.isaacPrimarySpriteName, size: 24)
                Spacer()
            }
            .frame(height: 30)

        case .terraria:
            HStack(spacing: 9) {
                PeakmonIconBadge(
                    systemImage: definition.systemImage,
                    tint: tint,
                    boxSize: 20,
                    glyphSize: 11,
                    role: role,
                )
                Text(LocalizedStringKey(definition.title))
                    .peakmonCardTitle()
                PeakmonPixelSprite("tr_star_full", size: 13)
                PeakmonPixelSprite("tr_potion_mana", size: 14)
                Spacer()
            }

        case .liquidGlass, .metro:
            HStack(alignment: .center, spacing: 11) {
                PeakmonIconBadge(
                    systemImage: definition.systemImage,
                    tint: tint,
                    boxSize: 30,
                    glyphSize: 14,
                    role: role,
                )
                Text(LocalizedStringKey(definition.title))
                    .font(theme == .metro ? .title3.weight(.light) : .title3.weight(.semibold))
                    .textCase(theme == .metro ? .lowercase : nil)
                    .lineLimit(1)
                Spacer()
            }
        }
    }

    @ViewBuilder
    private var panelDivider: some View {
        if theme == .terraria {
            Rectangle().fill(Color(red: 0.94, green: 0.75, blue: 0.30).opacity(0.32)).frame(height: 1)
        } else if theme == .isaac {
            Rectangle().fill(Color.black.opacity(0.50)).frame(height: 1.5)
        } else if theme == .minecraft {
            Rectangle().fill(Color.white.opacity(0.14)).frame(height: 1)
        } else {
            Divider().opacity(0.45)
        }
    }
}

private extension HistoryMetricSnapshot {
    var historyHeadline: Double? {
        switch definition {
        case .disk, .network:
            let values = visibleSeries.compactMap(\.latest)
            return values.isEmpty ? nil : values.reduce(0, +)
        case .cpu, .memory, .power, .gpu, .temperature, .fan:
            return latest
        }
    }
}

private struct HistoryMetricHero: View {
    @Environment(\.peakmonTheme) private var theme
    let metric: HistoryMetricSnapshot
    let definition: HistoryMetricDefinition

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 28) {
            if showsTotalHeadline {
                stat(
                    label: "Latest total",
                    value: metric.historyHeadline,
                    size: 36,
                    isPrimaryHero: true,
                    color: .primary,
                )
            }

            let onMetroLiveTile = (theme == .metro && definition.cardRole.metroLiveTileColor != nil)
            if metric.visibleSeries.count > 1 {
                ForEach(metric.visibleSeries) { item in
                    stat(
                        label: item.definition.label,
                        value: item.latest,
                        size: showsTotalHeadline ? 20 : 30,
                        isPrimaryHero: !showsTotalHeadline,
                        color: onMetroLiveTile ? .white : item.definition.tint.themedColor(for: theme),
                    )
                }
            } else {
                stat(
                    label: "Latest",
                    value: metric.latest,
                    size: 36,
                    isPrimaryHero: true,
                    color: .primary,
                )
                stat(label: "Average", value: metric.average, size: 20, isPrimaryHero: false)
                stat(
                    label: "Peak",
                    value: metric.peak,
                    size: 20,
                    isPrimaryHero: false,
                    color: onMetroLiveTile ? .white : definition.tint.themedColor(for: theme),
                )
            }

            Spacer(minLength: 0)
        }
    }

    private var showsTotalHeadline: Bool {
        switch definition {
        case .disk, .network: true
        case .cpu, .memory, .power, .gpu, .temperature, .fan: false
        }
    }

    private func stat(
        label: String,
        value: Double?,
        size: CGFloat = 20,
        isPrimaryHero: Bool = false,
        color: Color = .primary,
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(LocalizedStringKey(label))
                .font(theme.isPixelArt ? .peakmonPixel(size: 9.5) : .caption)
                .foregroundStyle(.secondary)
                .textCase(theme == .metro ? .lowercase : nil)

            if isPrimaryHero {
                Text(formatMetricValue(value, unit: definition.unit))
                    .peakmonHeroNumber(size: size)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            } else {
                Text(formatMetricValue(value, unit: definition.unit))
                    .font(theme.isPixelArt
                          ? .peakmonPixel(size: size * 0.72)
                          : .system(size: size, weight: theme == .metro ? .light : .semibold, design: theme == .metro ? .default : .rounded).monospacedDigit())
                    .foregroundStyle(color)
                    .shadow(color: theme.isPixelArt ? .black.opacity(0.9) : .clear, radius: 0, x: 1.5, y: 1.5)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }
        }
    }
}

private struct HistorySamplingDiagnosticsStrip: View {
    @Environment(\.peakmonTheme) private var theme
    let diagnostics: HistoryMetricDiagnostics

    var body: some View {
        HStack(spacing: 20) {
            item(label: "Coverage", value: coverageText)
            item(label: "Samples", value: "\(diagnostics.sampleCount)")
            item(label: "Max gap", value: durationText(diagnostics.longestGap))
            item(label: "Last seen", value: lastSeenText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var coverageText: String {
        "\(Int((diagnostics.coverageFraction * 100).rounded()))%"
    }

    private var lastSeenText: String {
        guard let latestSampleAge = diagnostics.latestSampleAge else { return "--" }
        if latestSampleAge < 3 {
            return "Live"
        }
        return "\(durationText(latestSampleAge)) ago"
    }

    private func item(label: String, value: String) -> some View {
        HStack(spacing: 5) {
            Text(LocalizedStringKey(label))
                .foregroundStyle(.secondary)
            Text(value)
                .foregroundStyle(.primary)
                .monospacedDigit()
                .shadow(color: theme.isPixelArt ? .black.opacity(0.85) : .clear, radius: 0, x: 1, y: 1)
        }
        .font(theme.isPixelArt ? .peakmonPixel(size: 9.5) : .caption.weight(.medium))
        .lineLimit(1)
        .minimumScaleFactor(0.82)
    }
}
