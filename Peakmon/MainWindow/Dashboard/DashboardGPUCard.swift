//
//  DashboardGPUCard.swift
//  Peakmon
//
//  GPU panel for the unified dashboard across all 5 visual themes,
//  including Viridian Teal Windows 8 Metro Live Tiles!
//

import PeakmonCore
import PeakmonUI
import SwiftUI

struct DashboardGPUCard: View {
    @Environment(MetricsStore.self) private var store
    @Environment(\.cardSettings) private var cardSettings
    @Environment(\.peakmonTheme) private var theme

    private var tint: Color { cardSettings.tint(.gpu) }

    private var util: Double { store.value(for: .gpuUtilization) }
    private var gpuTemp: Double? {
        let value = store.latest(for: .thermalGPU)?.value ?? 0
        return value > 0 ? value : nil
    }
    private var gpuPower: Double? { store.latest(for: .powerGPU)?.value }
    private var gpuMemInUse: Double? {
        let value = store.latest(for: .gpuMemoryInUse)?.value ?? 0
        return value > 0 ? value : nil
    }
    private var gpuCorePower: Double? { store.latest(for: .powerGPUCore)?.value }
    private var gpuCSPower: Double? { store.latest(for: .powerGPUCommandStreamer)?.value }
    private var gpuSRAMPower: Double? { store.latest(for: .powerGPUSRAM)?.value }
    private var gpuClustersPower: Double? { store.latest(for: .powerGPUClusters)?.value }
    private var gpuSharedPower: Double? { store.latest(for: .powerGPUShared)?.value }
    private var hasSupplyRails: Bool { gpuClustersPower != nil || gpuSharedPower != nil }

    var body: some View {
        DashboardMetricCard(
            title: "GPU",
            systemImage: "cpu.fill",
            tint: tint,
            showsFooterDivider: false,
            isEmphasized: true,
            hudMeterFraction: max(0.2, util / 100.0),
            headline: { summary },
            detail: {
                if hasGPUSubRails {
                    gpuSubRails
                } else if hasSupplyRails {
                    gpuSupplyRails
                }
            },
            footer: { tripletFooter },
        )
    }

    // MARK: - Summary

    private var summary: some View {
        VStack(alignment: .leading, spacing: dashboardSummarySpacing) {
            HStack(alignment: .firstTextBaseline, spacing: dashboardHeadlineUnitSpacing) {
                Text(String(format: "%.1f", util))
                    .peakmonHeroNumber(size: dashboardHeadlineNumberSize)
                Text("%")
                    .font(theme.isPixelArt
                          ? .peakmonPixel(size: 14)
                          : (theme == .metro ? .system(size: 26, weight: .thin) : .subheadline.weight(.semibold)))
                    .foregroundStyle(theme.usesDarkWorldCanvas ? Color.white.opacity(0.88) : .secondary)
                    .shadow(color: theme.isPixelArt ? .black.opacity(0.9) : .clear, radius: 0, x: 1.5, y: 1.5)
            }

            ProportionalBarView(fraction: min(1, util / 100), color: tint)
                .padding(.top, dashboardMetricBarTopPadding)

            if let gpuMemInUse {
                MetricChipView(label: "memory", value: DashboardFormatting.bytesShort(gpuMemInUse), color: .cyan)
            }
        }
    }

    // MARK: - Power rails

    private var hasGPUSubRails: Bool {
        gpuCorePower != nil || gpuCSPower != nil || gpuSRAMPower != nil
    }

