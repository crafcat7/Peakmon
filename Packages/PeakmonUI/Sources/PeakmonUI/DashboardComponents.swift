//
//  DashboardComponents.swift
//  PeakmonUI
//
//  Shared UI primitives used across multiple dashboard cards,
//  upgraded with PeakmonPixel bitmap typography, Minecraft 18-segment
//  XP bars, Terraria ruby-crested boss health gauges, Binding of Isaac
//  hand-inked skull Boss Health Bars, and authentic Windows 8 / Windows
//  Phone pure-white segmented Metro Live Tile gauges!
//

import SwiftUI

// MARK: - MetricChipView

public struct MetricChipView: View {
    @Environment(\.peakmonTheme) private var theme
    @Environment(\.peakmonMetroIsLiveTile) private var metroIsLiveTile

    let label: String
    let value: String
    let color: Color
    let arrow: String?

    public init(label: String, value: String, color: Color) {
        self.label = label
        self.value = value
        self.color = color
        self.arrow = nil
    }

    public init(label: String, value: String, color: Color, arrow: String) {
        self.label = label
        self.value = value
        self.color = color
        self.arrow = arrow
    }

    private var effectiveChipColor: Color {
        (theme == .metro && metroIsLiveTile) ? Color.white : color
    }

    public var body: some View {
        let onLiveTile = theme == .metro && metroIsLiveTile
        HStack(spacing: 4) {
            if let arrow {
                Image(systemName: arrow)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(effectiveChipColor)
            } else {
                markerDot
            }
            Text(LocalizedStringKey(label))
                .font(theme.isPixelArt ? .peakmonPixel(size: 10.5) : .caption)
                .foregroundStyle(onLiveTile ? Color.white.opacity(0.78) : .secondary)
            Text(value)
                .font(theme.isPixelArt
                      ? .peakmonPixel(size: 10.5)
                      : .caption.monospacedDigit().weight(.medium))
                .foregroundStyle((theme.isPixelArt || onLiveTile) ? Color.white : Color.primary)
                .shadow(color: theme.isPixelArt ? .black.opacity(0.85) : .clear, radius: 0, x: 1, y: 1)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .lineLimit(1)
    }

    @ViewBuilder
    private var markerDot: some View {
        switch theme {
        case .liquidGlass:
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
        case .minecraft:
            Rectangle()
                .fill(color)
                .frame(width: 7, height: 7)
                .overlay {
                    Rectangle().stroke(Color.black.opacity(0.75), lineWidth: 1)
                }
        case .terraria:
            Rectangle()
                .fill(color)
                .frame(width: 6, height: 6)
                .rotationEffect(.degrees(45))
        case .isaac:
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
                .overlay {
                    Circle().stroke(Color(red: 0.06, green: 0.04, blue: 0.04), lineWidth: 1.5)
                }
        case .metro:
            Rectangle()
                .fill(effectiveChipColor)
                .frame(width: 6, height: 6)
        }
    }
}

// MARK: - FooterStatView

public struct FooterStatView: View {
    @Environment(\.peakmonTheme) private var theme
    @Environment(\.peakmonMetroIsLiveTile) private var metroIsLiveTile

    let title: String
    let value: String
    let color: Color
    let arrow: String?

    public init(title: String, value: String, color: Color) {
        self.title = title
        self.value = value
        self.color = color
        self.arrow = nil
    }

    public init(title: String, value: String, color: Color, arrow: String) {
        self.title = title
        self.value = value
        self.color = color
        self.arrow = arrow
    }

    public var body: some View {
        let onLiveTile = theme == .metro && metroIsLiveTile
        let valueColor = onLiveTile ? Color.white : color
        VStack(alignment: .leading, spacing: 3) {
            Text(LocalizedStringKey(title))
                .font(theme.isPixelArt ? .peakmonPixel(size: 9.5) : .caption)
                .foregroundStyle(onLiveTile ? Color.white.opacity(0.74) : .secondary)
                .textCase(theme == .metro ? .lowercase : nil)
            HStack(spacing: 4) {
                if let arrow {
                    Image(systemName: arrow)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(valueColor)
                }
                Text(value)
                    .font(theme.isPixelArt
                          ? .peakmonPixel(size: 12)
                          : .callout.monospacedDigit().weight(theme == .metro ? .regular : .medium))
                    .foregroundStyle(valueColor)
                    .shadow(color: theme.isPixelArt ? .black.opacity(0.9) : .clear, radius: 0, x: 1.5, y: 1.5)
            }
        }
    }
}

// MARK: - ProportionalBarView

public struct ProportionalBarView: View {
    @Environment(\.peakmonTheme) private var theme

