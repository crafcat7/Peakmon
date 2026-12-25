//
//  MetricSparklineView.swift
//  PeakmonUI
//
//  Compact rolling-window line chart for cards and popovers, with
//  theme-specific curve geometry:
//    • liquidGlass: smooth anti-aliased curve + linear vertical fade
//    • minecraft:   orthogonal 2pt pixel staircase + scanline dithered fill
//    • terraria:    3pt-quantized pixel staircase + 2-band 16-bit arcane fill
//    • metro:       sharp mitered geometric polyline + pure flat solid fill
//

import PeakmonCore
import SwiftUI

public struct SparklineStyle: Sendable {
    public var color: Color
    public var fillOpacity: Double
    public var lineWidth: CGFloat
    public var yMin: Double?
    public var yMax: Double?

    public init(
        color: Color = .accentColor,
        fillOpacity: Double = 0.18,
        lineWidth: CGFloat = 1.5,
        yMin: Double? = 0,
        yMax: Double? = 100,
    ) {
        self.color = color
        self.fillOpacity = fillOpacity
        self.lineWidth = lineWidth
        self.yMin = yMin
        self.yMax = yMax
    }

    public static let cpu = SparklineStyle(color: .blue)
    public static let memory = SparklineStyle(color: .green)
    public static let battery = SparklineStyle(color: .orange)
    public static let disk = SparklineStyle(color: .cyan, yMin: 0, yMax: nil)
    public static let network = SparklineStyle(color: .pink, yMin: 0, yMax: nil)
}

public struct SparklineSeries: Identifiable, Sendable, Equatable {
    public let id: String
    public let samples: [MetricSample]
    public let color: Color
    public let fillOpacity: Double

    public init(
        id: String,
        samples: [MetricSample],
        color: Color,
        fillOpacity: Double = 0.14,
    ) {
        self.id = id
        self.samples = samples
        self.color = color
        self.fillOpacity = fillOpacity
    }

    public static func == (lhs: SparklineSeries, rhs: SparklineSeries) -> Bool {
        lhs.id == rhs.id
            && lhs.color == rhs.color
            && lhs.fillOpacity == rhs.fillOpacity
            && lhs.samples.count == rhs.samples.count
            && zip(lhs.samples, rhs.samples).allSatisfy { a, b in
                a.kind == b.kind
                    && a.unit == b.unit
                    && a.value == b.value
                    && a.timestamp == b.timestamp
            }
    }
}

public struct MetricSparklineView: View {
    @Environment(\.peakmonTheme) private var theme

    private let series: [SparklineSeries]
    private let lineWidth: CGFloat
    private let yMin: Double?
    private let yMax: Double?

    public init(
        series: [SparklineSeries],
        lineWidth: CGFloat = 1.5,
        yMin: Double? = 0,
        yMax: Double? = nil,
    ) {
        self.series = series
        self.lineWidth = lineWidth
        self.yMin = yMin
        self.yMax = yMax
    }

    public init(samples: [MetricSample], style: SparklineStyle = .cpu) {
        self.init(
            series: [
                SparklineSeries(
                    id: "default",
                    samples: samples,
                    color: style.color,
                    fillOpacity: style.fillOpacity,
                ),
            ],
            lineWidth: style.lineWidth,
            yMin: style.yMin,
            yMax: style.yMax,
        )
    }

    public var body: some View {
        let yDomain = resolvedYDomain()
        let activeTheme = theme

        Canvas(rendersAsynchronously: false) { context, size in
            guard size.width > 0, size.height > 0 else { return }
            guard yDomain.upperBound > yDomain.lowerBound else { return }

            if activeTheme.isPixelArt {
                drawPixelBackdropGrid(in: &context, size: size, theme: activeTheme)
            } else if activeTheme == .metro {
                let baseline = CGRect(x: 0, y: size.height - 1, width: size.width, height: 1)
                context.fill(Path(baseline), with: .color(Color.primary.opacity(0.12)))
            }

            for line in series where line.samples.count >= 2 {
                drawSeries(
                    line,
                    in: &context,
                    size: size,
                    yDomain: yDomain,
                    theme: activeTheme,
                )
            }
        }
        .clipped()
    }

    // MARK: - Drawing

