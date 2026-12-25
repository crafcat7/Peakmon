//
//  DashboardCPUCard.swift
//  Peakmon
//
//  Dashboard CPU panel — dominant utilisation + USI bar + chips,
//  per-core E/P utilisation bars (Minecraft 3D redstone slots,
//  Terraria glowing cyan mana-cell matrix, Binding of Isaac crying
//  blue tear droplet wave + 2-row red charge capsule rack, and Metro
//  sharp flat bars), plus load average + CPU temperature footer!
//

import PeakmonCore
import PeakmonUI
import SwiftUI

struct DashboardCPUCard: View {
    @Environment(MetricsStore.self) private var store
    @Environment(\.cardSettings) private var cardSettings
    @Environment(\.peakmonTheme) private var theme

    @State private var perCoreReader = PerCoreCPUReader()
    @State private var perCoreUsage: [Double] = []
    @State private var loadAverage = LoadAverageReader.current()

    private var tint: Color { cardSettings.tint(.cpu) }

    private var total: Double { store.value(for: .cpuTotal) }
    private var user: Double { store.value(for: .cpuUser) }
    private var system: Double { store.value(for: .cpuSystem) }
    private var cpuTemp: Double? {
        let value = store.latest(for: .thermalCPU)?.value ?? 0
        return value > 0 ? value : nil
    }