    let fraction: Double
    let color: Color
    let height: CGFloat
    let backgroundOpacity: Double
    let showsOrnateCrest: Bool

    public init(
        fraction: Double,
        color: Color,
        height: CGFloat = 6,
        backgroundOpacity: Double = 0.18,
        showsOrnateCrest: Bool = true,
    ) {
        self.fraction = fraction
        self.color = color
        self.height = height
        self.backgroundOpacity = backgroundOpacity
        self.showsOrnateCrest = showsOrnateCrest
    }

    private var effectiveHeight: CGFloat {
        switch theme {
        case .liquidGlass: height
        case .minecraft: max(height + 3, 9)
        case .terraria, .isaac: max(height + 4, 10)
        case .metro: max(height + 2, 8)
        }
    }

    public var body: some View {
        PeakmonMultiSegmentBarView(
            segments: [.init(fraction: min(max(fraction, 0), 1), color: color)],
            trackColor: color.opacity(backgroundOpacity),
            height: height,
            showsOrnateCrest: showsOrnateCrest && height >= 5.5,
        )
        .frame(height: effectiveHeight)
    }
}

// MARK: - PeakmonMultiSegmentBarView

public struct PeakmonMultiSegmentBarView: View {
    @Environment(\.peakmonTheme) private var theme
    @Environment(\.peakmonCardRole) private var cardRole
    @Environment(\.peakmonMetroIsLiveTile) private var metroIsLiveTile

    public struct Segment: Sendable {
        public let fraction: Double
        public let color: Color

        public init(fraction: Double, color: Color) {
            self.fraction = fraction
            self.color = color
        }
    }

    let segments: [Segment]
    let trackColor: Color
    let height: CGFloat
    let showsOrnateCrest: Bool

    public init(
        segments: [Segment],
        trackColor: Color = Color.secondary.opacity(0.22),
        height: CGFloat = 6,
        showsOrnateCrest: Bool = true,
    ) {
        self.segments = segments
        self.trackColor = trackColor
        self.height = height
        self.showsOrnateCrest = showsOrnateCrest
    }

    private var effectiveHeight: CGFloat {
        switch theme {
        case .liquidGlass: height
        case .minecraft: max(height + 3, 9)
        case .terraria, .isaac: max(height + 4, 10)
        case .metro: max(height + 2, 8)
        }
    }

    public var body: some View {
        let activeTheme = theme
        let onLiveTile = metroIsLiveTile

        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size)
            guard rect.width > 4, rect.height > 2 else { return }

