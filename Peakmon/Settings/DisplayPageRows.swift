//
//  DisplayPageRows.swift
//  Peakmon
//
//  Row views used by the Display settings page, styled via PeakmonStylizedControls.
//

import PeakmonUI
import SwiftUI

struct ChartSeriesRow: View {
    let series: [ChartSeries]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "chart.xyaxis.line")
                    .foregroundStyle(.secondary)
                    .frame(width: 18)
                Text("Chart series")
                Spacer()
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, 6)

            VStack(spacing: 4) {
                ForEach(Array(series.enumerated()), id: \.element.id) { index, item in
                    if index > 0 { PeakmonDivider().padding(.vertical, 2) }
                    ChartSeriesLine(series: item)
                }
            }
            .padding(.leading, 28)
        }
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
    }
}

struct ChartSeriesLine: View {
    let series: ChartSeries
    @AppStorage private var enabled: Bool
    @ChartSeriesTintStorage private var tint: Color

    init(series: ChartSeries) {
        self.series = series
        _enabled = AppStorage(wrappedValue: series.defaultEnabled, series.storageKey)
        _tint = ChartSeriesTintStorage(series)
    }

    var body: some View {
        HStack(spacing: 10) {
            Toggle(isOn: $enabled) {
                Text(LocalizedStringKey(series.title))
                    .font(.callout)
            }
            .peakmonCheckbox()
            Spacer()
            if tint.hexString.uppercased() != series.defaultHex.uppercased() {
                Button("Reset") { _tint.reset() }
                    .buttonStyle(.borderless)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            ColorPicker("", selection: $tint, supportsOpacity: false)
                .labelsHidden()
        }
        .contextMenu {
            Button("Reset to default") { _tint.reset() }
        }
    }
}

struct CardTintRow: View {
    @Environment(\.cardSettings) private var cardSettings
    let slot: CardTintSlot
    let hideIcon: Bool

    init(slot: CardTintSlot, hideIcon: Bool = false) {
        self.slot = slot
        self.hideIcon = hideIcon
    }

    var body: some View {
        let usesPalette = cardSettings.usesThemePalette
        let tint = cardSettings.tint(slot)

        HStack(spacing: 10) {
            if hideIcon {
                Image(systemName: "paintpalette")
                    .foregroundStyle(.secondary)
                    .frame(width: 18)
            } else {
                Image(systemName: slot.systemImage)
                    .foregroundStyle(tint)
                    .frame(width: 18)
            }
            Text(LocalizedStringKey(hideIcon ? "Card tint" : slot.title))
                .foregroundStyle(usesPalette ? .secondary : .primary)
            Spacer()
            if !usesPalette, tint.hexString.uppercased() != slot.defaultHex.uppercased() {
                Button("Reset") { cardSettings.resetTint(slot) }
                    .buttonStyle(.borderless)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            ColorPicker(
                "Card tint",
                selection: usesPalette ? .constant(tint) : cardSettings.tintBinding(slot),
                supportsOpacity: false
            )
            .labelsHidden()
        }
        .disabled(usesPalette)
        .contextMenu {
            if !usesPalette {
                Button("Reset to default") { cardSettings.resetTint(slot) }
            }
        }
    }
}

struct ChartSeriesToggle: View {
    @Environment(\.peakmonTheme) private var theme
    let series: ChartSeries
    @AppStorage private var enabled: Bool
    @ChartSeriesTintStorage private var tint: Color

    init(series: ChartSeries) {
        self.series = series
        _enabled = AppStorage(wrappedValue: series.defaultEnabled, series.storageKey)
        _tint = ChartSeriesTintStorage(series)
    }

    var body: some View {
        Toggle(isOn: $enabled) {
            HStack(spacing: 6) {
                Group {
                    if theme.usesSharpGeometry {
                        Rectangle().fill(tint).frame(width: 8, height: 8)
                    } else {
                        Circle().fill(tint).frame(width: 8, height: 8)
                    }
                }
                Text(LocalizedStringKey(series.title))
                    .font(.callout)
            }
        }
        .peakmonCheckbox()
    }
}