    var body: some View {
        DashboardMetricCard(
            title: "CPU",
            systemImage: "cpu",
            tint: tint,
            isEmphasized: true,
            hudMeterFraction: max(0.2, total / 100.0),
            headline: { summary },
            detail: { perCoreSection },
            footer: { bottomRow },
        )
        .modifier(PerCoreSamplerModifier(reader: perCoreReader, usage: $perCoreUsage))
        .task {
            loadAverage = LoadAverageReader.current()
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .seconds(30))
                } catch {
                    return
                }
                loadAverage = LoadAverageReader.current()
            }
        }
    }

    // MARK: - Summary

    private var userChipColor: Color {
        switch theme {
        case .liquidGlass: .blue
        case .minecraft: Color(hex: "#3AA6FF") ?? .blue
        case .terraria: Color(hex: "#46C8FF") ?? .cyan
        case .isaac: Color(hex: "#5CC4F8") ?? .cyan
        case .metro: tint
        }
    }

    private var systemChipColor: Color {
        switch theme {
        case .liquidGlass: .orange
        case .minecraft: Color(hex: "#FFBA26") ?? .yellow
        case .terraria: Color(hex: "#FFD24C") ?? .yellow
        case .isaac: Color(hex: "#E6B83E") ?? .yellow
        case .metro: Color(hex: "#DA532C") ?? .orange
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: dashboardSummarySpacing) {
            HStack(alignment: .center, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: dashboardHeadlineUnitSpacing) {
                    Text(String(format: "%.1f", total))
                        .peakmonHeroNumber(size: dashboardHeadlineNumberSize)
                    Text("%")
                        .font(theme.isPixelArt
                              ? .peakmonPixel(size: 14)
                              : .subheadline.weight(theme == .metro ? .light : .semibold))
                        .foregroundStyle(theme.isPixelArt ? Color.white.opacity(0.85) : .secondary)
                        .shadow(color: theme.isPixelArt ? .black.opacity(0.9) : .clear, radius: 0, x: 1.5, y: 1.5)
                }

                // Binding of Isaac 2-row Red Pill / Charge Capsule Rack right next to CPU %!
                if theme == .isaac {
                    VStack(alignment: .leading, spacing: 2) {
                        PeakmonPixelMeterIcons(
                            fullSprite: "isaac_pill_full",
                            emptySprite: "isaac_pill_empty",
                            count: 8,
                            fraction: min(1.0, total / 65.0),
                            iconWidth: 8,
                            iconHeight: 13,
                            spacing: 1.5,
                        )
                        PeakmonPixelMeterIcons(
                            fullSprite: "isaac_pill_full",
                            emptySprite: "isaac_pill_empty",
                            count: 6,
                            fraction: max(0.0, (total - 20.0) / 80.0),
                            iconWidth: 8,
                            iconHeight: 13,
                            spacing: 1.5,
                        )
                    }
                    .padding(.leading, 4)
                }
            }

            PeakmonMultiSegmentBarView(
                segments: [
                    .init(fraction: theme == .isaac ? min(1.0, (user + system) / 100.0) : user / 100.0,
                          color: theme == .isaac ? tint : userChipColor),
                    .init(fraction: theme == .isaac ? 0 : system / 100.0,
                          color: systemChipColor),
                ],
                trackColor: Color.secondary.opacity(0.25),
                height: 6,
                showsOrnateCrest: true,
            )
            .padding(.top, dashboardMetricBarTopPadding)

            HStack(spacing: 12) {
                MetricChipView(label: "user", value: String(format: "%.0f%%", user), color: userChipColor)
                MetricChipView(label: "system", value: String(format: "%.0f%%", system), color: systemChipColor)
            }
        }
    }

    // MARK: - Per-core

    @ViewBuilder
    private var perCoreSection: some View {
        Group {
            if perCoreUsage.isEmpty {
                PerCoreSamplingPlaceholder(tint: tint)
                    .frame(height: dashboardPerCoreChartHeight)
            } else {
                PerCoreBarChart(
                    values: perCoreUsage,
                    tint: tint,
                    topology: perCoreReader.topology,
                )
                .frame(height: dashboardPerCoreChartHeight + (theme == .minecraft || theme == .isaac ? 4 : 0))
            }
        }
        .padding(.top, theme.isPixelArt ? 5 : dashboardDetailTopPadding)
    }

    // MARK: - Footer

    private var bottomRow: some View {
        HStack(alignment: .top, spacing: 24) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Load average")
                    .font(theme.isPixelArt ? .peakmonPixel(size: 9.5) : .caption)
                    .foregroundStyle(.secondary)
                    .textCase(theme == .metro ? .lowercase : nil)
                Text(String(
                    format: "%.2f · %.2f · %.2f",
                    loadAverage.oneMinute, loadAverage.fiveMinute, loadAverage.fifteenMinute,
                ))
                .font(theme.isPixelArt
                      ? .peakmonPixel(size: 11)
                      : .callout.monospacedDigit().weight(theme == .metro ? .regular : .medium))
                .shadow(color: theme.isPixelArt ? .black.opacity(0.9) : .clear, radius: 0, x: 1.5, y: 1.5)
            }

            Spacer()

            if let cpuTemp {
                VStack(alignment: .trailing, spacing: 3) {
                    Text("Temp")
                        .font(theme.isPixelArt ? .peakmonPixel(size: 9.5) : .caption)
                        .foregroundStyle(.secondary)
                        .textCase(theme == .metro ? .lowercase : nil)
                    HStack(spacing: 5) {
                        if theme == .terraria {
                            PeakmonPixelSprite("tr_campfire", size: 15)
                        } else if theme == .minecraft {
                            PeakmonPixelSprite("mc_icon_blaze", size: 14)
                        } else if theme == .isaac {
                            PeakmonPixelSprite("isaac_pill_full", width: 8, height: 14)
                        } else {
                            Image(systemName: "thermometer.medium")
                                .font(.caption)
                                .foregroundStyle(DashboardFormatting.temperatureColor(cpuTemp))
                        }
                        Text("\(Int(cpuTemp.rounded()))°C")
                            .font(theme.isPixelArt
                                  ? .peakmonPixel(size: 11.5)
                                  : .callout.monospacedDigit().weight(theme == .metro ? .regular : .medium))
                            .foregroundStyle(theme.isPixelArt ? Color.white : DashboardFormatting.temperatureColor(cpuTemp))
                            .shadow(color: theme.isPixelArt ? .black.opacity(0.9) : .clear, radius: 0, x: 1.5, y: 1.5)
                    }
                }
            }
        }
    }
}

