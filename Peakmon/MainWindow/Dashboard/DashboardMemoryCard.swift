//
//  DashboardMemoryCard.swift
//  Peakmon
//
//  Memory panel for the unified dashboard — upgraded with PeakmonPixel
//  bitmap typography, Minecraft 10-icon Iron Armor HUD meter, and
//  unclipped Swap-aware composition layout!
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
        default: theme.isPixelArt ? Color(red: 0.42, green: 0.94, blue: 0.48) : .primary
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
        VStack(alignment: .leading, spacing: dashboardSummarySpacing) {
            HStack(alignment: .firstTextBaseline, spacing: dashboardHeadlineUnitSpacing) {
                Text(DashboardFormatting.bytesHeadline(used))
                    .peakmonHeroNumber(size: dashboardHeadlineNumberSize)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                Text("Used")
                    .font(theme.isPixelArt
                          ? .peakmonPixel(size: 12)
                          : .subheadline.weight(theme == .metro ? .light : .semibold))
                    .foregroundStyle(.secondary)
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
                    .foregroundStyle(.secondary)
                Text("·")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(LocalizedStringKey(pressureLabel))
                    .font(theme.isPixelArt ? .peakmonPixel(size: 10) : .caption)
                    .foregroundStyle(.secondary)

                Spacer(minLength: 4)

                // Minecraft 10-icon Iron Armor Bar reflecting live Memory occupancy!
                if theme == .minecraft {
                    ViewThatFits(in: .horizontal) {
                        PeakmonPixelMeterIcons(
                            fullSprite: "mc_armor_full",
                            emptySprite: "mc_armor_empty",
                            count: 10,
                            fraction: usedPercent / 100.0,
                            iconWidth: 11,
                            iconHeight: 11,
                            spacing: 1.5,
                        )
                        PeakmonPixelMeterIcons(
                            fullSprite: "mc_armor_full",
                            emptySprite: "mc_armor_empty",
                            count: 6,
                            fraction: usedPercent / 100.0,
                            iconWidth: 11,
                            iconHeight: 11,
                            spacing: 1.5,
                        )
                    }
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
                breakdownRow(label: "Wired", value: wired, fraction: wired / denom, color: theme.isPixelArt ? Color(hex: "#4EA8FF") ?? .cyan : .indigo)
                breakdownRow(label: "Compressed", value: compressed, fraction: compressed / denom, color: theme.isPixelArt ? Color(hex: "#E066FF") ?? .pink : .purple)
                breakdownRow(label: "App + cache", value: other, fraction: other / denom, color: tint)
                if swap > 0 {
                    breakdownRow(label: "Swap on disk", value: swap, fraction: min(1, swap / denom), color: Color(hex: "#FF9F2E") ?? .orange)
                }
            }
        }
        .padding(.top, theme.isPixelArt ? 5 : dashboardDetailTopPadding)
    }

    private func breakdownRow(label: String, value: Double, fraction: Double, color: Color) -> some View {
        HStack(spacing: 8) {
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
                case .metro:
                    Rectangle().fill(color).frame(width: 8, height: 8)
                }
            }
            Text(LocalizedStringKey(label))
                .font(theme.isPixelArt
                      ? .peakmonPixel(size: 10)
                      : .caption.weight(.medium))
                .shadow(color: theme.isPixelArt ? .black.opacity(0.85) : .clear, radius: 0, x: 1, y: 1)
                .frame(width: 92, alignment: .leading)
                .lineLimit(1)

            if theme.isPixelArt {
                ProportionalBarView(
                    fraction: fraction,
                    color: color,
                    height: 5,
                    showsOrnateCrest: false,
                )
            }

            Text(DashboardFormatting.bytesShort(value))
                .font(theme.isPixelArt
                      ? .peakmonPixel(size: 10)
                      : .caption.monospacedDigit())
                .foregroundStyle(theme.isPixelArt ? Color.white : Color.primary)
                .shadow(color: theme.isPixelArt ? .black.opacity(0.85) : .clear, radius: 0, x: 1, y: 1)
                .frame(minWidth: 52, maxWidth: theme.isPixelArt ? 64 : .infinity, alignment: .trailing)
                .lineLimit(1)
        }
    }
}
