//
//  MemoryCard.swift
//  Peakmon
//
//  Popover memory status card: current utilisation, used capacity,
//  and the kernel pressure band.
//

import PeakmonCore
import PeakmonUI
import SwiftUI

struct MemoryCard: View {
    @Environment(MetricsStore.self) private var store
    @Environment(\.cardSettings) private var cardSettings
    @Environment(\.peakmonTheme) private var theme

    private var tint: Color { cardSettings.tint(.memory) }
    private var used: Double { store.value(for: .memoryUsed) }
    private var usedPercent: Double { store.value(for: .memoryUsedPercent) }

    private var pressureLevel: Int? {
        store.latest(for: .memoryPressureLevel).map { Int($0.value) }
    }

    private var pressureStateTint: Color {
        switch pressureLevel {
        case 2: .yellow
        case 4, 8: .red
        default: .green
        }
    }

    private var usedValueTint: Color {
        pressureLevel == nil || pressureLevel == 1 ? .primary : pressureStateTint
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
        DashboardCardTemplate(
            title: "Memory",
            systemImage: "memorychip",
            tint: tint,
            accessory: {
                Text("\(usedPercent, specifier: "%.0f")%")
                    .peakmonHeroNumber(size: 18)
            },
            body: {
                memoryStatus
            },
        )
        .animation(.smooth, value: pressureLevel ?? 1)
    }

    private var memoryStatus: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(DashboardFormatting.bytes(used))
                    .font(theme.isPixelArt ? .peakmonPixel(size: 13.5) : .title3.monospacedDigit().weight(.semibold))
                    .foregroundStyle(tint)
                    .shadow(color: theme.isPixelArt ? .black.opacity(0.85) : .clear, radius: 0, x: 1, y: 1)
                Text("used")
                    .font(theme.isPixelArt ? .peakmonPixel(size: 9.5) : .caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 7) {
                Text("Pressure")
                    .font(theme.isPixelArt ? .peakmonPixel(size: 9.5) : .caption)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 8)
                Group {
                    if theme.usesSharpGeometry {
                        Rectangle().fill(pressureStateTint).frame(width: 8, height: 8)
                    } else {
                        Circle().fill(pressureStateTint).frame(width: 8, height: 8)
                    }
                }
                Text(LocalizedStringKey(pressureLabel))
                    .font(theme.isPixelArt ? .peakmonPixel(size: 11) : .callout.weight(.semibold))
                    .foregroundStyle(usedValueTint)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }
}