private struct PerCoreSamplingPlaceholder: View {
    @Environment(\.peakmonTheme) private var theme
    let tint: Color

    private let heights: [CGFloat] = [0.34, 0.48, 0.72, 0.42, 0.58, 0.82, 0.54, 0.68, 0.38, 0.62, 0.76, 0.46]

    var body: some View {
        Group {
            if theme == .minecraft {
                HStack(alignment: .bottom, spacing: 5) {
                    ForEach(0..<10, id: \.self) { idx in
                        ZStack {
                            Rectangle()
                                .fill(Color(red: 0.14, green: 0.10, blue: 0.07))
                            Rectangle()
                                .strokeBorder(Color.black.opacity(0.85), lineWidth: 1.5)
                            VStack(spacing: 0) {
                                Spacer(minLength: 0)
                                Rectangle().fill(Color.white.opacity(0.18)).frame(height: 1)
                            }
                            PeakmonPixelSprite(
                                idx.isMultiple(of: 2) ? "mc_torch" : "mc_icon_redstone",
                                size: 16,
                            )
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 32)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .bottom)
            } else if theme == .terraria {
                HStack(alignment: .bottom, spacing: 5) {
                    ForEach(Array(heights.enumerated()), id: \.offset) { _, fraction in
                        TerrariaManaCoreColumn(fraction: Double(fraction))
                            .frame(maxWidth: .infinity)
                    }
                }
            } else if theme == .isaac {
                IsaacTearWaveCoreStrip(values: heights.map(Double.init))
            } else {
                HStack(alignment: .bottom, spacing: 5) {
                    ForEach(Array(heights.enumerated()), id: \.offset) { _, fraction in
                        Group {
                            if theme == .liquidGlass {
                                Capsule().fill(tint.opacity(0.13))
                            } else {
                                Rectangle().fill(tint.opacity(0.16))
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: dashboardPerCoreChartHeight * fraction)
                    }
                }
            }
        }
        .overlay(alignment: .topTrailing) {
            Text("Sampling cores…")
                .font(theme.isPixelArt ? .peakmonPixel(size: 9) : .caption2)
                .foregroundStyle(.secondary)
        }
        .accessibilityLabel("Sampling per-core utilisation")
    }
}

/// Crying Isaac Blue Tear Droplet Wave Equalizer (straight from the Isaac visual target concept!):
/// Each core floats a glossy hand-inked blue tear droplet (`isaac_tear`) at its live utilization height
/// above a row of small inked tear puddles & faint splash ripples!
private struct IsaacTearWaveCoreStrip: View {
    let values: [Double]

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            let count = max(1, values.count)
            let step = w / CGFloat(count)

            ZStack(alignment: .topLeading) {
                // Faint horizontal cellar guide lines + baseline inked tear puddles
                Canvas { context, size in
                    let ink = Color(red: 0.06, green: 0.04, blue: 0.04)
                    let tearBlue = Color(red: 0.34, green: 0.70, blue: 0.96)
                    let ripple = Color(red: 0.26, green: 0.54, blue: 0.84).opacity(0.28)

                    for gy in [size.height * 0.30, size.height * 0.62] {
                        context.fill(Path(CGRect(x: 0, y: gy, width: size.width, height: 1)), with: .color(Color.white.opacity(0.06)))
                    }

                    // Baseline small tear beads & splash rings
                    let puddleCount = max(16, count * 2)
                    let pStep = size.width / CGFloat(puddleCount)
                    for i in 0..<puddleCount {
                        let px = CGFloat(i) * pStep + pStep * 0.3
                        let py = size.height - 6 + CGFloat((i % 2) * 1)
                        context.fill(Path(ellipseIn: CGRect(x: px - 3, y: py, width: 7, height: 4.5)), with: .color(ink))
                        context.fill(Path(ellipseIn: CGRect(x: px - 1.8, y: py + 1, width: 4.6, height: 2.5)), with: .color(tearBlue))
                    }

                    for (idx, val) in values.enumerated() {
                        let cx = (CGFloat(idx) + 0.5) * step
                        if val > 0.25 {
                            context.stroke(
                                Path(ellipseIn: CGRect(x: cx - 9, y: size.height - 8, width: 18, height: 5)),
                                with: .color(ripple),
                                lineWidth: 1,
                            )
                        }
                    }
                }
                .allowsHitTesting(false)

                // Floating Isaac Tear Droplet sprites elevated by each core's live load!
                ForEach(Array(values.enumerated()), id: \.offset) { idx, rawVal in
                    let val = min(max(rawVal, 0), 1)
                    let cx = (CGFloat(idx) + 0.5) * step
                    let minY: CGFloat = 9
                    let maxY = max(minY, h - 14)
                    let cy = maxY - CGFloat(val) * (maxY - minY)
                    let scale: CGFloat = val > 0.45 ? 1.0 : 0.82

                    PeakmonPixelSprite("isaac_tear", width: 13 * scale, height: 16 * scale)
                        .position(x: cx, y: cy)
                        .allowsHitTesting(false)
                }
            }
        }
    }
}

