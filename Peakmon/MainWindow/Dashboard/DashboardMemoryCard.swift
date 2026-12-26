//
//  DashboardMemoryCard.swift
//  Peakmon
//
//  Memory panel for the unified dashboard across all 5 visual themes,
//  including full-bleed Royal Purple Windows 8 Metro Live Tiles!
//

import PeakmonCore
import PeakmonUI
import SwiftUI

struct DashboardMemoryCard: View {
    @Environment(MetricsStore.self) private var store
    @Environment(\.cardSettings) private var cardSettings
    @Environment(\.peakmonTheme) private var theme

    private var tint: Color { cardSettings.tint(.memory) }

    private var used: Double { store.value(for: .memoryUsed) }
    private var usedPercent: Double { store.value(for: .memoryUsedPercent) }
    private var wired: Double { store.value(for: .memoryWired) }
    private var compressed: Double { store.value(for: .memoryCompressed) }
    private var swap: Double { store.value(for: .memorySwapUsed) }

    private var pressureLevel: Int? {
        return store.latest(for: .memoryPressureLevel).map { Int($0.value) }
    }

    private var pressureTint: Color {
        switch pressureLevel {
        case 2: .yellow
        case 4, 8: .red
        default: theme.isPixelArt ? Color(red: 0.42, green: 0.94, blue: 0.48) : (theme == .metro ? .white : .primary)
        }
    }

    private var pressureLabel: String {
        switch pressureLevel {
        case 2: "Warning"
        case 4: "Urgent"
        case 8: "Critical"
        default: "Normal"
        }
    }

    var body: some View {
        DashboardMetricCard(
            title: "Memory",
            systemImage: "memorychip",
            tint: tint,
            isEmphasized: true,
            hudMeterFraction: usedPercent / 100.0,
            headline: { summary },
            detail: { byteBreakdown },
        )
    }

    // MARK: - Summary

    private var summary: some View {
        let onMetro = theme == .metro
        return VStack(alignment: .leading, spacing: dashboardSummarySpacing) {
            HStack(alignment: .firstTextBaseline, spacing: dashboardHeadlineUnitSpacing) {
                Text(DashboardFormatting.bytesHeadline(used))
                    .peakmonHeroNumber(size: dashboardHeadlineNumberSize)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                Text("Used")
                    .font(theme.isPixelArt
                          ? .peakmonPixel(size: 12)
                          : .subheadline.weight(onMetro ? .light : .semibold))
                    .foregroundStyle(onMetro ? Color.white.opacity(0.82) : .secondary)
                    .shadow(color: theme.isPixelArt ? .black.opacity(0.85) : .clear, radius: 0, x: 1, y: 1)
            }
            .lineLimit(1)

            HStack(spacing: 5) {
                Text(String(format: "%.0f%%", usedPercent))
                    .font(theme.isPixelArt
                          ? .peakmonPixel(size: 10.5)
                          : .caption.monospacedDigit().weight(.semibold))
                    .foregroundStyle(pressureTint)
                    .shadow(color: theme.isPixelArt ? .black.opacity(0.85) : .clear, radius: 0, x: 1, y: 1)
                Text("Used")
                    .font(theme.isPixelArt ? .peakmonPixel(size: 10) : .caption)
                    .foregroundStyle(onMetro ? Color.white.opacity(0.78) : .secondary)
                Text("·")
                    .font(.caption)
                    .foregroundStyle(onMetro ? Color.white.opacity(0.65) : .secondary)
                Text(LocalizedStringKey(pressureLabel))
                    .font(theme.isPixelArt ? .peakmonPixel(size: 10) : .caption)
                    .foregroundStyle(onMetro ? Color.white.opacity(0.88) : .secondary)

                Spacer(minLength: 4)

                if theme == .minecraft {
                    PeakmonPixelMeterIcons(
                        fullSprite: "mc_armor_full",
                        emptySprite: "mc_armor_empty",
                        count: 10,
                        fraction: usedPercent / 100.0,
                        iconWidth: 11,
                        iconHeight: 11,
                        spacing: 1.5,
                    )
                    .equatable()
                } else if theme == .isaac {
                    IsaacMixedHeartMeter(count: 7, fraction: usedPercent / 100.0)
                        .equatable()
                }
            }
        }
    }

    // MARK: - Detail

