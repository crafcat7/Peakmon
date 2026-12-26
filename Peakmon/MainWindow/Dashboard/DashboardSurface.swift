//
//  DashboardSurface.swift
//  Peakmon
//
//  Full-width dashboard shown when the top pill is on
//  `MainWindowTab.dashboard`: a system identity + health banner,
//  then a responsive 12-column Bento grid. Very wide windows use a
//  2:1:1 span (one information-dense card + two small cards), medium
//  windows use three equal columns, and narrow windows use two.
//  Processes always spans the full width below the metrics.
//

import PeakmonCore
import PeakmonUI
import SwiftUI

struct DashboardSurface: View {
    let onShowHistory: (HistoryAnomalyEvent?) -> Void

    @Environment(MetricsStore.self) private var store
    @Environment(MetricsRuntime.self) private var runtime
    @Environment(\.cardSettings) private var cardSettings
    @Environment(\.peakmonTheme) private var theme

    @State private var visibility = MainWindowVisibility.shared
    @State private var measuredSystemBannerHeight: CGFloat = 58

    private struct Layout {
        let isPixelArt: Bool

        static let columnSpacing: CGFloat = 16
        static let rowSpacing: CGFloat = 12
        static let horizontalPadding: CGFloat = 24
        static let topPadding: CGFloat = 12
        static let bottomPadding: CGFloat = 24

        var cpuHeight: CGFloat { isPixelArt ? 284 : 250 }
        var memoryHeight: CGFloat { isPixelArt ? 268 : 220 }
        var gpuHeight: CGFloat { isPixelArt ? 290 : 250 }
        var powerHeight: CGFloat { isPixelArt ? 298 : 270 }
        var diskHeight: CGFloat { isPixelArt ? 244 : 220 }
        var networkHeight: CGFloat { isPixelArt ? 236 : 210 }

        static let contentMaximumWidth: CGFloat = 1_760
        static let bentoBreakpoint: CGFloat = 1_320
        static let threeColumnBreakpoint: CGFloat = 1_000

        static let systemBannerHeight: CGFloat = 58
        static let processPanelChromeHeight: CGFloat = 105
        static let minimumProcessScrollHeight: CGFloat = 320
        static let maximumProcessScrollHeight: CGFloat = 640

        var bentoTopRowHeight: CGFloat {
            max(cpuHeight, memoryHeight, gpuHeight)
        }

        var bentoBottomRowHeight: CGFloat {
            max(powerHeight, diskHeight, networkHeight)
        }

        var bentoHeight: CGFloat {
            bentoTopRowHeight + Self.rowSpacing + bentoBottomRowHeight
        }

        var threeColumnContentHeight: CGFloat {
            memoryHeight + powerHeight
        }

        var threeColumnNetworkHeight: CGFloat {
            max(networkHeight, threeColumnContentHeight - cpuHeight)
        }

        var threeColumnDiskHeight: CGFloat {
            max(diskHeight, threeColumnContentHeight - gpuHeight)
        }

        var threeColumnHeight: CGFloat {
            threeColumnContentHeight + Self.rowSpacing
        }

        var twoColumnNaturalLeftHeight: CGFloat {
            cpuHeight + gpuHeight + networkHeight
        }

        var twoColumnNaturalRightHeight: CGFloat {
            memoryHeight + powerHeight + diskHeight
        }

        var twoColumnContentHeight: CGFloat {
            max(twoColumnNaturalLeftHeight, twoColumnNaturalRightHeight)
        }

        var twoColumnNetworkHeight: CGFloat {
            max(networkHeight, twoColumnContentHeight - cpuHeight - gpuHeight)
        }

        var twoColumnDiskHeight: CGFloat {
            max(diskHeight, twoColumnContentHeight - memoryHeight - powerHeight)
        }

        var twoColumnHeight: CGFloat {
            twoColumnContentHeight + Self.rowSpacing * 2
        }

        func metricsHeight(for width: CGFloat) -> CGFloat {
            if width >= Self.bentoBreakpoint {
                bentoHeight
            } else if width >= Self.threeColumnBreakpoint {
                threeColumnHeight
            } else {
                twoColumnHeight
            }
        }

