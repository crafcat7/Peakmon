//
//  DashboardNetworkCard.swift
//  Peakmon
//
//  Network panel using the shared `DashboardMetricCard` chrome,
//  featuring theme-curated emerald/crimson traces, peak throughput
//  readout, and a full-height material-replaced waveform well with
//  zero dead empty space at the bottom of the card.
//

import PeakmonCore
import PeakmonUI
import SwiftUI

struct DashboardNetworkCard: View {
    @Environment(MetricsStore.self) private var store
    @Environment(\.cardSettings) private var cardSettings
    @Environment(\.peakmonTheme) private var theme

    private var tint: Color { cardSettings.tint(.network) }

    private var netIn: Double { store.value(for: .netInRate) }
    private var netOut: Double { store.value(for: .netOutRate) }
    private var transferTotal: Double { max(0, netIn + netOut) }

    private var inSamples: [MetricSample] {
        store.historySuffix(for: .netInRate, limit: dashboardRateSparklineSampleLimit)
    }

    private var outSamples: [MetricSample] {
        store.historySuffix(for: .netOutRate, limit: dashboardRateSparklineSampleLimit)
    }

    private var windowPeakRate: Double {
        let maxIn = inSamples.map(\.value).max() ?? netIn
        let maxOut = outSamples.map(\.value).max() ?? netOut
        return max(maxIn, maxOut, netIn, netOut)
    }

    private var trendHeight: CGFloat {
        switch theme {
        case .minecraft, .terraria, .isaac: 84
        case .metro: 74
        case .liquidGlass: 56
        }
    }

    private var inColor: Color {
        switch theme {
        case .liquidGlass: .green
        case .minecraft: Color(hex: "#58EC4C") ?? .green
        case .terraria: Color(hex: "#4CE88A") ?? .green
        case .isaac: Color(hex: "#3AD04A") ?? .green
        case .metro: .white
        }
    }

    private var outColor: Color {
        switch theme {
        case .liquidGlass: .pink
        case .minecraft: Color(hex: "#F23E3E") ?? .red
        case .terraria: Color(hex: "#FF5E94") ?? .pink
        case .isaac: Color(hex: "#DC262C") ?? .red
        case .metro: Color.white.opacity(0.68)
        }
    }

    var body: some View {
        DashboardMetricCard(
            title: "Network",
            systemImage: "network",
            tint: tint,
            minHeight: dashboardRateCardMinHeight,
            isEmphasized: true,
            headline: { headlineRow },
        )
    }

    private var headlineRow: some View {
        VStack(alignment: .leading, spacing: theme.isPixelArt ? 7 : 8) {
            summary

            if theme != .liquidGlass {
                HStack(spacing: 8) {
                    DashboardSectionLabel(title: "60s Throughput")
                    Spacer(minLength: 6)
                    Text("Peak \(DashboardFormatting.rateShort(windowPeakRate))")
                        .font(theme.isPixelArt
                              ? .peakmonPixel(size: 9.5)
                              : .caption2.monospacedDigit().weight(.medium))
                        .foregroundStyle(theme == .metro ? Color.white.opacity(0.84) : (theme.isPixelArt ? Color.white.opacity(0.82) : .secondary))
                        .shadow(color: theme.isPixelArt ? .black.opacity(0.85) : .clear, radius: 0, x: 1, y: 1)
                }
            }

            trendChart
                .frame(maxWidth: .infinity)
                .frame(height: trendHeight)
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: dashboardSummarySpacing) {
            Text(DashboardFormatting.rateHeadline(transferTotal))
                .peakmonHeroNumber(size: dashboardRateHeadlineNumberSize)
                .lineLimit(1)
                .minimumScaleFactor(0.72)

            throughputChips
        }
    }

    private var throughputChips: some View {
        HStack(spacing: 12) {
            MetricChipView(label: "in", value: DashboardFormatting.rateShort(netIn), color: inColor, arrow: "arrow.down")
            MetricChipView(label: "out", value: DashboardFormatting.rateShort(netOut), color: outColor, arrow: "arrow.up")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var trendChart: some View {
        MetricSparklineView(series: [
            SparklineSeries(
                id: "net.in",
                samples: inSamples,
                color: inColor,
                fillOpacity: 0.19,
            ),
            SparklineSeries(
                id: "net.out",
                samples: outSamples,
                color: outColor,
                fillOpacity: 0.15,
            ),
        ])
    }
}