    private var byteBreakdown: some View {
        let denom = max(used, 1)
        let other = max(0, used - wired - compressed)
        return VStack(alignment: .leading, spacing: 5) {
            DashboardSectionLabel(title: "Composition")

            VStack(spacing: 5) {
                breakdownRow(
                    label: "Wired",
                    value: wired,
                    fraction: wired / denom,
                    color: theme.isPixelArt ? Color(hex: "#4EA8FF") ?? .cyan : .indigo,
                    isaacSprite: "isaac_key",
                )
                breakdownRow(
                    label: "Compressed",
                    value: compressed,
                    fraction: compressed / denom,
                    color: theme.isPixelArt ? Color(hex: "#E066FF") ?? .pink : .purple,
                    isaacSprite: "isaac_bomb",
                )
                breakdownRow(
                    label: "App + cache",
                    value: other,
                    fraction: other / denom,
                    color: tint,
                    isaacSprite: "isaac_chest",
                )
                if swap > 0 {
                    breakdownRow(
                        label: "Swap on disk",
                        value: swap,
                        fraction: min(1, swap / denom),
                        color: Color(hex: "#FF9F2E") ?? .orange,
                        isaacSprite: "isaac_coin",
                    )
                }
            }
        }
        .padding(.top, theme.isPixelArt ? 5 : dashboardDetailTopPadding)
    }

    private func breakdownRow(
        label: String,
        value: Double,
        fraction: Double,
        color: Color,
        isaacSprite: String,
    ) -> some View {
        let onMetro = theme == .metro
        return HStack(spacing: 8) {
            Group {
                switch theme {
                case .liquidGlass:
                    Circle().fill(color).frame(width: 8, height: 8)
                case .minecraft:
                    Rectangle().fill(color).frame(width: 8, height: 8)
                        .overlay { Rectangle().stroke(Color.black.opacity(0.85), lineWidth: 1) }
                case .terraria:
                    Rectangle().fill(color).frame(width: 7, height: 7)
                        .rotationEffect(.degrees(45))
                case .isaac:
                    PeakmonPixelSprite(isaacSprite, width: 13, height: 11)
                case .metro:
                    Rectangle().fill(Color.white).frame(width: 6, height: 6)
                }
            }
            Text(LocalizedStringKey(label))
                .font(theme.isPixelArt
                      ? .peakmonPixel(size: 10)
                      : .caption.weight(.medium))
                .foregroundStyle(onMetro ? Color.white.opacity(0.88) : .primary)
                .shadow(color: theme.isPixelArt ? .black.opacity(0.85) : .clear, radius: 0, x: 1, y: 1)
                .frame(width: 92, alignment: .leading)
                .lineLimit(1)

            if theme != .liquidGlass {
                ProportionalBarView(
                    fraction: fraction,
                    color: onMetro ? .white : color,
                    height: 5,
                    showsOrnateCrest: false,
                )
            }

            Text(DashboardFormatting.bytesShort(value))
                .font(theme.isPixelArt
                      ? .peakmonPixel(size: 10)
                      : .caption.monospacedDigit())
                .foregroundStyle(theme.usesDarkWorldCanvas ? Color.white : Color.primary)
                .shadow(color: theme.isPixelArt ? .black.opacity(0.85) : .clear, radius: 0, x: 1, y: 1)
                .frame(minWidth: 52, maxWidth: theme != .liquidGlass ? 64 : .infinity, alignment: .trailing)
                .lineLimit(1)
        }
    }
}

/// Single-Canvas Equatable mixed Red Heart + Soul Heart meter (quantized to `litCount` so sub-unit fluctuations skip redraws!).
private struct IsaacMixedHeartMeter: View, Equatable {
    let count: Int
    let litCount: Int

    init(count: Int, fraction: Double) {
        let clamped = min(max(fraction, 0), 1)
        self.count = count
        self.litCount = Int((clamped * Double(count)).rounded())
    }

    var body: some View {
        let redCG = PeakmonThemeAssets.cgImage("isaac_heart_red")
        let soulCG = PeakmonThemeAssets.cgImage("isaac_heart_soul")
        let emptyCG = PeakmonThemeAssets.cgImage("isaac_heart_empty")
        let iw: CGFloat = 13
        let ih: CGFloat = 12
        let sp: CGFloat = 2
        let totalW = CGFloat(max(0, count)) * iw + CGFloat(max(0, count - 1)) * sp
        let n = count
        let lit = litCount

        Canvas(rendersAsynchronously: false) { context, _ in
            context.withCGContext { cg in
                cg.interpolationQuality = .none
                for idx in 0..<n {
                    let cgImg: CGImage? = if idx < lit {
                        idx >= n - 2 ? soulCG : redCG
                    } else {
                        emptyCG
                    }
                    guard let cgImg else { continue }
                    let x = CGFloat(idx) * (iw + sp)
                    PeakmonThemeAssets.drawTile(cgImg, in: cg, rect: CGRect(x: x, y: 0, width: iw, height: ih))
                }
            }
        }
        .frame(width: totalW, height: ih)
    }
}