/// Glowing 3x7 pixel mana-cell grid column matching the Terraria CPU target concept!
private struct TerrariaManaCoreColumn: View {
    let fraction: Double

    var body: some View {
        Canvas { context, size in
            let cols = 3
            let rows = 7
            let gap: CGFloat = 1.5
            let cellW = max(2, (size.width - gap * CGFloat(cols - 1)) / CGFloat(cols))
            let cellH = max(2, (size.height - gap * CGFloat(rows - 1)) / CGFloat(rows))
            let litRows = max(1, Int(round(min(max(fraction, 0), 1) * Double(rows))))

            let dimCell = Color(red: 0.10, green: 0.22, blue: 0.40).opacity(0.45)
            let brightCyan = Color(red: 0.28, green: 0.78, blue: 1.0)
            let hotWhiteCyan = Color(red: 0.70, green: 0.94, blue: 1.0)

            for r in 0..<rows {
                let isLit = r < litRows
                let y = size.height - CGFloat(r + 1) * (cellH + gap) + gap
                let fill = !isLit ? dimCell : (r == litRows - 1 ? hotWhiteCyan : brightCyan)
                for c in 0..<cols {
                    let x = CGFloat(c) * (cellW + gap)
                    context.fill(Path(CGRect(x: x, y: max(0, y), width: cellW, height: cellH)), with: .color(fill))
                }
            }
        }
    }
}

private struct PerCoreSamplerModifier: ViewModifier {
    let reader: PerCoreCPUReader
    @Binding var usage: [Double]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let firstCadence: Duration = .seconds(2)
    private static let cadence: Duration = .seconds(4)
    private static let publishThreshold = 0.01
    private static let easedPublishFrameGap: Duration = .milliseconds(80)
    private static let easedPublishProgress = [0.45, 0.72, 0.90, 1.0]

    func body(content: Content) -> some View {
        content
            .onAppear {
                reader.reset()
                _ = reader.sample()
            }
            .onDisappear {
                reader.reset()
                usage = []
            }
            .task {
                var delay = Self.firstCadence
                while !Task.isCancelled {
                    do {
                        try await Task.sleep(for: delay)
                    } catch {
                        return
                    }
                    guard !Task.isCancelled else { return }
                    delay = Self.cadence

                    let next = await MainActor.run {
                        reader.sample()
                        return reader.averagedSample()
                    }
                    guard !Task.isCancelled else { return }
                    await publish(next)
                }
            }
    }

