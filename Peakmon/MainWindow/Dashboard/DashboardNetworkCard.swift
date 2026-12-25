//
//  DashboardNetworkCard.swift
//  Peakmon
//
//  Network panel using the shared `DashboardMetricCard` chrome,
//  featuring theme-curated emerald/crimson traces and recessed tactile waveform well.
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

    private var trendHeight: CGFloat {
        theme.isPixelArt ? 64 : 54
    }

    private var inColor: Color {
        switch theme {
        case .liquidGlass: .green
        case .minecraft: Color(hex: "#58EC4C") ?? .green
        case .terraria: Color(hex: "#4CE88A") ?? .green
        case .isaac: Color(hex: "#52D858") ?? .green
        case .metro: Color(hex: "#16B85E") ?? .green
        }
    }

    private var outColor: Color {
        switch theme {
        case .liquidGlass: .pink
        case .minecraft: Color(hex: "#F23E3E") ?? .red
        case .terraria: Color(hex: "#FF5E94") ?? .pink
        case .isaac: Color(hex: "#DC3238") ?? .red
        case .metro: Color(hex: "#F02898") ?? .pink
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
        VStack(alignment: .leading, spacing: theme.isPixelArt ? 8 : dashboardDetailTopPadding) {
            summary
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
                samples: store.historySuffix(for: .netInRate, limit: dashboardRateSparklineSampleLimit),
                color: inColor,
                fillOpacity: 0.17,
            ),
            SparklineSeries(
                id: "net.out",
                samples: store.historySuffix(for: .netOutRate, limit: dashboardRateSparklineSampleLimit),
                color: outColor,
                fillOpacity: 0.13,
            ),
        ])
    }
}
