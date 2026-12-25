//
//  HistoryChartView.swift
//  Peakmon
//
//  Canvas-based diagnostic history charts and hover interaction across
//  Liquid Glass, Minecraft voxel matrix, Terraria gilded scrying crystal,
//  Binding of Isaac stained graph-ledger parchment + crosshatching, and Metro!
//

import PeakmonCore
import PeakmonUI
import SwiftUI

struct HistoryTimeSparklineSeries: Identifiable {
    let id: String
    let label: String
    let buckets: [MetricHistoryBucket]
    let color: Color
    let fillOpacity: Double
}

private struct HistoryChartHoverItem: Identifiable {
    let id: String
    let label: String
    let value: Double
    let peakValue: Double?
    let unit: MetricUnit
    let color: Color
    let point: CGPoint
}

private struct HistoryChartHoverSnapshot {
    let x: CGFloat
    let date: Date
    let items: [HistoryChartHoverItem]
}

private struct HistoryChartHoverOverlay: View {
    @Environment(\.peakmonTheme) private var theme
    let snapshot: HistoryChartHoverSnapshot
    let plotRect: CGRect

    private let tooltipWidth: CGFloat = 222

    var body: some View {
        ZStack(alignment: .topLeading) {
            Path { path in
                path.move(to: CGPoint(x: snapshot.x, y: plotRect.minY))
                path.addLine(to: CGPoint(x: snapshot.x, y: plotRect.maxY))
            }
            .stroke(
                crosshairColor,
                style: StrokeStyle(lineWidth: theme.isPixelArt ? 1.4 : 0.8, dash: [4, 4]),
            )

            ForEach(snapshot.items) { item in
                hoverMarker(for: item)
                    .position(item.point)
            }

            tooltip
                .frame(width: tooltipWidth, alignment: .leading)
                .position(x: tooltipX, y: plotRect.minY + 52)
        }
        .allowsHitTesting(false)
    }

    private var crosshairColor: Color {
        switch theme {
        case .minecraft: Color(red: 1.0, green: 0.88, blue: 0.36).opacity(0.65)
        case .terraria: Color(red: 0.96, green: 0.78, blue: 0.30).opacity(0.68)
        case .isaac: Color(red: 0.16, green: 0.09, blue: 0.06).opacity(0.65)
        case .metro: Color.white.opacity(0.45)
        case .liquidGlass: Color.secondary.opacity(0.38)
        }
    }

    @ViewBuilder
    private func hoverMarker(for item: HistoryChartHoverItem) -> some View {
        switch theme {
        case .liquidGlass:
            Circle()
                .fill(item.color)
                .frame(width: 7, height: 7)
                .overlay { Circle().stroke(.background, lineWidth: 2) }
        case .minecraft:
            Rectangle()
                .fill(item.color)
                .frame(width: 8, height: 8)
                .overlay { Rectangle().stroke(Color.black, lineWidth: 1.5) }
        case .terraria:
            Rectangle()
                .fill(item.color)
                .frame(width: 7, height: 7)
                .overlay { Rectangle().stroke(Color(red: 0.98, green: 0.84, blue: 0.36), lineWidth: 1.2) }
                .rotationEffect(.degrees(45))
        case .isaac:
            Circle()
                .fill(item.color)
                .frame(width: 9, height: 9)
                .overlay { Circle().stroke(Color(red: 0.06, green: 0.04, blue: 0.04), lineWidth: 2) }
        case .metro:
            Rectangle()
                .fill(item.color)
                .frame(width: 8, height: 8)
                .overlay { Rectangle().stroke(Color.white, lineWidth: 1.5) }
        }
    }

    private var primaryTextColor: Color {
        theme == .isaac ? Color(red: 0.14, green: 0.09, blue: 0.07) : .primary
    }

    private var secondaryTextColor: Color {
        theme == .isaac ? Color(red: 0.34, green: 0.24, blue: 0.18) : .secondary
    }