        func processScrollHeight(viewportHeight: CGFloat, metricsWidth: CGFloat, systemBannerHeight: CGFloat) -> CGFloat {
            let fixedHeight = Self.topPadding
                + Self.bottomPadding
                + systemBannerHeight
                + Self.rowSpacing * 2
                + metricsHeight(for: metricsWidth)
                + Self.processPanelChromeHeight
            return min(
                Self.maximumProcessScrollHeight,
                max(Self.minimumProcessScrollHeight, viewportHeight - fixedHeight),
            )
        }
    }

    private var layout: Layout {
        Layout(isPixelArt: theme.isPixelArt)
    }

    var body: some View {
        let needsProcesses = visibility.isMainWindowActive && cardSettings.visibility(.processes)

        Group {
            if visibility.isMainWindowActive {
                activeContent
            } else {
                Color.clear
            }
        }
        .onDisappear {
            runtime.mainDashboardVisible = false
            runtime.mainDashboardNeedsProcesses = false
        }
        .onChange(of: visibility.isMainWindowActive, initial: true) { _, value in
            runtime.mainDashboardVisible = value
        }
        .onChange(of: needsProcesses, initial: true) { _, value in
            runtime.mainDashboardNeedsProcesses = value
        }
    }

    @ViewBuilder
    private var activeContent: some View {
        GeometryReader { proxy in
            let availableWidth = max(0, proxy.size.width - Layout.horizontalPadding * 2)
            let contentWidth = min(availableWidth, Layout.contentMaximumWidth)

            ScrollView {
                LazyVStack(alignment: .center, spacing: Layout.rowSpacing) {
                    DashboardSystemBanner(onShowHistory: onShowHistory)
                        .frame(width: contentWidth)
                        .onGeometryChange(for: CGFloat.self) { proxy in
                            proxy.size.height
                        } action: { height in
                            if height.isFinite, height > 0, abs(height - measuredSystemBannerHeight) > 0.5 {
                                measuredSystemBannerHeight = height
                            }
                        }
                    dashboardGrid(
                        contentWidth: contentWidth,
                        viewportHeight: proxy.size.height,
                    )
                }
                .padding(.horizontal, Layout.horizontalPadding)
                .padding(.top, Layout.topPadding)
                .padding(.bottom, Layout.bottomPadding)
                .frame(maxWidth: .infinity, alignment: .top)
            }
            .transaction { transaction in
                transaction.animation = nil
                transaction.disablesAnimations = true
            }
        }
    }

    @ViewBuilder
    private func dashboardGrid(contentWidth: CGFloat, viewportHeight: CGFloat) -> some View {
        let currentLayout = layout
        let showsProcesses = cardSettings.visibility(.processes)
        let processScrollHeight = currentLayout.processScrollHeight(
            viewportHeight: viewportHeight,
            metricsWidth: contentWidth,
            systemBannerHeight: measuredSystemBannerHeight,
        )

        LazyVStack(alignment: .center, spacing: Layout.rowSpacing) {
            if contentWidth >= Layout.bentoBreakpoint {
                bentoMetrics(width: contentWidth, layout: currentLayout)
                    .frame(width: contentWidth, height: currentLayout.bentoHeight, alignment: .top)
            } else if contentWidth >= Layout.threeColumnBreakpoint {
                threeColumnMetrics(layout: currentLayout)
                    .frame(width: contentWidth, height: currentLayout.threeColumnHeight, alignment: .top)
            } else {
                twoColumnMetrics(layout: currentLayout)
                    .frame(width: contentWidth, height: currentLayout.twoColumnHeight, alignment: .top)
            }

            if showsProcesses {
                DashboardProcessesPanel(scrollHeight: processScrollHeight)
                    .frame(width: contentWidth)
            }
        }
        .frame(maxWidth: .infinity, alignment: .top)
    }

