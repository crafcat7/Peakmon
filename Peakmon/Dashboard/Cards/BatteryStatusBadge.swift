//
//  BatteryStatusBadge.swift
//  Peakmon
//
//  A compact badge that surfaces the current `BatteryPowerSource`
//  next to the battery percentage, styled across Liquid Glass,
//  pixel-art dungeon themes, and Windows 8 Metro Live Tiles.
//

import PeakmonCore
import PeakmonUI
import SwiftUI

struct BatteryStatusBadge: View {
    @Environment(\.peakmonTheme) private var theme
    @Environment(\.peakmonMetroIsLiveTile) private var metroIsLiveTile

    let source: BatteryPowerSource
    let tint: Color

    private var onMetroLiveTile: Bool {
        theme == .metro && metroIsLiveTile
    }

    var body: some View {
        let radius = theme.usesSharpGeometry ? 0.0 : 99.0
        ViewThatFits(in: .horizontal) {
            iconAndLabel
            iconOnly
        }
        .foregroundStyle(foregroundColor)
        .background(backgroundColor, in: .rect(cornerRadius: radius))
        .overlay {
            RoundedRectangle(cornerRadius: radius)
                .stroke(borderColor, lineWidth: theme.usesSharpGeometry ? 1.2 : 0.5)
        }
        .help(source.displayLabel)
    }

    private var iconAndLabel: some View {
        HStack(spacing: 4) {
            Image(systemName: source.systemImage)
                .font(.system(size: 10, weight: .semibold))
            Text(LocalizedStringKey(source.displayLabel))
                .font(theme.isPixelArt ? .peakmonPixel(size: 9) : .system(size: 10, weight: .semibold))
                .textCase(theme == .metro ? .lowercase : nil)
                .fixedSize()
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
    }

    private var iconOnly: some View {
        Image(systemName: source.systemImage)
            .font(.system(size: 10, weight: .semibold))
            .padding(.horizontal, 5)
            .padding(.vertical, 3)
    }

    private var foregroundColor: Color {
        if onMetroLiveTile {
            return .white
        }
        return switch source {
        case .charging: tint
        case .acPlugged: .secondary
        case .onBattery: .secondary
        }
    }

    private var backgroundColor: Color {
        if onMetroLiveTile {
            return Color.white.opacity(0.16)
        }
        return switch source {
        case .charging: tint.opacity(0.18)
        case .acPlugged: Color.gray.opacity(0.12)
        case .onBattery: Color.gray.opacity(0.10)
        }
    }

    private var borderColor: Color {
        if onMetroLiveTile {
            return Color.white.opacity(0.75)
        }
        return switch source {
        case .charging: tint.opacity(0.45)
        case .acPlugged: Color.gray.opacity(0.25)
        case .onBattery: Color.gray.opacity(0.20)
        }
    }
}