            switch activeTheme {
            case .liquidGlass:
                var clipCtx = context
                clipCtx.clip(to: Capsule().path(in: rect))
                clipCtx.fill(Path(rect), with: .color(trackColor))
                var cursorX: CGFloat = 0
                for seg in segments {
                    let w = max(0, min(rect.width - cursorX, rect.width * CGFloat(max(0, seg.fraction))))
                    if w > 0 {
                        clipCtx.fill(Path(CGRect(x: cursorX, y: 0, width: w, height: rect.height)), with: .color(seg.color))
                        cursorX += w
                    }
                }

            case .minecraft:
                let outer = Color(red: 0.04, green: 0.04, blue: 0.05)
                let trough = Color(red: 0.11, green: 0.12, blue: 0.14)
                context.fill(Path(rect), with: .color(outer))
                let inner = rect.insetBy(dx: 1.5, dy: 1.5)
                guard inner.width > 2, inner.height > 1 else { return }
                context.fill(Path(inner), with: .color(trough))
                context.fill(
                    Path(CGRect(x: inner.minX, y: inner.minY, width: inner.width, height: 1)),
                    with: .color(Color.black.opacity(0.55)),
                )

                var cursorX = inner.minX
                for seg in segments {
                    let w = max(0, min(inner.maxX - cursorX, inner.width * CGFloat(max(0, seg.fraction))))
                    if w > 0.5 {
                        let r = CGRect(x: cursorX, y: inner.minY, width: w, height: inner.height)
                        context.fill(Path(r), with: .color(seg.color))
                        context.fill(
                            Path(CGRect(x: r.minX, y: r.minY, width: r.width, height: min(1.5, r.height * 0.35))),
                            with: .color(Color.white.opacity(0.45)),
                        )
                        context.fill(
                            Path(CGRect(x: r.minX, y: r.maxY - 1, width: r.width, height: 1)),
                            with: .color(Color.black.opacity(0.35)),
                        )
                        cursorX += w
                    }
                }

                let cellCount = max(8, min(20, Int(inner.width / 12)))
                let cellStep = inner.width / CGFloat(cellCount)
                for idx in 1..<cellCount {
                    let x = inner.minX + CGFloat(idx) * cellStep
                    context.fill(
                        Path(CGRect(x: x, y: inner.minY, width: 1.5, height: inner.height)),
                        with: .color(outer.opacity(0.80)),
                    )
                }

            case .terraria:
                let ink = Color(red: 0.05, green: 0.04, blue: 0.13)
                let gold = Color(red: 0.94, green: 0.75, blue: 0.30)
                let trough = Color(red: 0.07, green: 0.10, blue: 0.22)

                let barShape = VoxelNotchedRectShape(notch: 2.0)
                context.fill(barShape.path(in: rect), with: .color(ink))
                let goldRect = rect.insetBy(dx: 1, dy: 1)
                context.fill(barShape.path(in: goldRect), with: .color(gold))
                let inner = rect.insetBy(dx: 2.2, dy: 2.2)
                guard inner.width > 2, inner.height > 1 else { return }
                context.fill(Path(inner), with: .color(trough))

                var cursorX = inner.minX
                for seg in segments {
                    let w = max(0, min(inner.maxX - cursorX, inner.width * CGFloat(max(0, seg.fraction))))
                    if w > 0.5 {
                        let r = CGRect(x: cursorX, y: inner.minY, width: w, height: inner.height)
                        context.fill(Path(r), with: .color(seg.color))
                        context.fill(
                            Path(CGRect(x: r.minX, y: r.minY, width: r.width, height: min(1.5, r.height * 0.35))),
                            with: .color(Color.white.opacity(0.58)),
                        )
                        cursorX += w
                    }
                }

            case .isaac:
                let ink = Color(red: 0.06, green: 0.04, blue: 0.04)
                let trough = Color(red: 0.14, green: 0.11, blue: 0.10)
                let barShape = IsaacWobblyRectShape(seed: 29, amplitude: 0.55)
                context.fill(barShape.path(in: rect), with: .color(ink))
                let inner = rect.insetBy(dx: 2.0, dy: 2.0)
                guard inner.width > 2, inner.height > 1 else { return }
                context.fill(Path(inner), with: .color(trough))

                var cursorX = inner.minX
                for seg in segments {
                    let w = max(0, min(inner.maxX - cursorX, inner.width * CGFloat(max(0, seg.fraction))))
                    if w > 0.5 {
                        let r = CGRect(x: cursorX, y: inner.minY, width: w, height: inner.height)
                        context.fill(Path(r), with: .color(seg.color))
                        context.fill(
                            Path(CGRect(x: r.minX, y: r.minY, width: r.width, height: min(1.8, r.height * 0.36))),
                            with: .color(Color.white.opacity(0.42)),
                        )
                        context.fill(
                            Path(CGRect(x: r.minX, y: r.maxY - 1, width: r.width, height: 1)),
                            with: .color(Color.black.opacity(0.36)),
                        )
                        cursorX += w
                    }
                }

                let cellCount = max(6, min(14, Int(inner.width / 22)))
                let cellStep = inner.width / CGFloat(cellCount)
                for idx in 1..<cellCount {
                    let x = inner.minX + CGFloat(idx) * cellStep
                    context.fill(
                        Path(CGRect(x: x, y: inner.minY, width: 2.0, height: inner.height)),
                        with: .color(ink.opacity(0.82)),
                    )
                }

            case .metro:
                // Authentic Windows 8 / Windows Phone Segmented White Block Gauge on Live Tiles!
                if onLiveTile {
                    let totalFrac = min(1.0, max(0.0, segments.reduce(0) { $0 + max(0, $1.fraction) }))
                    let firstFrac = min(totalFrac, max(0, segments.first?.fraction ?? totalFrac))
                    let blocks = max(10, min(28, Int(rect.width / 8.5)))
                    let gap: CGFloat = 2.0
                    let blockW = max(2.0, (rect.width - gap * CGFloat(blocks - 1)) / CGFloat(blocks))
                    let litPrimary = Int((firstFrac * Double(blocks)).rounded())
                    let litTotal = Int((totalFrac * Double(blocks)).rounded())

                    for b in 0..<blocks {
                        let bx = CGFloat(b) * (blockW + gap)
                        let fill: Color = if b < litPrimary {
                            Color.white
                        } else if b < litTotal {
                            Color.white.opacity(0.68)
                        } else {
                            Color.white.opacity(0.20)
                        }
                        context.fill(Path(CGRect(x: bx, y: 0, width: blockW, height: rect.height)), with: .color(fill))
                    }
                } else {
                    context.fill(Path(rect), with: .color(Color.white.opacity(0.14)))
                    var cursorX: CGFloat = 0
                    for seg in segments {
                        let w = max(0, min(rect.width - cursorX, rect.width * CGFloat(max(0, seg.fraction))))
                        if w > 0 {
                            context.fill(Path(CGRect(x: cursorX, y: 0, width: w, height: rect.height)), with: .color(seg.color))
                            cursorX += w
                        }
                    }
                }
            }
        }
        .frame(height: effectiveHeight)
        .overlay {
            if theme == .terraria, showsOrnateCrest, height >= 5.5 {
                ZStack {
                    PeakmonPixelSprite("tr_bar_crest", width: 20, height: 7)
                        .offset(y: -(effectiveHeight * 0.5 + 2.5))
                    PeakmonPixelSprite("tr_bar_crest", width: 20, height: 7, flipY: true)
                        .offset(y: effectiveHeight * 0.5 + 2.5)
                }
                .allowsHitTesting(false)
            } else if theme == .isaac, showsOrnateCrest, height >= 5.5, cardRole == .gpu {
                GeometryReader { proxy in
                    let totalFrac = min(max(segments.reduce(0) { $0 + max(0, $1.fraction) }, 0.06), 0.94)
                    PeakmonPixelSprite("isaac_skull", size: 17)
                        .position(x: proxy.size.width * CGFloat(totalFrac), y: proxy.size.height * 0.5)
                }
                .allowsHitTesting(false)
            }
        }
    }
}