    private func publish(_ next: [Double]) async {
        let current = await MainActor.run { usage }
        guard !Task.isCancelled, Self.shouldPublish(next, current: current) else { return }

        guard !reduceMotion, !current.isEmpty, current.count == next.count else {
            await MainActor.run {
                if !Task.isCancelled {
                    usage = next
                }
            }
            return
        }

        for (index, progress) in Self.easedPublishProgress.enumerated() {
            if index > 0 {
                do {
                    try await Task.sleep(for: Self.easedPublishFrameGap)
                } catch {
                    return
                }
            }
            guard !Task.isCancelled else { return }
            let frame = Self.interpolate(from: current, to: next, progress: progress)
            await MainActor.run {
                if !Task.isCancelled {
                    usage = frame
                }
            }
        }
    }

    private static func shouldPublish(_ next: [Double], current: [Double]) -> Bool {
        guard !next.isEmpty else { return !current.isEmpty }
        guard next.count == current.count else { return true }
        return zip(next, current).contains { abs($0 - $1) >= publishThreshold }
    }

    private static func interpolate(from current: [Double], to next: [Double], progress: Double) -> [Double] {
        zip(current, next).map { start, end in
            start + (end - start) * progress
        }
    }
}

private struct PerCoreBarChart: View {
    @Environment(\.peakmonTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme

    let values: [Double]
    let tint: Color
    let topology: PerCoreCPUReader.Topology

    var body: some View {
        GeometryReader { proxy in
            let bandGap: CGFloat = topology.efficiencyCores > 0 ? 12 : 0
            let usableWidth = max(0, proxy.size.width - bandGap)
            let perCoreWidth = usableWidth / CGFloat(max(topology.totalCores, 1))
            let eWidth = perCoreWidth * CGFloat(topology.efficiencyCores)
            let pWidth = perCoreWidth * CGFloat(topology.performanceCores)
            let headerH: CGFloat = 15
            let barH = max(12, proxy.size.height - headerH - 4)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: bandGap) {
                    if topology.efficiencyCores > 0 {
                        bandHeader("E", count: topology.efficiencyCores)
                            .frame(width: eWidth, alignment: .leading)
                    }
                    bandHeader("P", count: topology.performanceCores)
                        .frame(width: pWidth, alignment: .leading)
                }
                .frame(height: headerH)

                HStack(spacing: bandGap) {
                    if topology.efficiencyCores > 0 {
                        bars(
                            range: 0..<topology.efficiencyCores,
                            width: eWidth,
                            isPerformance: false,
                            height: barH,
                        )
                    }
                    bars(
                        range: topology.firstPCoreIndex..<topology.totalCores,
                        width: pWidth,
                        isPerformance: true,
                        height: barH,
                    )
                }
            }
        }
    }

    @ViewBuilder
    private func bandHeader(_ label: String, count: Int) -> some View {
        HStack(spacing: 4) {
            Text(LocalizedStringKey(label))
                .font(theme.isPixelArt ? .peakmonPixel(size: 9.5) : .caption2.weight(.semibold))
                .foregroundStyle(theme.isPixelArt ? Color(red: 0.92, green: 0.84, blue: 0.66) : .secondary)
            Text("·")
                .foregroundStyle(.tertiary)
            Text("\(count)")
                .font(theme.isPixelArt ? .peakmonPixel(size: 9.5) : .caption2.monospacedDigit())
                .foregroundStyle(theme.isPixelArt ? Color.white.opacity(0.75) : Color.secondary.opacity(0.7))
        }
    }

    @ViewBuilder
    private func bars(range: Range<Int>, width: CGFloat, isPerformance: Bool, height: CGFloat) -> some View {
        let activeTheme = theme
        let isDark = colorScheme == .dark

        if activeTheme == .terraria {
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(Array(range), id: \.self) { coreIdx in
                    let val = max(0, min(1, coreIdx < values.count ? values[coreIdx] : 0))
                    TerrariaManaCoreColumn(fraction: val)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(width: width, height: height)
        } else if activeTheme == .isaac {
            let slice = range.map { idx in
                max(0, min(1, idx < values.count ? values[idx] : 0))
            }
            IsaacTearWaveCoreStrip(values: slice)
                .frame(width: width, height: height)
        } else {
            Canvas { context, size in
                let spacing: CGFloat = activeTheme == .metro ? 3 : 3.5
                let count = range.count
                guard count > 0, size.width > 0, size.height > 0 else { return }
                let barWidth = max(2, (size.width - spacing * CGFloat(max(count - 1, 0))) / CGFloat(count))

                for (offset, coreIdx) in range.enumerated() {
                    let x = CGFloat(offset) * (barWidth + spacing)
                    let val = max(0, min(1, coreIdx < values.count ? values[coreIdx] : 0))
                    let color = barTint(for: val, isPerformance: isPerformance)
                    let colRect = CGRect(x: x, y: 0, width: barWidth, height: size.height)

                    switch activeTheme {
                    case .liquidGlass:
                        context.fill(Path(roundedRect: colRect, cornerRadius: 2), with: .color(Color.primary.opacity(0.08)))
                        let fillH = max(2, size.height * CGFloat(val))
                        let fillRect = CGRect(x: x, y: size.height - fillH, width: barWidth, height: fillH)
                        context.fill(Path(roundedRect: fillRect, cornerRadius: 2), with: .color(color))

                    case .minecraft:
                        let slotShadow = Color(red: 0.06, green: 0.04, blue: 0.03)
                        let slotWell = Color(red: 0.16, green: 0.11, blue: 0.08)
                        let slotRim = Color.white.opacity(0.22)
                        context.fill(Path(colRect), with: .color(slotShadow))
                        context.fill(Path(CGRect(x: colRect.minX, y: colRect.maxY - 1.5, width: colRect.width, height: 1.5)), with: .color(slotRim))
                        context.fill(Path(CGRect(x: colRect.maxX - 1.5, y: colRect.minY, width: 1.5, height: colRect.height)), with: .color(slotRim))

                        let inner = colRect.insetBy(dx: 1.5, dy: 1.5)
                        if inner.width > 1, inner.height > 1 {
                            context.fill(Path(inner), with: .color(slotWell))
                            let step: CGFloat = 4.5
                            let blockH: CGFloat = 3.2
                            let totalBlocks = max(1, Int(floor(inner.height / step)))
                            let litBlocks = val <= 0.02 ? 1 : max(1, Int(ceil(Double(totalBlocks) * val)))
                            let baseColor = val >= 0.78
                                ? Color(red: 1.0, green: 0.26, blue: 0.16)
                                : (isPerformance
                                    ? Color(red: 0.94, green: 0.24, blue: 0.18)
                                    : Color(red: 0.36, green: 0.88, blue: 0.28))
                            let capColor = isPerformance
                                ? Color(red: 1.0, green: 0.78, blue: 0.30)
                                : Color(red: 0.72, green: 1.0, blue: 0.56)

                            for b in 0..<litBlocks {
                                let by = inner.maxY - CGFloat(b + 1) * step + (step - blockH)
                                let bRect = CGRect(x: inner.minX + 0.5, y: max(inner.minY, by), width: max(1, inner.width - 1), height: blockH)
                                context.fill(Path(bRect), with: .color(b == litBlocks - 1 ? capColor : baseColor))
                            }
                        }

                    case .terraria, .isaac:
                        break

                    case .metro:
                        let track = isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.08)
                        context.fill(Path(colRect), with: .color(track))
                        let fillH = max(2, size.height * CGFloat(val))
                        let fillRect = CGRect(x: x, y: size.height - fillH, width: barWidth, height: fillH)
                        context.fill(Path(fillRect), with: .color(color))
                    }
                }
            }
            .frame(width: width, height: height)
        }
    }

    private func barTint(for value: Double, isPerformance: Bool) -> Color {
        if value >= 0.9 { return .red }
        if value >= 0.7 { return .yellow }
        return isPerformance ? tint : tint.opacity(0.55)
    }
}