    private var gpuSubRails: some View {
        let maxSub = max(0.01, [gpuCorePower, gpuCSPower, gpuSRAMPower].compactMap { $0 }.max() ?? 0.01)
        return VStack(alignment: .leading, spacing: 5) {
            LabeledBarRow(
                label: "Core",
                value: gpuCorePower.map(DashboardFormatting.wattsRail) ?? "—",
                fraction: (gpuCorePower ?? 0) / maxSub,
                color: .yellow,
                labelWidth: 50,
                valueWidth: 64,
            )
            LabeledBarRow(
                label: "CS",
                value: gpuCSPower.map(DashboardFormatting.wattsRail) ?? "—",
                fraction: (gpuCSPower ?? 0) / maxSub,
                color: .yellow.opacity(0.75),
                labelWidth: 50,
                valueWidth: 64,
            )
            LabeledBarRow(
                label: "SRAM",
                value: gpuSRAMPower.map(DashboardFormatting.wattsRail) ?? "—",
                fraction: (gpuSRAMPower ?? 0) / maxSub,
                color: .yellow.opacity(0.55),
                labelWidth: 50,
                valueWidth: 64,
            )
        }
        .padding(.top, theme.isPixelArt ? 4 : dashboardDetailTopPadding)
    }

    // MARK: - Footer

    private var gpuSupplyRails: some View {
        let maximum = max(0.01, [gpuClustersPower, gpuSharedPower].compactMap { $0 }.max() ?? 0.01)
        return VStack(alignment: .leading, spacing: 5) {
            DashboardSectionLabel(title: "Supply power")
            LabeledBarRow(
                label: "Clusters",
                value: gpuClustersPower.map(DashboardFormatting.wattsRail) ?? "—",
                fraction: (gpuClustersPower ?? 0) / maximum,
                color: .yellow,
                labelWidth: 70,
                valueWidth: 64,
            )
            LabeledBarRow(
                label: "Shared",
                value: gpuSharedPower.map(DashboardFormatting.wattsRail) ?? "—",
                fraction: (gpuSharedPower ?? 0) / maximum,
                color: .yellow.opacity(0.75),
                labelWidth: 70,
                valueWidth: 64,
            )
        }
        .padding(.top, theme.isPixelArt ? 4 : dashboardDetailTopPadding)
    }

    private var tripletFooter: some View {
        let onMetro = theme == .metro
        return HStack(alignment: .top, spacing: 24) {
            if theme == .isaac {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Power")
                        .font(.peakmonPixel(size: 9.5))
                        .foregroundStyle(.secondary)
                    HStack(spacing: 5) {
                        PeakmonPixelSprite("isaac_battery", width: 17, height: 11)
                        Text(gpuPower.map { String(format: "%.1f W", $0) } ?? "—")
                            .font(.peakmonPixel(size: 12))
                            .foregroundStyle(Color(red: 1.0, green: 0.84, blue: 0.24))
                            .shadow(color: .black.opacity(0.9), radius: 0, x: 1.5, y: 1.5)
                    }
                }
            } else {
                FooterStatView(
                    title: !hasGPUSubRails && hasSupplyRails ? "Model power" : "Power",
                    value: gpuPower.map { String(format: "%.1f W", $0) } ?? "—",
                    color: onMetro ? .white : Color(red: 1.0, green: 0.84, blue: 0.24),
                )
            }

            Spacer()

            if let gpuTemp {
                VStack(alignment: .trailing, spacing: 3) {
                    Text("Temp")
                        .font(theme.isPixelArt ? .peakmonPixel(size: 9.5) : .caption)
                        .foregroundStyle(onMetro ? Color.white.opacity(0.76) : .secondary)
                        .textCase(onMetro ? .lowercase : nil)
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
                                .foregroundStyle(onMetro ? Color.white : DashboardFormatting.temperatureColor(gpuTemp))
                        }
                        Text("\(Int(gpuTemp.rounded()))°C")
                            .font(theme.isPixelArt
                                  ? .peakmonPixel(size: 11.5)
                                  : .callout.monospacedDigit().weight(onMetro ? .light : .medium))
                            .foregroundStyle(theme.usesDarkWorldCanvas ? Color.white : DashboardFormatting.temperatureColor(gpuTemp))
                            .shadow(color: theme.isPixelArt ? .black.opacity(0.9) : .clear, radius: 0, x: 1.5, y: 1.5)
                    }
                }
            }
        }
    }
}