// MARK: - LabeledBarRow

public struct LabeledBarRow: View {
    @Environment(\.peakmonTheme) private var theme
    @Environment(\.peakmonMetroIsLiveTile) private var metroIsLiveTile

    let label: String
    let value: String
    let fraction: Double
    let color: Color
    let labelWidth: CGFloat
    let valueWidth: CGFloat
    let barHeight: CGFloat

    public init(
        label: String,
        value: String,
        fraction: Double,
        color: Color,
        labelWidth: CGFloat = 70,
        valueWidth: CGFloat = 72,
        barHeight: CGFloat = 6,
    ) {
        self.label = label
        self.value = value
        self.fraction = fraction
        self.color = color
        self.labelWidth = labelWidth
        self.valueWidth = valueWidth
        self.barHeight = barHeight
    }

    public var body: some View {
        let onLiveTile = theme == .metro && metroIsLiveTile
        HStack(spacing: 10) {
            Text(LocalizedStringKey(label))
                .font(theme.isPixelArt
                      ? .peakmonPixel(size: 10)
                      : .caption.weight(.medium))
                .foregroundStyle(onLiveTile ? Color.white.opacity(0.86) : .primary)
                .shadow(color: theme.isPixelArt ? .black.opacity(0.85) : .clear, radius: 0, x: 1, y: 1)
                .frame(width: labelWidth, alignment: .leading)
            ProportionalBarView(
                fraction: fraction,
                color: color,
                height: barHeight,
                showsOrnateCrest: false,
            )
            Text(value)
                .font(theme.isPixelArt
                      ? .peakmonPixel(size: 10)
                      : .caption.monospacedDigit())
                .foregroundStyle(onLiveTile ? Color.white : .primary)
                .shadow(color: theme.isPixelArt ? .black.opacity(0.85) : .clear, radius: 0, x: 1, y: 1)
                .frame(width: valueWidth, alignment: .trailing)
        }
    }
}
