//
//  MetricSparklineView.swift
//  PeakmonUI
//
//  Tactile, aspect-accurate rolling-window waveform chart for cards and popovers:
//    • liquidGlass: smooth anti-aliased curve + translucent vertical gradient
//    • minecraft:   recessed 3D Redstone oscilloscope well + phosphor grid +
//                   fine 3.2pt-pitch pixel waveform + scanline fill + hot crest caps
//    • terraria:    gilded Enchanted Scrying-Glass well + arcane grid + glowing
//                   aura contour + multi-band jewel fill + diamond crest sparks
//    • isaac:       hand-inked dark cellar ledger well + chalk grid ticks +
//                   thick black-inked organic tear/ichor trace + glossy droplet peaks
//    • metro:       crisp Swiss grid + mitered geometric polyline + pure flat fill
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
    @Environment(\.colorScheme) private var colorScheme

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
        let isDark = colorScheme == .dark

        Canvas(rendersAsynchronously: false) { context, size in
            guard size.width > 4, size.height > 4 else { return }
            guard yDomain.upperBound > yDomain.lowerBound else { return }

            let wellInset: CGFloat = activeTheme.isPixelArt ? 2.5 : (activeTheme == .metro ? 1.0 : 0.0)
            drawChartWell(in: &context, size: size, theme: activeTheme, isDark: isDark)

            let innerRect = CGRect(origin: .zero, size: size).insetBy(dx: wellInset + 1.5, dy: wellInset + 2.5)
            guard innerRect.width > 4, innerRect.height > 4 else { return }

            var plotCtx = context
            plotCtx.clip(to: Path(CGRect(origin: .zero, size: size).insetBy(dx: wellInset, dy: wellInset)))

            for line in series where line.samples.count >= 2 {
                drawSeries(
                    line,
                    in: &plotCtx,
                    plotRect: innerRect,
                    yDomain: yDomain,
                    theme: activeTheme,
                )
            }

            drawWellForegroundBorder(in: &context, size: size, theme: activeTheme, isDark: isDark)
        }
        .clipped()
    }

    // MARK: - Recessed Theme Chart Wells

    private func drawChartWell(
        in context: inout GraphicsContext,
        size: CGSize,
        theme: PeakmonTheme,
        isDark: Bool,
    ) {
        let rect = CGRect(origin: .zero, size: size)
        switch theme {
        case .liquidGlass:
            break

        case .minecraft:
            // Recessed dark Redstone CRT / furnace screen well + subtle phosphor grid
            context.fill(Path(rect), with: .color(Color(red: 0.07, green: 0.08, blue: 0.09).opacity(0.88)))
            let gridColor = Color(red: 0.34, green: 0.88, blue: 0.38).opacity(0.08)
            var gx: CGFloat = 14
            while gx < size.width - 2 {
                context.fill(Path(CGRect(x: gx, y: 2, width: 1, height: size.height - 4)), with: .color(gridColor))
                gx += 14
            }
            let stepY = max(9, floor(size.height / 3))
            var gy = stepY
            while gy < size.height - 3 {
                context.fill(Path(CGRect(x: 2, y: gy, width: size.width - 4, height: 1)), with: .color(gridColor))
                gy += stepY
            }

        case .terraria:
            // Enchanted twilight scrying-glass well + golden-cyan starlight grid
            context.fill(
                Path(rect),
                with: .linearGradient(
                    Gradient(colors: [
                        Color(red: 0.04, green: 0.05, blue: 0.14).opacity(0.88),
                        Color(red: 0.07, green: 0.09, blue: 0.22).opacity(0.82),
                    ]),
                    startPoint: CGPoint(x: rect.midX, y: rect.minY),
                    endPoint: CGPoint(x: rect.midX, y: rect.maxY),
                ),
            )
            let gridH = Color(red: 0.45, green: 0.72, blue: 1.0).opacity(0.11)
            let stepY = max(9, floor(size.height / 3))
            var gy = stepY
            while gy < size.height - 3 {
                context.fill(Path(CGRect(x: 2, y: gy, width: size.width - 4, height: 1)), with: .color(gridH))
                gy += stepY
            }
            var gx: CGFloat = 18
            while gx < size.width - 3 {
                context.fill(Path(CGRect(x: gx, y: 2, width: 1, height: size.height - 4)), with: .color(gridH.opacity(0.6)))
                gx += 18
            }

        case .isaac:
            // Stained dark cellar slate ledger + scratched chalk rulings & tick notches
            context.fill(Path(rect), with: .color(Color(red: 0.11, green: 0.09, blue: 0.08).opacity(0.76)))
            let chalkLine = Color(red: 0.86, green: 0.78, blue: 0.66).opacity(0.09)
            let stepY = max(9, floor(size.height / 3))
            var gy = stepY
            while gy < size.height - 3 {
                context.fill(Path(CGRect(x: 3, y: gy, width: size.width - 6, height: 1)), with: .color(chalkLine))
                context.fill(Path(CGRect(x: 3, y: gy - 0.5, width: 4, height: 1.5)), with: .color(chalkLine.opacity(2.0)))
                gy += stepY
            }

        case .metro:
            let grid = isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.07)
            context.fill(Path(rect), with: .color(isDark ? Color.white.opacity(0.025) : Color.black.opacity(0.02)))
            let midY = floor(size.height * 0.5)
            context.fill(Path(CGRect(x: 0, y: midY, width: size.width, height: 1)), with: .color(grid))
        }
    }

    private func drawWellForegroundBorder(
        in context: inout GraphicsContext,
        size: CGSize,
        theme: PeakmonTheme,
        isDark: Bool,
    ) {
        let w = size.width
        let h = size.height
        let rect = CGRect(origin: .zero, size: size)

        switch theme {
        case .liquidGlass:
            break

        case .minecraft:
            // Sunken 3D stone bevel (dark top/left shadow, light bottom/right catchlight)
            context.fill(Path(CGRect(x: 0, y: 0, width: w, height: 2)), with: .color(Color.black.opacity(0.85)))
            context.fill(Path(CGRect(x: 0, y: 0, width: 2, height: h)), with: .color(Color.black.opacity(0.85)))
            context.fill(Path(CGRect(x: 0, y: h - 1.5, width: w, height: 1.5)), with: .color(Color.white.opacity(0.22)))
            context.fill(Path(CGRect(x: w - 1.5, y: 0, width: 1.5, height: h)), with: .color(Color.white.opacity(0.22)))

        case .terraria:
            context.stroke(Path(rect.insetBy(dx: 0.5, dy: 0.5)), with: .color(Color(red: 0.04, green: 0.03, blue: 0.10)), lineWidth: 1.5)
            context.stroke(Path(rect.insetBy(dx: 1.5, dy: 1.5)), with: .color(Color(red: 0.94, green: 0.75, blue: 0.30).opacity(0.58)), lineWidth: 1.0)

        case .isaac:
            let ink = Color(red: 0.05, green: 0.03, blue: 0.03)
            context.stroke(Path(rect.insetBy(dx: 1, dy: 1)), with: .color(ink), lineWidth: 2.0)
            context.fill(Path(CGRect(x: 2, y: h - 3, width: w - 4, height: 1)), with: .color(Color.white.opacity(0.08)))

        case .metro:
            let border = isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.10)
            context.stroke(Path(rect.insetBy(dx: 0.5, dy: 0.5)), with: .color(border), lineWidth: 1.0)
        }
    }

    // MARK: - Series Rendering

    private func drawSeries(
        _ line: SparklineSeries,
        in context: inout GraphicsContext,
        plotRect: CGRect,
        yDomain: ClosedRange<Double>,
        theme: PeakmonTheme,
    ) {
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

        // Dynamic column count proportional to actual chart width (~3.2pt per pixel column — ZERO fat stretched blocks!)
        let dynamicColumns = max(24, min(180, Int(plotRect.width / 3.2)))

        switch theme {
        case .liquidGlass:
            let areaPath = buildAreaPath(points: rawPoints, baselineY: plotRect.maxY)
            context.fill(
                areaPath,
                with: .linearGradient(
                    Gradient(colors: [line.color.opacity(line.fillOpacity), line.color.opacity(0)]),
                    startPoint: CGPoint(x: plotRect.midX, y: plotRect.minY),
                    endPoint: CGPoint(x: plotRect.midX, y: plotRect.maxY),
                ),
            )
            context.stroke(
                buildLinePath(points: rawPoints),
                with: .color(line.color),
                style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round),
            )

        case .minecraft:
            let dense = resampledCurvePoints(from: rawPoints, targetCount: dynamicColumns, plotRect: plotRect)
            let stepPoints = pixelStaircasePoints(from: dense, pixelGrid: 1.5, plotRect: plotRect)
            guard stepPoints.count >= 2 else { return }

            let areaPath = buildAreaPath(points: stepPoints, baselineY: plotRect.maxY)
            var scanCtx = context
            scanCtx.clip(to: areaPath)
            scanCtx.fill(
                Path(plotRect),
                with: .linearGradient(
                    Gradient(colors: [
                        line.color.opacity(min(0.42, line.fillOpacity * 2.2)),
                        line.color.opacity(min(0.08, line.fillOpacity * 0.5)),
                    ]),
                    startPoint: CGPoint(x: plotRect.midX, y: plotRect.minY),
                    endPoint: CGPoint(x: plotRect.midX, y: plotRect.maxY),
                ),
            )
            var sy = floor(plotRect.minY)
            while sy < plotRect.maxY {
                scanCtx.fill(
                    Path(CGRect(x: plotRect.minX, y: sy, width: plotRect.width, height: 1.2)),
                    with: .color(line.color.opacity(min(0.32, line.fillOpacity * 1.6))),
                )
                sy += 3
            }

            let linePath = buildLinePath(points: stepPoints)
            context.stroke(
                linePath,
                with: .color(Color.black.opacity(0.75)),
                style: StrokeStyle(lineWidth: 3.2, lineCap: .square, lineJoin: .miter),
            )
            context.stroke(
                linePath,
                with: .color(line.color),
                style: StrokeStyle(lineWidth: 1.9, lineCap: .square, lineJoin: .miter),
            )

            for peak in prominentPeaks(in: dense, plotRect: plotRect) {
                let pr = CGRect(x: peak.x - 2, y: peak.y - 2, width: 4, height: 4)
                context.fill(Path(pr.insetBy(dx: -1, dy: -1)), with: .color(Color.black.opacity(0.85)))
                context.fill(Path(pr), with: .color(Color.white.opacity(0.92)))
            }

        case .terraria:
            let dense = resampledCurvePoints(from: rawPoints, targetCount: dynamicColumns, plotRect: plotRect)
            let stepPoints = pixelStaircasePoints(from: dense, pixelGrid: 1.5, plotRect: plotRect)
            guard stepPoints.count >= 2 else { return }

            let areaPath = buildAreaPath(points: stepPoints, baselineY: plotRect.maxY)
            context.fill(
                areaPath,
                with: .linearGradient(
                    Gradient(stops: [
                        .init(color: line.color.opacity(min(0.46, line.fillOpacity * 2.5)), location: 0.0),
                        .init(color: line.color.opacity(min(0.20, line.fillOpacity * 1.2)), location: 0.55),
                        .init(color: line.color.opacity(0.03), location: 1.0),
                    ]),
                    startPoint: CGPoint(x: plotRect.midX, y: plotRect.minY),
                    endPoint: CGPoint(x: plotRect.midX, y: plotRect.maxY),
                ),
            )

            let linePath = buildLinePath(points: stepPoints)
            // Soft arcane outer glow + crisp 2pt core trace
            context.stroke(
                linePath,
                with: .color(line.color.opacity(0.28)),
                style: StrokeStyle(lineWidth: 4.6, lineCap: .round, lineJoin: .round),
            )
            context.stroke(
                linePath,
                with: .color(line.color),
                style: StrokeStyle(lineWidth: 2.0, lineCap: .square, lineJoin: .miter),
            )

            for peak in prominentPeaks(in: dense, plotRect: plotRect) {
                var diamond = Path()
                diamond.move(to: CGPoint(x: peak.x, y: peak.y - 3.2))
                diamond.addLine(to: CGPoint(x: peak.x + 3.2, y: peak.y))
                diamond.addLine(to: CGPoint(x: peak.x, y: peak.y + 3.2))
                diamond.addLine(to: CGPoint(x: peak.x - 3.2, y: peak.y))
                diamond.closeSubpath()
                context.fill(diamond, with: .color(Color(red: 1.0, green: 0.94, blue: 0.65)))
            }

        case .isaac:
            // Lush organic hand-inked Isaac waveform with glowing ichor shading & inked droplet crests!
            let dense = resampledCurvePoints(from: rawPoints, targetCount: dynamicColumns, plotRect: plotRect)
            guard dense.count >= 2 else { return }

            let areaPath = buildAreaPath(points: dense, baselineY: plotRect.maxY)
            context.fill(
                areaPath,
                with: .linearGradient(
                    Gradient(stops: [
                        .init(color: line.color.opacity(min(0.42, line.fillOpacity * 2.4)), location: 0.0),
                        .init(color: line.color.opacity(min(0.18, line.fillOpacity * 1.1)), location: 0.6),
                        .init(color: line.color.opacity(0.03), location: 1.0),
                    ]),
                    startPoint: CGPoint(x: plotRect.midX, y: plotRect.minY),
                    endPoint: CGPoint(x: plotRect.midX, y: plotRect.maxY),
                ),
            )

            let linePath = buildLinePath(points: dense)
            let ink = Color(red: 0.05, green: 0.03, blue: 0.03)
            context.stroke(
                linePath,
                with: .color(ink.opacity(0.92)),
                style: StrokeStyle(lineWidth: 3.8, lineCap: .round, lineJoin: .round),
            )
            context.stroke(
                linePath,
                with: .color(line.color),
                style: StrokeStyle(lineWidth: 2.1, lineCap: .round, lineJoin: .round),
            )

            // Glossy inked droplet pips on prominent wave crests (straight from Isaac target art!)
            for peak in prominentPeaks(in: dense, plotRect: plotRect) {
                let outer = CGRect(x: peak.x - 3.2, y: peak.y - 3.2, width: 6.4, height: 6.4)
                let inner = CGRect(x: peak.x - 2.0, y: peak.y - 2.0, width: 4.0, height: 4.0)
                let spec = CGRect(x: peak.x - 1.2, y: peak.y - 1.4, width: 1.5, height: 1.5)
                context.fill(Path(ellipseIn: outer), with: .color(ink))
                context.fill(Path(ellipseIn: inner), with: .color(line.color))
                context.fill(Path(ellipseIn: spec), with: .color(Color.white.opacity(0.88)))
            }

        case .metro:
            let areaPath = buildAreaPath(points: rawPoints, baselineY: plotRect.maxY)
            context.fill(areaPath, with: .color(line.color.opacity(min(0.22, line.fillOpacity * 1.25))))
            context.stroke(
                buildLinePath(points: rawPoints),
                with: .color(line.color),
                style: StrokeStyle(lineWidth: max(1.8, lineWidth), lineCap: .butt, lineJoin: .miter),
            )
        }
    }

    // MARK: - Curve Resampling, Staircase Quantization & Crest Detection

    private func buildAreaPath(points: [CGPoint], baselineY: CGFloat) -> Path {
        var path = Path()
        guard let first = points.first, let last = points.last else { return path }
        path.move(to: CGPoint(x: first.x, y: baselineY))
        for p in points { path.addLine(to: p) }
        path.addLine(to: CGPoint(x: last.x, y: baselineY))
        path.closeSubpath()
        return path
    }

    private func buildLinePath(points: [CGPoint]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        for p in points.dropFirst() { path.addLine(to: p) }
        return path
    }

    /// Smooth monotone cosine/Catmull resampling so sparse sample buffers (e.g., 30-60 points across 430pt)
    /// form natural wave peaks instead of wide flat rectangular blocks.
    private func resampledCurvePoints(
        from points: [CGPoint],
        targetCount: Int,
        plotRect: CGRect,
    ) -> [CGPoint] {
        guard points.count >= 2, targetCount >= 4 else { return points }
        var out: [CGPoint] = []
        out.reserveCapacity(targetCount)

        let n = points.count
        for i in 0..<targetCount {
            let t = Double(i) / Double(targetCount - 1)
            let scaled = t * Double(n - 1)
            let idx = min(n - 2, max(0, Int(floor(scaled))))
            let frac = CGFloat(scaled - Double(idx))

            let p0 = points[max(0, idx - 1)]
            let p1 = points[idx]
            let p2 = points[min(n - 1, idx + 1)]
            let p3 = points[min(n - 1, idx + 2)]

            let x = p1.x + (p2.x - p1.x) * frac
            // Tensioned Catmull-Rom Y clamped cleanly inside plotRect (zero overshoot below baseline!)
            let f2 = frac * frac
            let f3 = f2 * frac
            let yCat = 0.5 * (
                (2 * p1.y)
                + (-p0.y + p2.y) * frac
                + (2 * p0.y - 5 * p1.y + 4 * p2.y - p3.y) * f2
                + (-p0.y + 3 * p1.y - 3 * p2.y + p3.y) * f3
            )
            let loY = min(p1.y, p2.y) - 1.5
            let hiY = max(p1.y, p2.y) + 1.5
            let y = min(max(min(max(yCat, loY), hiY), plotRect.minY), plotRect.maxY)
            out.append(CGPoint(x: x, y: y))
        }
        return out
    }

    private func pixelStaircasePoints(
        from points: [CGPoint],
        pixelGrid: CGFloat,
        plotRect: CGRect,
    ) -> [CGPoint] {
        guard points.count >= 2 else { return points }
        func snap(_ v: CGFloat, minBound: CGFloat, maxBound: CGFloat) -> CGFloat {
            let snapped = (v / pixelGrid).rounded() * pixelGrid
            return min(max(snapped, minBound), maxBound)
        }

        var result: [CGPoint] = []
        result.reserveCapacity(points.count * 2)
        for (i, pt) in points.enumerated() {
            let sx = snap(pt.x, minBound: plotRect.minX, maxBound: plotRect.maxX)
            let sy = snap(pt.y, minBound: plotRect.minY, maxBound: plotRect.maxY)
            if i > 0, let prev = result.last, abs(sx - prev.x) >= 0.5 {
                result.append(CGPoint(x: sx, y: prev.y))
            }
            result.append(CGPoint(x: sx, y: sy))
        }
        return result
    }

    /// Selects up to 4 well-separated local wave crests that rise meaningfully above the baseline.
    private func prominentPeaks(in points: [CGPoint], plotRect: CGRect) -> [CGPoint] {
        guard points.count >= 5, plotRect.height >= 24 else { return [] }
        let thresholdY = plotRect.maxY - plotRect.height * 0.24
        var candidates: [CGPoint] = []
        for i in 2..<(points.count - 2) {
            let y = points[i].y
            if y < thresholdY,
               y <= points[i - 1].y,
               y <= points[i + 1].y,
               (y < points[i - 2].y - 1.2 || y < points[i + 2].y - 1.2)
            {
                candidates.append(points[i])
            }
        }
        candidates.sort { $0.y < $1.y }
        var chosen: [CGPoint] = []
        let minSep = max(22, plotRect.width * 0.14)
        for c in candidates {
            if chosen.allSatisfy({ abs($0.x - c.x) >= minSep }) {
                chosen.append(c)
                if chosen.count >= 4 { break }
            }
        }
        return chosen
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
            return maxV * 1.18
        }()
        let yHi = max(yHiBase, yLo + 1)
        return yLo ... yHi
    }
}