    private func drawPixelBackdropGrid(
        in context: inout GraphicsContext,
        size: CGSize,
        theme: PeakmonTheme,
    ) {
        let gridColor = theme == .minecraft
            ? Color.primary.opacity(0.06)
            : Color(red: 0.45, green: 0.58, blue: 0.95).opacity(0.09)
        let stepY = max(8, floor(size.height / 3))
        var y = stepY
        while y < size.height - 2 {
            context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(gridColor))
            y += stepY
        }
    }

    private func drawSeries(
        _ line: SparklineSeries,
        in context: inout GraphicsContext,
        size: CGSize,
        yDomain: ClosedRange<Double>,
        theme: PeakmonTheme,
    ) {
        let effectiveStroke = theme == .liquidGlass ? lineWidth : max(2.0, lineWidth)
        let strokeInset = min(max(effectiveStroke * 0.5, 1), min(size.width, size.height) * 0.25)
        let plotRect = CGRect(origin: .zero, size: size).insetBy(dx: strokeInset, dy: strokeInset)
        let rawPoints = line.samples.enumerated().map { index, sample -> CGPoint in
            projected(
                sample: sample,
                index: index,
                count: line.samples.count,
                plotRect: plotRect,
                yDomain: yDomain,
            )
        }
        guard rawPoints.count >= 2 else { return }

        switch theme {
        case .liquidGlass:
            var areaPath = Path()
            areaPath.move(to: CGPoint(x: rawPoints[0].x, y: plotRect.maxY))
            for p in rawPoints { areaPath.addLine(to: p) }
            areaPath.addLine(to: CGPoint(x: rawPoints.last!.x, y: plotRect.maxY))
            areaPath.closeSubpath()

            let gradient = Gradient(colors: [
                line.color.opacity(line.fillOpacity),
                line.color.opacity(0),
            ])
            context.fill(
                areaPath,
                with: .linearGradient(
                    gradient,
                    startPoint: CGPoint(x: plotRect.midX, y: plotRect.minY),
                    endPoint: CGPoint(x: plotRect.midX, y: plotRect.maxY),
                ),
            )

            var linePath = Path()
            linePath.move(to: rawPoints[0])
            for p in rawPoints.dropFirst() { linePath.addLine(to: p) }
            context.stroke(
                linePath,
                with: .color(line.color),
                style: StrokeStyle(lineWidth: effectiveStroke, lineCap: .round, lineJoin: .round),
            )

        case .minecraft:
            let stepPoints = pixelStaircasePoints(from: rawPoints, pixelGrid: 2.0, maxColumns: 28, plotRect: plotRect)
            guard stepPoints.count >= 2 else { return }

            var areaPath = Path()
            areaPath.move(to: CGPoint(x: stepPoints[0].x, y: plotRect.maxY))
            for p in stepPoints { areaPath.addLine(to: p) }
            areaPath.addLine(to: CGPoint(x: stepPoints.last!.x, y: plotRect.maxY))
            areaPath.closeSubpath()

            // Dithered pixel scanlines inside the stepped area
            var scanCtx = context
            scanCtx.clip(to: areaPath)
            scanCtx.fill(Path(plotRect), with: .color(line.color.opacity(line.fillOpacity * 0.75)))
            var sy = floor(plotRect.minY)
            while sy < plotRect.maxY {
                scanCtx.fill(
                    Path(CGRect(x: plotRect.minX, y: sy, width: plotRect.width, height: 1.5)),
                    with: .color(line.color.opacity(line.fillOpacity * 0.95)),
                )
                sy += 3
            }

            var linePath = Path()
            linePath.move(to: stepPoints[0])
            for p in stepPoints.dropFirst() { linePath.addLine(to: p) }
            context.stroke(
                linePath,
                with: .color(line.color),
                style: StrokeStyle(lineWidth: 2.0, lineCap: .square, lineJoin: .miter),
            )

        case .terraria:
            let stepPoints = pixelStaircasePoints(from: rawPoints, pixelGrid: 2.5, maxColumns: 32, plotRect: plotRect)
            guard stepPoints.count >= 2 else { return }

            var areaPath = Path()
            areaPath.move(to: CGPoint(x: stepPoints[0].x, y: plotRect.maxY))
            for p in stepPoints { areaPath.addLine(to: p) }
            areaPath.addLine(to: CGPoint(x: stepPoints.last!.x, y: plotRect.maxY))
            areaPath.closeSubpath()

            var bandCtx = context
            bandCtx.clip(to: areaPath)
            let midY = plotRect.minY + plotRect.height * 0.55
            bandCtx.fill(
                Path(CGRect(x: plotRect.minX, y: plotRect.minY, width: plotRect.width, height: midY - plotRect.minY)),
                with: .color(line.color.opacity(min(0.32, line.fillOpacity * 1.9))),
            )
            bandCtx.fill(
                Path(CGRect(x: plotRect.minX, y: midY, width: plotRect.width, height: plotRect.maxY - midY)),
                with: .color(line.color.opacity(min(0.14, line.fillOpacity * 0.85))),
            )

            var linePath = Path()
            linePath.move(to: stepPoints[0])
            for p in stepPoints.dropFirst() { linePath.addLine(to: p) }
            context.stroke(
                linePath,
                with: .color(line.color),
                style: StrokeStyle(lineWidth: 2.0, lineCap: .square, lineJoin: .miter),
            )

        case .isaac:
            // Hand-inked jagged Isaac tear/ichor trace with thick dark ink contour & peak droplets!
            let stepPoints = pixelStaircasePoints(from: rawPoints, pixelGrid: 2.0, maxColumns: 30, plotRect: plotRect)
            guard stepPoints.count >= 2 else { return }

            var areaPath = Path()
            areaPath.move(to: CGPoint(x: stepPoints[0].x, y: plotRect.maxY))
            for p in stepPoints { areaPath.addLine(to: p) }
            areaPath.addLine(to: CGPoint(x: stepPoints.last!.x, y: plotRect.maxY))
            areaPath.closeSubpath()

            context.fill(areaPath, with: .color(line.color.opacity(min(0.24, line.fillOpacity * 1.4))))

            var linePath = Path()
            linePath.move(to: stepPoints[0])
            for p in stepPoints.dropFirst() { linePath.addLine(to: p) }
            context.stroke(
                linePath,
                with: .color(Color(red: 0.06, green: 0.04, blue: 0.04).opacity(0.85)),
                style: StrokeStyle(lineWidth: 3.6, lineCap: .square, lineJoin: .miter),
            )
            context.stroke(
                linePath,
                with: .color(line.color),
                style: StrokeStyle(lineWidth: 2.0, lineCap: .square, lineJoin: .miter),
            )

        case .metro:
            var areaPath = Path()
            areaPath.move(to: CGPoint(x: rawPoints[0].x, y: plotRect.maxY))
            for p in rawPoints { areaPath.addLine(to: p) }
            areaPath.addLine(to: CGPoint(x: rawPoints.last!.x, y: plotRect.maxY))
            areaPath.closeSubpath()

            // Pure flat solid fill — zero vertical fade gradient
            context.fill(areaPath, with: .color(line.color.opacity(min(0.22, line.fillOpacity * 1.2))))

            var linePath = Path()
            linePath.move(to: rawPoints[0])
            for p in rawPoints.dropFirst() { linePath.addLine(to: p) }
            context.stroke(
                linePath,
                with: .color(line.color),
                style: StrokeStyle(lineWidth: effectiveStroke, lineCap: .butt, lineJoin: .miter),
            )
        }
    }

    /// Downsamples dense sample arrays into crisp pixel columns and emits orthogonal (horizontal -> vertical) staircase vertices.
    private func pixelStaircasePoints(
        from points: [CGPoint],
        pixelGrid: CGFloat,
        maxColumns: Int,
        plotRect: CGRect,
    ) -> [CGPoint] {
        guard points.count >= 2 else { return points }
        let strideCount = max(1, points.count / max(4, maxColumns))
        var sampled: [CGPoint] = []
        sampled.reserveCapacity(maxColumns + 2)

        var idx = 0
        while idx < points.count {
            sampled.append(points[idx])
            idx += strideCount
        }
        if let last = points.last, sampled.last != last {
            sampled.append(last)
        }

        func snap(_ v: CGFloat, minBound: CGFloat, maxBound: CGFloat) -> CGFloat {
            let snapped = (v / pixelGrid).rounded() * pixelGrid
            return min(max(snapped, minBound), maxBound)
        }

        var result: [CGPoint] = []
        result.reserveCapacity(sampled.count * 2)
        for (i, pt) in sampled.enumerated() {
            let sx = snap(pt.x, minBound: plotRect.minX, maxBound: plotRect.maxX)
            let sy = snap(pt.y, minBound: plotRect.minY, maxBound: plotRect.maxY)
            if i > 0, let prev = result.last {
                result.append(CGPoint(x: sx, y: prev.y))
            }
            result.append(CGPoint(x: sx, y: sy))
        }
        return result
    }

    private func projected(
        sample: MetricSample,
        index: Int,
        count: Int,
        plotRect: CGRect,
        yDomain: ClosedRange<Double>,
    ) -> CGPoint {
        let xFrac = count <= 1 ? 1 : Double(index) / Double(count - 1)
        let x = plotRect.minX + CGFloat(min(max(xFrac, 0), 1)) * plotRect.width

        let ySpan = yDomain.upperBound - yDomain.lowerBound
        let yFrac = (sample.value - yDomain.lowerBound) / max(ySpan, 0.001)
        let y = plotRect.maxY - CGFloat(min(max(yFrac, 0), 1)) * plotRect.height

        return CGPoint(x: x, y: y)
    }

    private func resolvedYDomain() -> ClosedRange<Double> {
        var minV: Double = .greatestFiniteMagnitude
        var maxV: Double = -.greatestFiniteMagnitude

        for line in series {
            for s in line.samples {
                if s.value < minV { minV = s.value }
                if s.value > maxV { maxV = s.value }
            }
        }

        let yLo = yMin ?? (minV == .greatestFiniteMagnitude ? 0 : minV)
        let yHiBase: Double = {
            if let configured = yMax { return configured }
            if maxV == -.greatestFiniteMagnitude { return 1 }
            return maxV * 1.15
        }()
        let yHi = max(yHiBase, yLo + 1)
        return yLo ... yHi
    }
}