    private func bentoMetrics(width: CGFloat, layout: Layout) -> some View {
        let contentWidth = max(0, width - Layout.columnSpacing * 2)
        let largeWidth = contentWidth / 2
        let smallWidth = contentWidth / 4

        return VStack(spacing: Layout.rowSpacing) {
            HStack(alignment: .top, spacing: Layout.columnSpacing) {
                metricCard(height: layout.bentoTopRowHeight, sizeClass: .hero) {
                    DashboardCPUCard()
                }
                .frame(width: largeWidth)

                metricCard(height: layout.bentoTopRowHeight, sizeClass: .compact) {
                    DashboardMemoryCard()
                }
                .frame(width: smallWidth)

                metricCard(height: layout.bentoTopRowHeight, sizeClass: .compact) {
                    DashboardGPUCard()
                }
                .frame(width: smallWidth)
            }
            .frame(height: layout.bentoTopRowHeight, alignment: .top)

            HStack(alignment: .top, spacing: Layout.columnSpacing) {
                metricCard(height: layout.bentoBottomRowHeight, sizeClass: .hero) {
                    DashboardPowerCard()
                }
                .frame(width: largeWidth)

                metricCard(height: layout.bentoBottomRowHeight, sizeClass: .compact) {
                    DashboardDiskCard()
                }
                .frame(width: smallWidth)

                metricCard(height: layout.bentoBottomRowHeight, sizeClass: .compact) {
                    DashboardNetworkCard()
                }
                .frame(width: smallWidth)
            }
            .frame(height: layout.bentoBottomRowHeight, alignment: .top)
        }
    }

    private func threeColumnMetrics(layout: Layout) -> some View {
        HStack(alignment: .top, spacing: Layout.columnSpacing) {
            LazyVStack(spacing: Layout.rowSpacing) {
                metricCard(height: layout.cpuHeight, sizeClass: .regular) {
                    DashboardCPUCard()
                }
                metricCard(height: layout.threeColumnNetworkHeight, sizeClass: .compact) {
                    DashboardNetworkCard()
                }
            }
            .frame(maxWidth: .infinity, alignment: .top)

            LazyVStack(spacing: Layout.rowSpacing) {
                metricCard(height: layout.memoryHeight, sizeClass: .compact) {
                    DashboardMemoryCard()
                }
                metricCard(height: layout.powerHeight, sizeClass: .compact) {
                    DashboardPowerCard()
                }
            }
            .frame(maxWidth: .infinity, alignment: .top)

            LazyVStack(spacing: Layout.rowSpacing) {
                metricCard(height: layout.gpuHeight, sizeClass: .compact) {
                    DashboardGPUCard()
                }
                metricCard(height: layout.threeColumnDiskHeight, sizeClass: .compact) {
                    DashboardDiskCard()
                }
            }
            .frame(maxWidth: .infinity, alignment: .top)
        }
    }

    private func twoColumnMetrics(layout: Layout) -> some View {
        HStack(alignment: .top, spacing: Layout.columnSpacing) {
            LazyVStack(spacing: Layout.rowSpacing) {
                metricCard(height: layout.cpuHeight, sizeClass: .regular) {
                    DashboardCPUCard()
                }
                metricCard(height: layout.gpuHeight, sizeClass: .regular) {
                    DashboardGPUCard()
                }
                metricCard(height: layout.twoColumnNetworkHeight, sizeClass: .compact) {
                    DashboardNetworkCard()
                }
            }
            .frame(maxWidth: .infinity, alignment: .top)

            LazyVStack(spacing: Layout.rowSpacing) {
                metricCard(height: layout.memoryHeight, sizeClass: .regular) {
                    DashboardMemoryCard()
                }
                metricCard(height: layout.powerHeight, sizeClass: .regular) {
                    DashboardPowerCard()
                }
                metricCard(height: layout.twoColumnDiskHeight, sizeClass: .compact) {
                    DashboardDiskCard()
                }
            }
            .frame(maxWidth: .infinity, alignment: .top)
        }
    }

    private func metricCard<Content: View>(
        height: CGFloat,
        sizeClass: DashboardCardSizeClass,
        @ViewBuilder content: () -> Content,
    ) -> some View {
        let base = content()
            .environment(\.dashboardCardTargetHeight, height)
            .environment(\.dashboardCardSizeClass, sizeClass)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .frame(height: height, alignment: .topLeading)
        return Group {
            if theme == .liquidGlass {
                base.clipped()
            } else {
                base
            }
        }
    }
}