    private var tooltip: some View {
        PeakmonChartTooltipSurface {
            VStack(alignment: .leading, spacing: 7) {
                Text(snapshot.date.formatted(date: .omitted, time: .standard))
                    .font(theme.isPixelArt ? .peakmonPixel(size: 10) : .caption.monospacedDigit().weight(.medium))
                    .foregroundStyle(secondaryTextColor)
                    .lineLimit(1)

                ForEach(snapshot.items) { item in
                    HStack(spacing: 8) {
                        Group {
                            if theme.usesSharpGeometry {
                                Rectangle()
                                    .fill(item.color)
                                    .frame(width: 7, height: 7)
                                    .overlay {
                                        if theme.isPixelArt {
                                            Rectangle().stroke(Color.black.opacity(0.8), lineWidth: 1)
                                        }
                                    }
                            } else {
                                Circle()
                                    .fill(item.color)
                                    .frame(width: 7, height: 7)
                            }
                        }
                        Text(LocalizedStringKey(item.label))
                            .font(theme.isPixelArt ? .peakmonPixel(size: 10) : .caption.weight(.semibold))
                            .foregroundStyle(primaryTextColor)
                            .lineLimit(1)
                        Spacer(minLength: 8)
                        tooltipValue(for: item)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func tooltipValue(for item: HistoryChartHoverItem) -> some View {
        let itemColor = theme == .isaac ? Color(red: 0.58, green: 0.10, blue: 0.12) : item.color
        if let peakValue = item.peakValue {
            VStack(alignment: .trailing, spacing: 2) {
                Text("Avg \(formatMetricValue(item.value, unit: item.unit))")
                    .foregroundStyle(secondaryTextColor)
                Text("Peak \(formatMetricValue(peakValue, unit: item.unit))")
                    .foregroundStyle(itemColor)
            }
            .font(theme.isPixelArt ? .peakmonPixel(size: 9.5) : .caption2.monospacedDigit().weight(.medium))
            .lineLimit(1)
        } else {
            Text(formatMetricValue(item.value, unit: item.unit))
                .font(theme.isPixelArt ? .peakmonPixel(size: 10) : .caption.monospacedDigit().weight(.medium))
                .foregroundStyle(primaryTextColor)
                .lineLimit(1)
        }
    }

    private var tooltipX: CGFloat {
        let lower = plotRect.minX + tooltipWidth * 0.5
        let upper = max(lower, plotRect.maxX - tooltipWidth * 0.5)
        return min(max(snapshot.x + tooltipWidth * 0.5 + 12, lower), upper)
    }
}

struct HistoryTimeSparklineView: View {
    @Environment(\.peakmonTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme

    let series: [HistoryTimeSparklineSeries]
    let range: HistoryRange
    let capturedAt: Date
    let mode: HistoryChartMode
    let unit: MetricUnit
    let lineWidth: CGFloat
    let yMin: Double?
    let yMax: Double?
    let thresholdBands: [HistoryThresholdBand]

    @State private var hoverLocation: CGPoint?

    private var peakMarkerMinimumDelta: Double {
        switch unit {
        case .percent, .ratio:
            1
        case .celsius:
            0.5
        case .watts, .bytes, .bytesPerSecond, .count, .rpm:
            0.001
        }
    }

    var body: some View {
        let yDomain = resolvedYDomain()
        let xDomain = resolvedXDomain()
        let activeTheme = theme
        let isDark = colorScheme == .dark

        ZStack {
            // Real stained aged graph-ledger parchment scrap behind Isaac's History Timeline!
            if activeTheme == .isaac {
                GeometryReader { proxy in
                    let plot = plotRect(for: proxy.size)
                    let wobbly = IsaacWobblyRectShape(seed: 241, amplitude: 1.5)
                    ZStack {
                        wobbly.fill(Color.black.opacity(0.45)).offset(x: 1.5, y: 2.0)
                        ZStack {
                            Color(red: 0.42, green: 0.34, blue: 0.25)
                            PeakmonTiledPixelCanvas(
                                tileName: "isaac_chart_paper",
                                tileSize: 256,
                                smoothInterpolation: true,
                                staggerRows: true,
                                seed: 241,
                            )
                            Color(red: 0.86, green: 0.76, blue: 0.58)
                                .opacity(0.14)
                            RadialGradient(
                                colors: [.clear, Color.black.opacity(0.28)],
                                center: .center,
                                startRadius: 50,
                                endRadius: 440,
                            )
                        }
                        .clipShape(wobbly)
                    }
                    .frame(width: plot.width, height: plot.height)
                    .position(x: plot.midX, y: plot.midY)
                }
                .allowsHitTesting(false)
            }

            Canvas(rendersAsynchronously: false) { context, size in
                guard size.width > 0, size.height > 0 else { return }
                guard yDomain.upperBound > yDomain.lowerBound else { return }

                let plotRect = plotRect(for: size)
                drawCoordinatePlane(
                    in: &context,
                    plotRect: plotRect,
                    xDomain: xDomain,
                    yDomain: yDomain,
                    theme: activeTheme,
                    isDark: isDark,
                )

                var plotCtx = context
                plotCtx.clip(to: Path(plotRect))

                drawGapRegions(
                    buckets: visibleBucketsForAnySeries(xDomain: xDomain),
                    in: &plotCtx,
                    plotRect: plotRect,
                    xDomain: xDomain,
                    theme: activeTheme,
                )

                for (index, line) in series.enumerated() {
                    drawSeries(
                        line,
                        index: index,
                        count: max(series.count, 1),
                        in: &plotCtx,
                        plotRect: plotRect,
                        xDomain: xDomain,
                        yDomain: yDomain,
                        theme: activeTheme,
                    )
                }

                drawAxes(
                    in: &context,
                    plotRect: plotRect,
                    xDomain: xDomain,
                    yDomain: yDomain,
                    theme: activeTheme,
                    isDark: isDark,
                )
            }
            .clipped()

            GeometryReader { proxy in
                if let hover = hoverSnapshot(
                    location: hoverLocation,
                    size: proxy.size,
                    xDomain: xDomain,
                    yDomain: yDomain,
                ) {
                    HistoryChartHoverOverlay(snapshot: hover, plotRect: plotRect(for: proxy.size))
                }
            }
        }
        .contentShape(.rect)
        .onContinuousHover { phase in
            switch phase {
            case .active(let location):
                hoverLocation = location
            case .ended:
                hoverLocation = nil
            }
        }
    }

    private func drawSeries(
        _ line: HistoryTimeSparklineSeries,
        index: Int,
        count: Int,
        in context: inout GraphicsContext,
        plotRect: CGRect,
        xDomain: ClosedRange<Date>,
        yDomain: ClosedRange<Double>,
        theme: PeakmonTheme,
    ) {
        let orderedBuckets = visibleBuckets(for: line, xDomain: xDomain)

        switch mode {
        case .line:
            drawLineSeries(
                line,
                seriesIndex: index,
                buckets: orderedBuckets,
                in: &context,
                plotRect: plotRect,
                xDomain: xDomain,
                yDomain: yDomain,
                theme: theme,
            )
            drawThresholdPeakMarkers(
                line,
                buckets: orderedBuckets,
                in: &context,
                plotRect: plotRect,
                xDomain: xDomain,
                yDomain: yDomain,
                theme: theme,
            )
        case .bars:
            drawBarSeries(
                line,
                buckets: orderedBuckets,
                index: index,
                count: count,
                in: &context,
                plotRect: plotRect,
                xDomain: xDomain,
                yDomain: yDomain,
                theme: theme,
            )
        }
    }

    private func visibleBuckets(
        for line: HistoryTimeSparklineSeries,
        xDomain: ClosedRange<Date>,
    ) -> [MetricHistoryBucket] {
        line.buckets
            .filter { $0.avg.isFinite && bucketOverlaps($0, xDomain: xDomain) }
            .sorted { $0.startDate < $1.startDate }
    }

    private func visibleBucketsForAnySeries(
        xDomain: ClosedRange<Date>,
    ) -> [MetricHistoryBucket] {
        series
            .flatMap { visibleBuckets(for: $0, xDomain: xDomain) }
            .sorted { $0.startDate < $1.startDate }
    }

    private func bucketOverlaps(
        _ bucket: MetricHistoryBucket,
        xDomain: ClosedRange<Date>,
    ) -> Bool {
        let end = bucket.startDate.addingTimeInterval(bucket.resolution)
        return end >= xDomain.lowerBound && bucket.startDate <= xDomain.upperBound
    }

    private func drawGapRegions(
        buckets orderedBuckets: [MetricHistoryBucket],
        in context: inout GraphicsContext,
        plotRect: CGRect,
        xDomain: ClosedRange<Date>,
        theme: PeakmonTheme,
    ) {
        guard orderedBuckets.count >= 2 else { return }

        var previous = orderedBuckets[0]
        for bucket in orderedBuckets.dropFirst() {
            let tolerance = bridgeContinuityTolerance(previous: previous, current: bucket)
            if bucket.startDate.timeIntervalSince(previous.startDate) > tolerance {
                let start = max(
                    previous.startDate.addingTimeInterval(previous.resolution),
                    xDomain.lowerBound,
                )
                let end = min(bucket.startDate, xDomain.upperBound)
                drawGapRegion(from: start, to: end, in: &context, plotRect: plotRect, xDomain: xDomain, theme: theme)
            }
            previous = bucket
        }
    }

    private func drawGapRegion(
        from start: Date,
        to end: Date,
        in context: inout GraphicsContext,
        plotRect: CGRect,
        xDomain: ClosedRange<Date>,
        theme: PeakmonTheme,
    ) {
        guard end > start else { return }
        let xStart = xPosition(for: start, in: plotRect, xDomain: xDomain)
        let xEnd = xPosition(for: end, in: plotRect, xDomain: xDomain)
        let rect = CGRect(
            x: min(xStart, xEnd),
            y: plotRect.minY,
            width: max(1, abs(xEnd - xStart)),
            height: plotRect.height,
        )
        guard rect.width >= 2 else { return }

        context.fill(Path(rect), with: .color(theme.isPixelArt ? Color.black.opacity(0.38) : Color.gray.opacity(0.032)))
        drawGapBoundary(at: rect.minX, in: &context, plotRect: plotRect)
        drawGapBoundary(at: rect.maxX, in: &context, plotRect: plotRect)
        drawNoSamplesLabel(in: rect, context: &context, theme: theme)
    }

    private func drawGapBoundary(
        at x: CGFloat,
        in context: inout GraphicsContext,
        plotRect: CGRect,
    ) {
        guard x > plotRect.minX + 1, x < plotRect.maxX - 1 else { return }
        var path = Path()
        path.move(to: CGPoint(x: x, y: plotRect.minY))
        path.addLine(to: CGPoint(x: x, y: plotRect.maxY))
        context.stroke(
            path,
            with: .color(Color.gray.opacity(0.38)),
            style: StrokeStyle(lineWidth: 1, lineCap: .square, dash: [4, 5]),
        )
    }

    private func drawNoSamplesLabel(
        in gapRect: CGRect,
        context: inout GraphicsContext,
        theme: PeakmonTheme,
    ) {
        let labelSize = CGSize(width: 96, height: 24)
        guard gapRect.width >= labelSize.width + 28 else { return }
        guard gapRect.height >= labelSize.height + 16 else { return }

        let labelRect = CGRect(
            x: gapRect.midX - labelSize.width * 0.5,
            y: gapRect.midY - labelSize.height * 0.5,
            width: labelSize.width,
            height: labelSize.height,
        )
        let r = theme.resolvedCornerRadius(8)
        let labelPath = Path(roundedRect: labelRect, cornerRadius: r)
        context.fill(labelPath, with: .color(theme.isPixelArt ? Color.black.opacity(0.58) : Color.gray.opacity(0.075)))
        context.stroke(labelPath, with: .color(Color.gray.opacity(theme.isPixelArt ? 0.35 : 0.11)), lineWidth: theme.isPixelArt ? 1.2 : 0.5)
        context.draw(
            Text("No samples")
                .font(theme.isPixelArt ? .peakmonPixel(size: 9.5) : .caption2.weight(.semibold))
                .foregroundStyle(theme == .isaac ? Color(red: 0.92, green: 0.84, blue: 0.72) : .secondary),
            at: CGPoint(x: labelRect.midX, y: labelRect.midY),
            anchor: .center,
        )
    }

    private func drawLineSeries(
        _ line: HistoryTimeSparklineSeries,
        seriesIndex: Int,
        buckets orderedBuckets: [MetricHistoryBucket],
        in context: inout GraphicsContext,
        plotRect: CGRect,
        xDomain: ClosedRange<Date>,
        yDomain: ClosedRange<Double>,
        theme: PeakmonTheme,
    ) {
        drawMinMaxRangeBands(
            line,
            buckets: orderedBuckets,
            in: &context,
            plotRect: plotRect,
            xDomain: xDomain,
            yDomain: yDomain,
            theme: theme,
        )

        var segment: [CGPoint] = []
        var previousBucket: MetricHistoryBucket?
        for bucket in orderedBuckets {
            if let previousBucket {
                let gap = bucket.startDate.timeIntervalSince(previousBucket.startDate)
                if gap > solidContinuityTolerance(previous: previousBucket, current: bucket) {
                    drawSegment(segment, seriesIndex: seriesIndex, line: line, in: &context, plotRect: plotRect, theme: theme)

                    if gap <= bridgeContinuityTolerance(previous: previousBucket, current: bucket) {
                        drawBridge(
                            from: previousBucket,
                            to: bucket,
                            line: line,
                            in: &context,
                            plotRect: plotRect,
                            xDomain: xDomain,
                            yDomain: yDomain,
                        )
                    }

                    segment.removeAll(keepingCapacity: true)
                }
            }

            segment.append(projected(
                bucket: bucket,
                plotRect: plotRect,
                xDomain: xDomain,
                yDomain: yDomain,
            ))
            previousBucket = bucket
        }
        drawSegment(segment, seriesIndex: seriesIndex, line: line, in: &context, plotRect: plotRect, theme: theme)
    }

    private func drawMinMaxRangeBands(
        _ line: HistoryTimeSparklineSeries,
        buckets orderedBuckets: [MetricHistoryBucket],
        in context: inout GraphicsContext,
        plotRect: CGRect,
        xDomain: ClosedRange<Date>,
        yDomain: ClosedRange<Double>,
        theme: PeakmonTheme,
    ) {
        guard orderedBuckets.count >= 2 else { return }
        var bandBuckets: [MetricHistoryBucket] = []

        func flushBand(_ chunk: [MetricHistoryBucket]) {
            guard chunk.count >= 2 else { return }
            let hasSpread = chunk.contains { $0.max.isFinite && $0.min.isFinite && ($0.max - $0.min) > peakMarkerMinimumDelta * 1.5 }
            guard hasSpread else { return }

            var band = Path()
            let firstTop = projected(bucket: chunk[0], value: chunk[0].max, plotRect: plotRect, xDomain: xDomain, yDomain: yDomain)
            band.move(to: firstTop)
            for b in chunk.dropFirst() {
                band.addLine(to: projected(bucket: b, value: max(b.avg, b.max), plotRect: plotRect, xDomain: xDomain, yDomain: yDomain))
            }
            for b in chunk.reversed() {
                band.addLine(to: projected(bucket: b, value: min(b.avg, b.min), plotRect: plotRect, xDomain: xDomain, yDomain: yDomain))
            }
            band.closeSubpath()

            let opacity = theme.isPixelArt ? 0.16 : 0.10
            context.fill(band, with: .color(line.color.opacity(opacity)))
        }

        var prev: MetricHistoryBucket?
        for bucket in orderedBuckets {
            if let prev, bucket.startDate.timeIntervalSince(prev.startDate) > solidContinuityTolerance(previous: prev, current: bucket) {
                flushBand(bandBuckets)
                bandBuckets.removeAll(keepingCapacity: true)
            }
            bandBuckets.append(bucket)
            prev = bucket
        }
        flushBand(bandBuckets)
    }

    private func drawThresholdPeakMarkers(
        _ line: HistoryTimeSparklineSeries,
        buckets orderedBuckets: [MetricHistoryBucket],
        in context: inout GraphicsContext,
        plotRect: CGRect,
        xDomain: ClosedRange<Date>,
        yDomain: ClosedRange<Double>,
        theme: PeakmonTheme,
    ) {
        for bucket in orderedBuckets {
            guard bucket.max.isFinite,
                  bucket.avg.isFinite,
                  bucket.max > bucket.avg + peakMarkerMinimumDelta,
                  let tint = thresholdTint(for: bucket.max)
            else { continue }

            let averagePoint = projected(
                bucket: bucket,
                value: bucket.avg,
                plotRect: plotRect,
                xDomain: xDomain,
                yDomain: yDomain,
            )
            let peakPoint = projected(
                bucket: bucket,
                value: bucket.max,
                plotRect: plotRect,
                xDomain: xDomain,
                yDomain: yDomain,
            )

            var wick = Path()
            wick.move(to: averagePoint)
            wick.addLine(to: peakPoint)
            context.stroke(
                wick,
                with: .color(tint.opacity(0.80)),
                style: StrokeStyle(lineWidth: theme.isPixelArt ? 1.6 : 1.0, lineCap: .square, dash: [2, 3]),
            )

            switch theme {
            case .minecraft:
                let box = CGRect(x: peakPoint.x - 3.5, y: peakPoint.y - 3.5, width: 7, height: 7)
                context.fill(Path(box), with: .color(Color.black))
                context.fill(Path(box.insetBy(dx: 1.2, dy: 1.2)), with: .color(tint))
            case .terraria:
                var diamond = Path()
                diamond.move(to: CGPoint(x: peakPoint.x, y: peakPoint.y - 4.5))
                diamond.addLine(to: CGPoint(x: peakPoint.x + 4.5, y: peakPoint.y))
                diamond.addLine(to: CGPoint(x: peakPoint.x, y: peakPoint.y + 4.5))
                diamond.addLine(to: CGPoint(x: peakPoint.x - 4.5, y: peakPoint.y))
                diamond.closeSubpath()
                context.fill(diamond, with: .color(tint))
                context.stroke(diamond, with: .color(Color(red: 1.0, green: 0.90, blue: 0.52)), lineWidth: 1)
            case .isaac:
                let outer = CGRect(x: peakPoint.x - 4.5, y: peakPoint.y - 4.5, width: 9.0, height: 9.0)
                context.fill(Path(ellipseIn: outer), with: .color(Color(red: 0.05, green: 0.03, blue: 0.03)))
                context.fill(Path(ellipseIn: outer.insetBy(dx: 1.6, dy: 1.6)), with: .color(tint))
                context.fill(Path(ellipseIn: CGRect(x: peakPoint.x - 1.5, y: peakPoint.y - 1.9, width: 1.9, height: 1.9)), with: .color(.white.opacity(0.88)))
            case .metro:
                context.fill(Path(CGRect(x: peakPoint.x - 3.5, y: peakPoint.y - 3.5, width: 7, height: 7)), with: .color(tint))
            case .liquidGlass:
                let radius: CGFloat = 3.5
                context.fill(
                    Path(ellipseIn: CGRect(
                        x: peakPoint.x - radius,
                        y: peakPoint.y - radius,
                        width: radius * 2,
                        height: radius * 2,
                    )),
                    with: .color(tint.opacity(0.9)),
                )
            }
        }
    }

    private func solidContinuityTolerance(
        previous: MetricHistoryBucket,
        current: MetricHistoryBucket,
    ) -> TimeInterval {
        max(max(previous.resolution, current.resolution) * 3, range.solidLineTolerance)
    }

    private func bridgeContinuityTolerance(
        previous: MetricHistoryBucket,
        current: MetricHistoryBucket,
    ) -> TimeInterval {
        max(max(previous.resolution, current.resolution) * 3, range.bridgeLineTolerance)
    }

    private func thresholdTint(for value: Double) -> Color? {
        thresholdBands
            .sorted { $0.lowerBound > $1.lowerBound }
            .first { value >= $0.lowerBound }?
            .tint
            .color
    }

    private func thresholdPeakValue(for bucket: MetricHistoryBucket) -> Double? {
        guard bucket.max.isFinite,
              bucket.avg.isFinite,
              bucket.max > bucket.avg + peakMarkerMinimumDelta,
              thresholdTint(for: bucket.max) != nil
        else { return nil }
        return bucket.max
    }

    private func drawBarSeries(
        _ line: HistoryTimeSparklineSeries,
        buckets orderedBuckets: [MetricHistoryBucket],
        index: Int,
        count: Int,
        in context: inout GraphicsContext,
        plotRect: CGRect,
        xDomain: ClosedRange<Date>,
        yDomain: ClosedRange<Double>,
        theme: PeakmonTheme,
    ) {
        let xSpan = max(xDomain.upperBound.timeIntervalSince(xDomain.lowerBound), 0.001)
        for bucket in orderedBuckets {
            guard bucket.avg > yDomain.lowerBound else { continue }
            let point = projected(
                bucket: bucket,
                plotRect: plotRect,
                xDomain: xDomain,
                yDomain: yDomain,
            )
            let naturalWidth = plotRect.width * bucket.resolution / xSpan
            let groupWidth = min(max(naturalWidth * 0.82, 5), 24)
            let spacing: CGFloat = count > 1 ? 2 : 0
            let barWidth = max(2.5, (groupWidth - spacing * CGFloat(count - 1)) / CGFloat(count))
            let x = point.x - groupWidth * 0.5 + CGFloat(index) * (barWidth + spacing)
            let height = max(0, plotRect.maxY - point.y)
            guard height > 0 else { continue }
            let rect = CGRect(
                x: x,
                y: plotRect.maxY - height,
                width: barWidth,
                height: height,
            )

            switch theme {
            case .liquidGlass:
                context.fill(
                    Path(roundedRect: rect, cornerRadius: min(2.5, barWidth * 0.5)),
                    with: .color(line.color.opacity(0.84)),
                )
            case .minecraft:
                context.fill(Path(rect), with: .color(line.color.opacity(0.90)))
                context.fill(Path(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: min(2, rect.height))), with: .color(Color.white.opacity(0.42)))
                context.stroke(Path(rect), with: .color(Color.black.opacity(0.82)), lineWidth: 1.0)
            case .terraria:
                context.fill(Path(rect), with: .color(line.color.opacity(0.88)))
                context.fill(Path(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: min(2, rect.height))), with: .color(Color(red: 1.0, green: 0.92, blue: 0.56).opacity(0.75)))
                context.stroke(Path(rect), with: .color(Color(red: 0.05, green: 0.04, blue: 0.14).opacity(0.85)), lineWidth: 1.0)
            case .isaac:
                let ink = Color(red: 0.06, green: 0.04, blue: 0.04)
                context.fill(Path(rect), with: .color(line.color.opacity(0.88)))
                context.fill(Path(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: min(2, rect.height))), with: .color(Color.white.opacity(0.35)))
                context.stroke(Path(rect), with: .color(ink), lineWidth: 1.4)
            case .metro:
                context.fill(Path(rect), with: .color(line.color.opacity(0.90)))
            }
        }
    }

    private func drawSegment(
        _ rawPoints: [CGPoint],
        seriesIndex: Int,
        line: HistoryTimeSparklineSeries,
        in context: inout GraphicsContext,
        plotRect: CGRect,
        theme: PeakmonTheme,
    ) {
        guard let first = rawPoints.first else { return }
        guard rawPoints.count >= 2 else {
            let radius = max(lineWidth, 2.0)
            context.fill(
                Path(ellipseIn: CGRect(
                    x: first.x - radius,
                    y: first.y - radius,
                    width: radius * 2,
                    height: radius * 2,
                )),
                with: .color(line.color),
            )
            return
        }

        let points: [CGPoint] = switch theme {
        case .minecraft, .terraria:
            finePixelSteps(from: rawPoints, grid: 1.5, plotRect: plotRect)
        case .metro:
            finePixelSteps(from: rawPoints, grid: 1.0, plotRect: plotRect)
        case .liquidGlass, .isaac:
            rawPoints
        }

        var areaPath = Path()
        areaPath.move(to: CGPoint(x: points[0].x, y: plotRect.maxY))
        for point in points {
            areaPath.addLine(to: point)
        }
        areaPath.addLine(to: CGPoint(x: points.last!.x, y: plotRect.maxY))
        areaPath.closeSubpath()

        var linePath = Path()
        linePath.move(to: points[0])
        for point in points.dropFirst() {
            linePath.addLine(to: point)
        }

        switch theme {
        case .liquidGlass:
            context.fill(
                areaPath,
                with: .linearGradient(
                    Gradient(colors: [line.color.opacity(line.fillOpacity), line.color.opacity(0)]),
                    startPoint: CGPoint(x: plotRect.midX, y: plotRect.minY),
                    endPoint: CGPoint(x: plotRect.midX, y: plotRect.maxY),
                ),
            )
            context.stroke(
                linePath,
                with: .color(line.color),
                style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round),
            )

        case .minecraft:
            // Discrete voxel matrix scan cells under the curve!
            var scanCtx = context
            scanCtx.clip(to: areaPath)
            scanCtx.fill(
                Path(plotRect),
                with: .linearGradient(
                    Gradient(colors: [
                        line.color.opacity(min(0.38, line.fillOpacity * 2.2)),
                        line.color.opacity(0.05),
                    ]),
                    startPoint: CGPoint(x: plotRect.midX, y: plotRect.minY),
                    endPoint: CGPoint(x: plotRect.midX, y: plotRect.maxY),
                ),
            )
            var sy = floor(plotRect.minY)
            while sy < plotRect.maxY {
                scanCtx.fill(Path(CGRect(x: plotRect.minX, y: sy, width: plotRect.width, height: 2.2)), with: .color(line.color.opacity(min(0.24, line.fillOpacity * 1.5))))
                sy += 4.0
            }
            var sx = floor(plotRect.minX)
            while sx < plotRect.maxX {
                scanCtx.fill(Path(CGRect(x: sx, y: plotRect.minY, width: 1.0, height: plotRect.height)), with: .color(Color.black.opacity(0.32)))
                sx += 5.0
            }
            context.stroke(
                linePath,
                with: .color(Color.black.opacity(0.88)),
                style: StrokeStyle(lineWidth: lineWidth + 2.0, lineCap: .square, lineJoin: .miter),
            )
            context.stroke(
                linePath,
                with: .color(line.color),
                style: StrokeStyle(lineWidth: max(2.2, lineWidth), lineCap: .square, lineJoin: .miter),
            )

        case .terraria:
            context.fill(
                areaPath,
                with: .linearGradient(
                    Gradient(stops: [
                        .init(color: line.color.opacity(min(0.44, line.fillOpacity * 2.5)), location: 0.0),
                        .init(color: line.color.opacity(min(0.18, line.fillOpacity * 1.1)), location: 0.6),
                        .init(color: line.color.opacity(0.03), location: 1.0),
                    ]),
                    startPoint: CGPoint(x: plotRect.midX, y: plotRect.minY),
                    endPoint: CGPoint(x: plotRect.midX, y: plotRect.maxY),
                ),
            )
            context.stroke(
                linePath,
                with: .color(line.color.opacity(0.32)),
                style: StrokeStyle(lineWidth: lineWidth + 3.4, lineCap: .round, lineJoin: .round),
            )
            context.stroke(
                linePath,
                with: .color(line.color),
                style: StrokeStyle(lineWidth: max(2.2, lineWidth), lineCap: .square, lineJoin: .miter),
            )

        case .isaac:
            // Pen-and-ink diagonal crosshatching (`///`) on stained aged ledger parchment!
            let ink = Color(red: 0.05, green: 0.03, blue: 0.03)
            var hatchCtx = context
            hatchCtx.clip(to: areaPath)
            hatchCtx.fill(
                Path(plotRect),
                with: .linearGradient(
                    Gradient(stops: [
                        .init(color: line.color.opacity(min(0.42, line.fillOpacity * 2.4)), location: 0.0),
                        .init(color: line.color.opacity(min(0.16, line.fillOpacity * 1.1)), location: 0.65),
                        .init(color: line.color.opacity(0.04), location: 1.0),
                    ]),
                    startPoint: CGPoint(x: plotRect.midX, y: plotRect.minY),
                    endPoint: CGPoint(x: plotRect.midX, y: plotRect.maxY),
                ),
            )
            var hatch = Path()
            let diag = plotRect.height + 16
            var hx = plotRect.minX - diag
            while hx < plotRect.maxX + diag {
                if seriesIndex.isMultiple(of: 2) {
                    hatch.move(to: CGPoint(x: hx, y: plotRect.maxY + 2))
                    hatch.addLine(to: CGPoint(x: hx + diag * 0.78, y: plotRect.minY - 2))
                } else {
                    hatch.move(to: CGPoint(x: hx, y: plotRect.minY - 2))
                    hatch.addLine(to: CGPoint(x: hx + diag * 0.78, y: plotRect.maxY + 2))
                }
                hx += 6.5
            }
            hatchCtx.stroke(hatch, with: .color(ink.opacity(0.38)), lineWidth: 1.1)

            context.stroke(
                linePath,
                with: .color(ink.opacity(0.95)),
                style: StrokeStyle(lineWidth: lineWidth + 2.6, lineCap: .round, lineJoin: .round),
            )
            context.stroke(
                linePath,
                with: .color(line.color),
                style: StrokeStyle(lineWidth: max(2.4, lineWidth), lineCap: .round, lineJoin: .round),
            )

        case .metro:
            context.fill(areaPath, with: .color(line.color.opacity(min(0.22, line.fillOpacity * 1.3))))
            context.stroke(
                linePath,
                with: .color(line.color),
                style: StrokeStyle(lineWidth: max(2.1, lineWidth), lineCap: .square, lineJoin: .miter),
            )
        }
    }

    private func finePixelSteps(from rawPoints: [CGPoint], grid: CGFloat, plotRect: CGRect) -> [CGPoint] {
        guard rawPoints.count >= 2 else { return rawPoints }
        var dense: [CGPoint] = [rawPoints[0]]
        for i in 1..<rawPoints.count {
            let a = rawPoints[i - 1]
            let b = rawPoints[i]
            let dx = abs(b.x - a.x)
            if dx > 4.5 {
                let steps = min(24, Int(ceil(dx / 3.5)))
                for s in 1..<steps {
                    let f = CGFloat(s) / CGFloat(steps)
                    dense.append(CGPoint(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f))
                }
            }
            dense.append(b)
        }

        var stepped: [CGPoint] = []
        stepped.reserveCapacity(dense.count * 2)
        for (i, pt) in dense.enumerated() {
            let sx = min(max((pt.x / grid).rounded() * grid, plotRect.minX), plotRect.maxX)
            let sy = min(max((pt.y / grid).rounded() * grid, plotRect.minY), plotRect.maxY)
            if i > 0, let prev = stepped.last, abs(sx - prev.x) >= 0.5 {
                stepped.append(CGPoint(x: sx, y: prev.y))
            }
            stepped.append(CGPoint(x: sx, y: sy))
        }
        return stepped
    }

    private func drawBridge(
        from previous: MetricHistoryBucket,
        to current: MetricHistoryBucket,
        line: HistoryTimeSparklineSeries,
        in context: inout GraphicsContext,
        plotRect: CGRect,
        xDomain: ClosedRange<Date>,
        yDomain: ClosedRange<Double>,
    ) {
        let p0 = projected(bucket: previous, plotRect: plotRect, xDomain: xDomain, yDomain: yDomain)
        let p1 = projected(bucket: current, plotRect: plotRect, xDomain: xDomain, yDomain: yDomain)

        var path = Path()
        path.move(to: p0)
        path.addLine(to: p1)

        context.stroke(
            path,
            with: .color(line.color.opacity(0.42)),
            style: StrokeStyle(
                lineWidth: max(1.2, lineWidth * 0.8),
                lineCap: .square,
                lineJoin: .miter,
                dash: [5, 6],
            ),
        )
    }

    private func plotRect(for size: CGSize) -> CGRect {
        let top: CGFloat = 12
        let leading: CGFloat = 68
        let bottom: CGFloat = 38
        let trailing: CGFloat = 22
        return CGRect(
            x: leading,
            y: top,
            width: max(1, size.width - leading - trailing),
            height: max(1, size.height - top - bottom),
        )
    }

    private func drawCoordinatePlane(
        in context: inout GraphicsContext,
        plotRect: CGRect,
        xDomain: ClosedRange<Date>,
        yDomain: ClosedRange<Double>,
        theme: PeakmonTheme,
        isDark _: Bool,
    ) {
        switch theme {
        case .liquidGlass:
            break
        case .minecraft:
            context.fill(Path(plotRect), with: .color(Color(red: 0.055, green: 0.062, blue: 0.072).opacity(0.94)))
            let cell = Color(red: 0.34, green: 0.88, blue: 0.38).opacity(0.05)
            var gx = plotRect.minX + 12
            while gx < plotRect.maxX - 2 {
                context.fill(Path(CGRect(x: gx, y: plotRect.minY + 2, width: 1, height: plotRect.height - 4)), with: .color(cell))
                gx += 12
            }
        case .terraria:
            context.fill(
                Path(plotRect),
                with: .linearGradient(
                    Gradient(colors: [
                        Color(red: 0.035, green: 0.045, blue: 0.14).opacity(0.90),
                        Color(red: 0.07, green: 0.10, blue: 0.24).opacity(0.86),
                    ]),
                    startPoint: CGPoint(x: plotRect.midX, y: plotRect.minY),
                    endPoint: CGPoint(x: plotRect.midX, y: plotRect.maxY),
                ),
            )
        case .isaac:
            // Backed by real `isaac_chart_paper` vellum!
            break
        case .metro:
            context.fill(Path(plotRect), with: .color(Color.black.opacity(0.32)))
        }

        drawThresholdBands(in: &context, plotRect: plotRect, yDomain: yDomain)

        let gridColor: Color = switch theme {
        case .minecraft: Color(red: 0.42, green: 0.90, blue: 0.45).opacity(0.11)
        case .terraria: Color(red: 0.48, green: 0.72, blue: 1.0).opacity(0.14)
        case .isaac: Color(red: 0.12, green: 0.07, blue: 0.05).opacity(0.26)
        case .metro: Color.white.opacity(0.11)
        case .liquidGlass: Color.gray.opacity(0.13)
        }

        for tick in yTicks(for: yDomain) {
            let y = yPosition(for: tick, in: plotRect, yDomain: yDomain)
            var path = Path()
            path.move(to: CGPoint(x: plotRect.minX, y: y))
            path.addLine(to: CGPoint(x: plotRect.maxX, y: y))
            context.stroke(path, with: .color(gridColor), lineWidth: theme.isPixelArt ? 1.0 : 0.6)
        }

        for tick in xTicks(for: xDomain) {
            let x = xPosition(for: tick, in: plotRect, xDomain: xDomain)
            var path = Path()
            path.move(to: CGPoint(x: x, y: plotRect.minY))
            path.addLine(to: CGPoint(x: x, y: plotRect.maxY))
            context.stroke(path, with: .color(gridColor.opacity(0.75)), lineWidth: theme.isPixelArt ? 1.0 : 0.6)
        }
    }

    private func drawThresholdBands(
        in context: inout GraphicsContext,
        plotRect: CGRect,
        yDomain: ClosedRange<Double>,
    ) {
        for band in thresholdBands {
            let lower = max(band.lowerBound, yDomain.lowerBound)
            let upper = min(band.upperBound, yDomain.upperBound)
            guard upper > lower else { continue }

            let yTop = yPosition(for: upper, in: plotRect, yDomain: yDomain)
            let yBottom = yPosition(for: lower, in: plotRect, yDomain: yDomain)
            let rect = CGRect(
                x: plotRect.minX,
                y: min(yTop, yBottom),
                width: plotRect.width,
                height: max(1, abs(yBottom - yTop)),
            )
            context.fill(Path(rect), with: .color(band.tint.color.opacity(0.08)))

            let thresholdY = yPosition(for: lower, in: plotRect, yDomain: yDomain)
            var thresholdLine = Path()
            thresholdLine.move(to: CGPoint(x: plotRect.minX, y: thresholdY))
            thresholdLine.addLine(to: CGPoint(x: plotRect.maxX, y: thresholdY))
            context.stroke(
                thresholdLine,
                with: .color(band.tint.color.opacity(0.48)),
                style: StrokeStyle(lineWidth: 1.0, dash: [4, 4]),
            )
        }
    }

    private func drawAxes(
        in context: inout GraphicsContext,
        plotRect: CGRect,
        xDomain: ClosedRange<Date>,
        yDomain: ClosedRange<Double>,
        theme: PeakmonTheme,
        isDark _: Bool,
    ) {
        switch theme {
        case .minecraft:
            let w = plotRect.width
            let h = plotRect.height
            context.fill(Path(CGRect(x: plotRect.minX, y: plotRect.minY, width: w, height: 2.2)), with: .color(Color.black.opacity(0.92)))
            context.fill(Path(CGRect(x: plotRect.minX, y: plotRect.minY, width: 2.2, height: h)), with: .color(Color.black.opacity(0.92)))
            context.fill(Path(CGRect(x: plotRect.minX, y: plotRect.maxY - 2.0, width: w, height: 2.0)), with: .color(Color.white.opacity(0.26)))
            context.fill(Path(CGRect(x: plotRect.maxX - 2.0, y: plotRect.minY, width: 2.0, height: h)), with: .color(Color.white.opacity(0.26)))
        case .terraria:
            let gold = Color(red: 0.96, green: 0.78, blue: 0.30)
            context.stroke(Path(plotRect), with: .color(Color(red: 0.04, green: 0.03, blue: 0.11)), lineWidth: 2)
            context.stroke(Path(plotRect.insetBy(dx: 1, dy: 1)), with: .color(gold.opacity(0.72)), lineWidth: 1.3)
            for (cx, cy) in [(plotRect.minX + 2, plotRect.minY + 2), (plotRect.maxX - 6, plotRect.minY + 2), (plotRect.minX + 2, plotRect.maxY - 6), (plotRect.maxX - 6, plotRect.maxY - 6)] {
                context.fill(Path(CGRect(x: cx, y: cy, width: 4, height: 4)), with: .color(gold))
                context.fill(Path(CGRect(x: cx + 1, y: cy + 1, width: 2, height: 2)), with: .color(Color(red: 0.94, green: 0.22, blue: 0.34)))
            }
        case .isaac:
            let ink = Color(red: 0.05, green: 0.03, blue: 0.03)
            let wobbly = IsaacWobblyRectShape(seed: 241, amplitude: 1.5).path(in: plotRect)
            context.stroke(wobbly, with: .color(ink), lineWidth: 2.6)
            let staple = Color(red: 0.58, green: 0.55, blue: 0.52)
            for (sx, sy) in [(plotRect.minX + 5, plotRect.minY + 4), (plotRect.maxX - 11, plotRect.minY + 4), (plotRect.minX + 5, plotRect.maxY - 7), (plotRect.maxX - 11, plotRect.maxY - 7)] {
                context.fill(Path(CGRect(x: sx - 1, y: sy - 1, width: 7, height: 4)), with: .color(ink))
                context.fill(Path(CGRect(x: sx, y: sy, width: 5, height: 2)), with: .color(staple))
            }
        case .metro:
            context.stroke(Path(plotRect), with: .color(Color.white.opacity(0.22)), lineWidth: 1.0)
        case .liquidGlass:
            let axisColor = Color.gray.opacity(0.36)
            var axes = Path()
            axes.move(to: CGPoint(x: plotRect.minX, y: plotRect.minY))
            axes.addLine(to: CGPoint(x: plotRect.minX, y: plotRect.maxY))
            axes.addLine(to: CGPoint(x: plotRect.maxX, y: plotRect.maxY))
            context.stroke(axes, with: .color(axisColor), lineWidth: 0.8)
        }

        let tickColor: Color = switch theme {
        case .terraria: Color(red: 0.96, green: 0.84, blue: 0.54)
        case .isaac: Color(red: 0.88, green: 0.80, blue: 0.68)
        case .minecraft: Color(red: 0.86, green: 0.86, blue: 0.86)
        case .metro: Color.white.opacity(0.75)
        case .liquidGlass: Color.secondary
        }
        let labelFont: Font = theme.isPixelArt ? .peakmonPixel(size: 9.0) : .caption2.monospacedDigit()

        for tick in yTicks(for: yDomain) {
            let y = yPosition(for: tick, in: plotRect, yDomain: yDomain)
            var tickPath = Path()
            tickPath.move(to: CGPoint(x: plotRect.minX - 4, y: y))
            tickPath.addLine(to: CGPoint(x: plotRect.minX, y: y))
            context.stroke(tickPath, with: .color(tickColor.opacity(0.6)), lineWidth: 1.0)

            context.draw(
                Text(formatMetricValue(tick, unit: unit))
                    .font(labelFont)
                    .foregroundStyle(tickColor),
                at: CGPoint(x: plotRect.minX - 8, y: y),
                anchor: .trailing,
            )
        }

        let ticks = xTicks(for: xDomain)
        for (index, tick) in ticks.enumerated() {
            let x = xPosition(for: tick, in: plotRect, xDomain: xDomain)
            var tickPath = Path()
            tickPath.move(to: CGPoint(x: x, y: plotRect.maxY))
            tickPath.addLine(to: CGPoint(x: x, y: plotRect.maxY + 4))
            context.stroke(tickPath, with: .color(tickColor.opacity(0.6)), lineWidth: 1.0)

            context.draw(
                Text(timeLabel(for: tick, domain: xDomain))
                    .font(labelFont)
                    .foregroundStyle(tickColor),
                at: CGPoint(x: x, y: plotRect.maxY + 16),
                anchor: xTickLabelAnchor(index: index, count: ticks.count),
            )
        }
    }

    private func hoverSnapshot(
        location: CGPoint?,
        size: CGSize,
        xDomain: ClosedRange<Date>,
        yDomain: ClosedRange<Double>,
    ) -> HistoryChartHoverSnapshot? {
        guard let location else { return nil }
        let plotRect = plotRect(for: size)
        guard plotRect.contains(location) else { return nil }

        let date = date(forX: location.x, in: plotRect, xDomain: xDomain)
        let items = series.compactMap { line -> HistoryChartHoverItem? in
            guard let bucket = nearestBucket(to: date, in: line.buckets, xDomain: xDomain) else { return nil }
            return HistoryChartHoverItem(
                id: line.id,
                label: line.label,
                value: bucket.avg,
                peakValue: thresholdPeakValue(for: bucket),
                unit: bucket.unit,
                color: line.color,
                point: projected(bucket: bucket, plotRect: plotRect, xDomain: xDomain, yDomain: yDomain),
            )
        }
        guard !items.isEmpty else { return nil }

        return HistoryChartHoverSnapshot(
            x: xPosition(for: date, in: plotRect, xDomain: xDomain),
            date: date,
            items: items,
        )
    }

    private func date(
        forX x: CGFloat,
        in plotRect: CGRect,
        xDomain: ClosedRange<Date>,
    ) -> Date {
        let xSpan = max(xDomain.upperBound.timeIntervalSince(xDomain.lowerBound), 0.001)
        let fraction = Double(min(max((x - plotRect.minX) / max(plotRect.width, 1), 0), 1))
        return xDomain.lowerBound.addingTimeInterval(xSpan * fraction)
    }

    private func nearestBucket(
        to date: Date,
        in buckets: [MetricHistoryBucket],
        xDomain: ClosedRange<Date>,
    ) -> MetricHistoryBucket? {
        let candidates = buckets
            .filter { $0.avg.isFinite && bucketOverlaps($0, xDomain: xDomain) }
        guard !candidates.isEmpty else { return nil }

        let best = candidates.min {
            bucketDistance(from: date, to: $0) < bucketDistance(from: date, to: $1)
        }
        guard let best else { return nil }

        let tolerance = max(best.resolution * 4, range.hoverSnapTolerance)
        guard bucketDistance(from: date, to: best) <= tolerance else { return nil }
        return best
    }

    private func bucketDistance(from date: Date, to bucket: MetricHistoryBucket) -> TimeInterval {
        let start = bucket.startDate
        let end = start.addingTimeInterval(bucket.resolution)
        if date < start {
            return start.timeIntervalSince(date)
        }
        if date > end {
            return date.timeIntervalSince(end)
        }
        return 0
    }

    private func projected(
        bucket: MetricHistoryBucket,
        plotRect: CGRect,
        xDomain: ClosedRange<Date>,
        yDomain: ClosedRange<Double>,
    ) -> CGPoint {
        projected(
            bucket: bucket,
            value: bucket.avg,
            plotRect: plotRect,
            xDomain: xDomain,
            yDomain: yDomain,
        )
    }

    private func projected(
        bucket: MetricHistoryBucket,
        value: Double,
        plotRect: CGRect,
        xDomain: ClosedRange<Date>,
        yDomain: ClosedRange<Double>,
    ) -> CGPoint {
        let xSpan = max(xDomain.upperBound.timeIntervalSince(xDomain.lowerBound), 0.001)
        let x = xPosition(for: bucketMidpoint(bucket), in: plotRect, xDomain: xDomain, xSpan: xSpan)
        let y = yPosition(for: value, in: plotRect, yDomain: yDomain)
        return CGPoint(x: x, y: y)
    }

    private func bucketMidpoint(_ bucket: MetricHistoryBucket) -> Date {
        bucket.startDate.addingTimeInterval(bucket.resolution * 0.5)
    }

    private func xPosition(
        for date: Date,
        in plotRect: CGRect,
        xDomain: ClosedRange<Date>,
        xSpan: TimeInterval? = nil,
    ) -> CGFloat {
        let span = max(xSpan ?? xDomain.upperBound.timeIntervalSince(xDomain.lowerBound), 0.001)
        let fraction = date.timeIntervalSince(xDomain.lowerBound) / span
        return plotRect.minX + CGFloat(min(max(fraction, 0), 1)) * plotRect.width
    }

    private func yPosition(
        for value: Double,
        in plotRect: CGRect,
        yDomain: ClosedRange<Double>,
    ) -> CGFloat {
        let ySpan = yDomain.upperBound - yDomain.lowerBound
        let yFrac = (value - yDomain.lowerBound) / max(ySpan, 0.001)
        return plotRect.maxY - CGFloat(min(max(yFrac, 0), 1)) * plotRect.height
    }

    private func xTicks(for domain: ClosedRange<Date>) -> [Date] {
        let span = domain.upperBound.timeIntervalSince(domain.lowerBound)
        return [0.0, 0.25, 0.5, 0.75, 1.0].map {
            domain.lowerBound.addingTimeInterval(span * $0)
        }
    }

    private func xTickLabelAnchor(index: Int, count: Int) -> UnitPoint {
        if index == 0 {
            return .topLeading
        }
        if index == count - 1 {
            return .topTrailing
        }
        return .top
    }

    private func yTicks(for domain: ClosedRange<Double>) -> [Double] {
        let span = domain.upperBound - domain.lowerBound
        guard span > 0 else { return [domain.lowerBound] }
        return (0 ... 4).map {
            domain.lowerBound + span * Double($0) / 4
        }
    }

    private func timeLabel(for date: Date, domain: ClosedRange<Date>) -> String {
        let span = domain.upperBound.timeIntervalSince(domain.lowerBound)
        if span < 5 * 60 {
            return date.formatted(.dateTime.hour().minute().second())
        }
        return date.formatted(date: .omitted, time: .shortened)
    }

    private func resolvedXDomain() -> ClosedRange<Date> {
        capturedAt.addingTimeInterval(-range.duration) ... capturedAt
    }

    private func resolvedYDomain() -> ClosedRange<Double> {
        var minValue: Double = .greatestFiniteMagnitude
        var maxValue: Double = -.greatestFiniteMagnitude

        for line in series {
            for bucket in line.buckets {
                if bucket.min.isFinite {
                    minValue = min(minValue, bucket.min)
                }
                if bucket.max.isFinite {
                    maxValue = max(maxValue, bucket.max)
                }
            }
        }

        let lower = yMin ?? (minValue == .greatestFiniteMagnitude ? 0 : minValue)
        guard maxValue != -.greatestFiniteMagnitude else {
            return lower ... max(yMax ?? 1, lower + 1)
        }

        if unit == .percent, lower == 0, yMax == 100 {
            return lower ... percentUpperBound(for: maxValue)
        }

        let upperBase: Double = {
            if let yMax { return yMax }
            let semanticThreshold = thresholdBands
                .filter { maxValue >= $0.lowerBound * 0.9 }
                .map(\.upperBound)
                .max()
            return max(maxValue * 1.15, semanticThreshold ?? 0)
        }()
        return lower ... max(upperBase, lower + 1)
    }

    private func percentUpperBound(for maxValue: Double) -> Double {
        let padded = max(maxValue * 1.18, 1)
        for step in [25.0, 50.0, 75.0, 100.0] where padded <= step {
            return step
        }
        return 100
    }
}
