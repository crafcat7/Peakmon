//
//  MetricSparklineView.swift
//  PeakmonUI
//
//  Material-authentic rolling-window waveform chart for cards and popovers:
//    • liquidGlass: smooth anti-aliased curve + translucent vertical gradient
//    • minecraft:   sunken 3D Obsidian Voxel Matrix slot + discrete 3x3pt lit
//                   voxel block columns + pixel-stepped Redstone/Emerald trace
//    • terraria:    chamfered Gilded Scrying-Crystal well with 4 golden corner
//                   clasps + starry grid + crystal prism columns + 4-point stars
//    • isaac:       pinned stained aged graph-ledger parchment (`isaac_chart_paper`)
//                   inside hand-inked wobbly torn frame + 4 iron corner staples +
//                   diagonal pen-and-ink crosshatching (`///`) + glossy tear drops
//    • metro:       authentic Windows 8 Live Tile recessed dark band + razor-sharp
//                   pure-white orthogonal step-line waveform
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
    @Environment(\.peakmonCardRole) private var cardRole
    @Environment(\.peakmonMetroIsLiveTile) private var metroIsLiveTile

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
        let isLiveTile = metroIsLiveTile
        let wellSeed = cardRole.roleSeed &+ 37

        ZStack {
            // Equatable single-Canvas vellum backdrop for Isaac stained graph-ledger paper (zero per-tick redraw)!
            if activeTheme == .isaac {
                IsaacChartVellumBackdrop(seed: wellSeed, phaseOffset: cardRole.texturePhaseOffset)
                    .equatable()
            }

            Canvas(rendersAsynchronously: false) { context, size in
                guard size.width.isFinite,
                      size.height.isFinite,
                      size.width > 4,
                      size.height > 4,
                      size.width <= 16_384,
                      size.height <= 16_384
                else { return }
                guard yDomain.upperBound > yDomain.lowerBound else { return }

                let wellInset: CGFloat = activeTheme.isPixelArt ? 3.0 : (activeTheme == .metro ? 1.0 : 0.0)
                drawChartWell(
                    in: &context,
                    size: size,
                    theme: activeTheme,
                    isLiveTile: isLiveTile,
                    seed: wellSeed,
                )

                let innerRect = CGRect(origin: .zero, size: size).insetBy(dx: wellInset + 2.0, dy: wellInset + 3.0)
                guard innerRect.width > 4, innerRect.height > 4 else { return }

                var plotCtx = context
                if activeTheme == .isaac {
                    plotCtx.clip(to: IsaacWobblyRectShape(seed: wellSeed, amplitude: 1.35).path(in: CGRect(origin: .zero, size: size).insetBy(dx: 2, dy: 2)))
                } else {
                    plotCtx.clip(to: Path(CGRect(origin: .zero, size: size).insetBy(dx: wellInset, dy: wellInset)))
                }

                for (idx, line) in series.enumerated() where line.samples.count >= 2 {
                    drawSeries(
                        line,
                        seriesIndex: idx,
                        in: &plotCtx,
                        plotRect: innerRect,
                        yDomain: yDomain,
                        theme: activeTheme,
                        isLiveTile: isLiveTile,
                    )
                }

                drawWellForegroundBorder(
                    in: &context,
                    size: size,
                    theme: activeTheme,
                    isLiveTile: isLiveTile,
                    seed: wellSeed,
                )
            }
        }
        .clipped()
    }

    // MARK: - Material Chart Wells

    private func drawChartWell(
        in context: inout GraphicsContext,
        size: CGSize,
        theme: PeakmonTheme,
        isLiveTile: Bool,
        seed _: Int,
    ) {
        let rect = CGRect(origin: .zero, size: size)
        switch theme {
        case .liquidGlass:
            break

        case .minecraft:
            // Sunken 3D Obsidian Voxel Matrix Display + 4pt discrete voxel cell grid
            context.fill(Path(rect), with: .color(Color(red: 0.055, green: 0.062, blue: 0.072).opacity(0.94)))
            let cellGrid = Color(red: 0.34, green: 0.88, blue: 0.38).opacity(0.065)
            var gx: CGFloat = 8
            while gx < size.width - 2 {
                context.fill(Path(CGRect(x: gx, y: 2, width: 1, height: size.height - 4)), with: .color(cellGrid))
                gx += 8
            }
            var gy: CGFloat = 8
            while gy < size.height - 2 {
                context.fill(Path(CGRect(x: 2, y: gy, width: size.width - 4, height: 1)), with: .color(cellGrid))
                gy += 8
            }

        case .terraria:
            let shape = VoxelNotchedRectShape(notch: 2.5).path(in: rect)
            context.fill(
                shape,
                with: .linearGradient(
                    Gradient(colors: [
                        Color(red: 0.035, green: 0.045, blue: 0.14).opacity(0.92),
                        Color(red: 0.07, green: 0.10, blue: 0.25).opacity(0.88),
                    ]),
                    startPoint: CGPoint(x: rect.midX, y: rect.minY),
                    endPoint: CGPoint(x: rect.midX, y: rect.maxY),
                ),
            )
            let gridH = Color(red: 0.45, green: 0.75, blue: 1.0).opacity(0.13)
            let stepY = max(9, floor(size.height / 3))
            var gy = stepY
            while gy < size.height - 3 {
                context.fill(Path(CGRect(x: 3, y: gy, width: size.width - 6, height: 1)), with: .color(gridH))
                // Twinkling arcane starlight grid intersections
                var sx: CGFloat = 18
                while sx < size.width - 6 {
                    context.fill(Path(CGRect(x: sx - 0.5, y: gy - 0.5, width: 2, height: 2)), with: .color(Color(red: 0.98, green: 0.84, blue: 0.42).opacity(0.32)))
                    sx += 24
                }
                gy += stepY
            }

        case .isaac:
            // Hand-scratched sepia ink axis ticks & baseline drawn directly onto `isaac_chart_paper` vellum!
            let inkRule = Color(red: 0.10, green: 0.06, blue: 0.05).opacity(0.45)
            let stepY = max(10, floor(size.height / 3))
            var gy = stepY
            while gy < size.height - 4 {
                context.fill(Path(CGRect(x: 4, y: gy, width: 5, height: 1.5)), with: .color(inkRule))
                context.fill(Path(CGRect(x: size.width - 9, y: gy, width: 5, height: 1.5)), with: .color(inkRule))
                gy += stepY
            }

        case .metro:
            // Authentic Windows 8 Live Tile recessed horizontal plot band
            context.fill(Path(rect), with: .color(Color.black.opacity(isLiveTile ? 0.22 : 0.30)))
            let midY = floor(size.height * 0.5)
            context.fill(Path(CGRect(x: 0, y: midY, width: size.width, height: 1)), with: .color(Color.white.opacity(0.13)))
        }
    }

    private func drawWellForegroundBorder(
        in context: inout GraphicsContext,
        size: CGSize,
        theme: PeakmonTheme,
        isLiveTile: Bool,
        seed: Int,
    ) {
        let w = size.width
        let h = size.height
        let rect = CGRect(origin: .zero, size: size)

        switch theme {
        case .liquidGlass:
            break

        case .minecraft:
            // Sunken 3D Inventory Slot Bevel (#050506 top/left shadow, #787880 bottom/right stone catchlight)
            context.fill(Path(CGRect(x: 0, y: 0, width: w, height: 2.2)), with: .color(Color.black.opacity(0.92)))
            context.fill(Path(CGRect(x: 0, y: 0, width: 2.2, height: h)), with: .color(Color.black.opacity(0.92)))
            context.fill(Path(CGRect(x: 0, y: h - 2.0, width: w, height: 2.0)), with: .color(Color.white.opacity(0.28)))
            context.fill(Path(CGRect(x: w - 2.0, y: 0, width: 2.0, height: h)), with: .color(Color.white.opacity(0.28)))

        case .terraria:
            let outer = VoxelNotchedRectShape(notch: 2.5).path(in: rect.insetBy(dx: 0.5, dy: 0.5))
            let inner = VoxelNotchedRectShape(notch: 2.0).path(in: rect.insetBy(dx: 1.8, dy: 1.8))
            let gold = Color(red: 0.96, green: 0.78, blue: 0.30)
            context.stroke(outer, with: .color(Color(red: 0.04, green: 0.03, blue: 0.10)), lineWidth: 1.8)
            context.stroke(inner, with: .color(gold.opacity(0.76)), lineWidth: 1.2)
            // 4 Sculpted Golden Pixel Corner Clasps inside the Scrying Well!
            for (cx, cy) in [(2.5, 2.5), (w - 6.5, 2.5), (2.5, h - 6.5), (w - 6.5, h - 6.5)] {
                context.fill(Path(CGRect(x: cx, y: cy, width: 4, height: 4)), with: .color(gold))
                context.fill(Path(CGRect(x: cx + 1, y: cy + 1, width: 2, height: 2)), with: .color(Color(red: 0.94, green: 0.22, blue: 0.34)))
            }

        case .isaac:
            // Hand-inked wobbly torn ledger contour + 4 iron corner staples!
            let ink = Color(red: 0.05, green: 0.03, blue: 0.03)
            let wobbly = IsaacWobblyRectShape(seed: seed, amplitude: 1.35).path(in: rect.insetBy(dx: 1.2, dy: 1.2))
            context.stroke(wobbly, with: .color(ink), lineWidth: 2.4)
            // 4 tiny iron wire staples pinning the graph vellum onto the stone slab
            let stapleColor = Color(red: 0.58, green: 0.55, blue: 0.52)
            for (sx, sy) in [(4.0, 4.0), (w - 9.0, 4.0), (4.0, h - 6.5), (w - 9.0, h - 6.5)] {
                context.fill(Path(CGRect(x: sx - 0.8, y: sy - 0.8, width: 6.6, height: 3.4)), with: .color(ink))
                context.fill(Path(CGRect(x: sx, y: sy, width: 5.0, height: 1.8)), with: .color(stapleColor))
            }

        case .metro:
            if isLiveTile {
                context.fill(Path(CGRect(x: 0, y: 0, width: w, height: 1)), with: .color(Color.white.opacity(0.20)))
                context.fill(Path(CGRect(x: 0, y: h - 1, width: w, height: 1)), with: .color(Color.white.opacity(0.20)))
            } else {
                context.stroke(Path(rect.insetBy(dx: 0.5, dy: 0.5)), with: .color(Color.white.opacity(0.20)), lineWidth: 1.0)
            }
        }
    }

    // MARK: - Series Rendering

    private func drawSeries(
        _ line: SparklineSeries,
        seriesIndex: Int,
        in context: inout GraphicsContext,
        plotRect: CGRect,
        yDomain: ClosedRange<Double>,
        theme: PeakmonTheme,
        isLiveTile: Bool,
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
            // Discrete 3x3pt Lit Voxel Pixel Blocks + Pixel-Staircase Redstone/Emerald Top Trace!
            let voxelPitch: CGFloat = 4.0
            let colCount = max(16, Int(floor(plotRect.width / voxelPitch)))
            let dense = resampledCurvePoints(from: rawPoints, targetCount: colCount, plotRect: plotRect)
            let stepPoints = pixelStaircasePoints(from: dense, pixelGrid: 2.0, plotRect: plotRect)
            guard stepPoints.count >= 2 else { return }

            // Batched discrete 3x3pt voxel matrix cells (3 Path fills instead of ~400 individual fills per tick!)
            var lowTier = Path()
            var midTier = Path()
            var highTier = Path()
            for pt in dense {
                let colH = plotRect.maxY - pt.y
                guard colH >= 2.0 else { continue }
                let cx = floor((pt.x - plotRect.minX) / voxelPitch) * voxelPitch + plotRect.minX
                var by = plotRect.maxY - 3.0
                while by >= pt.y - 0.5 {
                    let frac = 1.0 - Double((by - pt.y) / max(colH, 1))
                    let cell = CGRect(x: cx + 0.5, y: max(plotRect.minY, by), width: 2.8, height: 2.4)
                    if frac >= 0.66 {
                        highTier.addRect(cell)
                    } else if frac >= 0.33 {
                        midTier.addRect(cell)
                    } else {
                        lowTier.addRect(cell)
                    }
                    by -= 3.5
                }
            }
            let scaleAlpha = seriesIndex == 0 ? 1.0 : 0.82
            context.fill(lowTier, with: .color(line.color.opacity(0.18 * scaleAlpha)))
            context.fill(midTier, with: .color(line.color.opacity(0.32 * scaleAlpha)))
            context.fill(highTier, with: .color(line.color.opacity(0.48 * scaleAlpha)))

            let linePath = buildLinePath(points: stepPoints)
            context.stroke(
                linePath,
                with: .color(Color.black.opacity(0.88)),
                style: StrokeStyle(lineWidth: 3.4, lineCap: .square, lineJoin: .miter),
            )
            context.stroke(
                linePath,
                with: .color(line.color),
                style: StrokeStyle(lineWidth: 2.0, lineCap: .square, lineJoin: .miter),
            )

            for peak in prominentPeaks(in: dense, plotRect: plotRect) {
                let pr = CGRect(x: peak.x - 2, y: peak.y - 2, width: 4, height: 4)
                context.fill(Path(pr.insetBy(dx: -1.2, dy: -1.2)), with: .color(Color.black.opacity(0.9)))
                context.fill(Path(pr), with: .color(Color(red: 1.0, green: 0.96, blue: 0.75)))
            }

        case .terraria:
            // Shimmering Vertical Crystal-Prism Columns + Stepped Arcane Glow Trace + 4-Point Stars!
            // Batched into 3 Path fills (instead of ~100 per-column CGGradient allocations per series per tick!).
            let prismPitch: CGFloat = 4.5
            let colCount = max(18, Int(floor(plotRect.width / prismPitch)))
            let dense = resampledCurvePoints(from: rawPoints, targetCount: colCount, plotRect: plotRect)
            let stepPoints = pixelStaircasePoints(from: dense, pixelGrid: 1.5, plotRect: plotRect)
            guard stepPoints.count >= 2 else { return }

            var evenPrisms = Path()
            var oddPrisms = Path()
            var prismCrests = Path()
            var minCurveY = plotRect.maxY
            for (cIdx, pt) in dense.enumerated() {
                let colH = plotRect.maxY - pt.y
                guard colH > 1.5 else { continue }
                minCurveY = min(minCurveY, pt.y)
                let colRect = CGRect(x: pt.x - 1.4, y: pt.y, width: 2.8, height: colH)
                if cIdx.isMultiple(of: 2) {
                    evenPrisms.addRect(colRect)
                } else {
                    oddPrisms.addRect(colRect)
                }
                prismCrests.addRect(CGRect(x: pt.x - 1.4, y: pt.y, width: 2.8, height: min(colH, 7.0)))
            }
            let gradTopY = min(minCurveY, plotRect.maxY - 2)
            context.fill(
                evenPrisms,
                with: .linearGradient(
                    Gradient(colors: [line.color.opacity(0.46), line.color.opacity(0.03)]),
                    startPoint: CGPoint(x: plotRect.midX, y: gradTopY),
                    endPoint: CGPoint(x: plotRect.midX, y: plotRect.maxY),
                ),
            )
            context.fill(
                oddPrisms,
                with: .linearGradient(
                    Gradient(colors: [line.color.opacity(0.27), line.color.opacity(0.03)]),
                    startPoint: CGPoint(x: plotRect.midX, y: gradTopY),
                    endPoint: CGPoint(x: plotRect.midX, y: plotRect.maxY),
                ),
            )
            context.fill(prismCrests, with: .color(line.color.opacity(0.20)))

            let linePath = buildLinePath(points: stepPoints)
            context.stroke(
                linePath,
                with: .color(line.color.opacity(0.34)),
                style: StrokeStyle(lineWidth: 4.8, lineCap: .round, lineJoin: .round),
            )
            context.stroke(
                linePath,
                with: .color(line.color),
                style: StrokeStyle(lineWidth: 2.1, lineCap: .square, lineJoin: .miter),
            )

            for peak in prominentPeaks(in: dense, plotRect: plotRect) {
                var star = Path()
                let rOuter: CGFloat = 4.0
                let rInner: CGFloat = 1.4
                for k in 0..<8 {
                    let ang = CGFloat(k) * (.pi / 4) - .pi / 2
                    let rad = k.isMultiple(of: 2) ? rOuter : rInner
                    let pt = CGPoint(x: peak.x + cos(ang) * rad, y: peak.y + sin(ang) * rad)
                    if k == 0 { star.move(to: pt) } else { star.addLine(to: pt) }
                }
                star.closeSubpath()
                context.fill(star, with: .color(Color(red: 1.0, green: 0.94, blue: 0.62)))
            }

        case .isaac:
            // Authentic Edward McMillen Sketchbook Pen-and-Ink Crosshatched Waveform on Stained Ledger Vellum!
            let dense = resampledCurvePoints(from: rawPoints, targetCount: dynamicColumns, plotRect: plotRect)
            guard dense.count >= 2 else { return }

            let ink = Color(red: 0.05, green: 0.03, blue: 0.03)
            let areaPath = buildAreaPath(points: dense, baselineY: plotRect.maxY)

            // 1) Stained ichor wash + diagonal pen-and-ink crosshatching (`///` / `\\\`) clipped under the curve!
            var hatchCtx = context
            hatchCtx.clip(to: areaPath)
            hatchCtx.fill(
                Path(plotRect),
                with: .linearGradient(
                    Gradient(colors: [
                        line.color.opacity(0.36),
                        line.color.opacity(0.10),
                    ]),
                    startPoint: CGPoint(x: plotRect.midX, y: plotRect.minY),
                    endPoint: CGPoint(x: plotRect.midX, y: plotRect.maxY),
                ),
            )

            var hatch = Path()
            let spacing: CGFloat = 5.0
            let diag = plotRect.height + 12
            var hx = plotRect.minX - diag
            while hx < plotRect.maxX + diag {
                if seriesIndex.isMultiple(of: 2) {
                    hatch.move(to: CGPoint(x: hx, y: plotRect.maxY + 2))
                    hatch.addLine(to: CGPoint(x: hx + diag * 0.78, y: plotRect.minY - 2))
                } else {
                    hatch.move(to: CGPoint(x: hx, y: plotRect.minY - 2))
                    hatch.addLine(to: CGPoint(x: hx + diag * 0.78, y: plotRect.maxY + 2))
                }
                hx += spacing
            }
            hatchCtx.stroke(hatch, with: .color(ink.opacity(0.42)), lineWidth: 1.1)
            hatchCtx.stroke(hatch, with: .color(line.color.opacity(0.28)), lineWidth: 0.7)

            // 2) Chunky hand-inked double contour + wet specular highlight!
            let linePath = buildLinePath(points: dense)
            context.stroke(
                linePath,
                with: .color(ink.opacity(0.95)),
                style: StrokeStyle(lineWidth: 4.2, lineCap: .round, lineJoin: .round),
            )
            context.stroke(
                linePath,
                with: .color(line.color),
                style: StrokeStyle(lineWidth: 2.3, lineCap: .round, lineJoin: .round),
            )

            // 3) Glossy inked blood / ectoplasm droplets at prominent wave crests!
            for peak in prominentPeaks(in: dense, plotRect: plotRect) {
                let outer = CGRect(x: peak.x - 3.8, y: peak.y - 3.8, width: 7.6, height: 7.6)
                let inner = CGRect(x: peak.x - 2.3, y: peak.y - 2.3, width: 4.6, height: 4.6)
                let spec = CGRect(x: peak.x - 1.3, y: peak.y - 1.6, width: 1.7, height: 1.7)
                context.fill(Path(ellipseIn: outer), with: .color(ink))
                context.fill(Path(ellipseIn: inner), with: .color(line.color))
                context.fill(Path(ellipseIn: spec), with: .color(Color.white.opacity(0.92)))
            }

        case .metro:
            // Authentic Windows 8 Live Tile crisp white orthogonal step-line waveform!
            let metroCols = max(20, min(72, Int(plotRect.width / 6.0)))
            let dense = resampledCurvePoints(from: rawPoints, targetCount: metroCols, plotRect: plotRect)
            let stepPoints = pixelStaircasePoints(from: dense, pixelGrid: 1.0, plotRect: plotRect)
            let strokeColor: Color = isLiveTile
                ? (seriesIndex == 0 ? Color.white : Color.white.opacity(0.68))
                : line.color
            let fillOpacity: Double = isLiveTile
                ? (seriesIndex == 0 ? 0.16 : 0.08)
                : 0.18

            let areaPath = buildAreaPath(points: stepPoints, baselineY: plotRect.maxY)
            context.fill(areaPath, with: .color(strokeColor.opacity(fillOpacity)))
            context.stroke(
                buildLinePath(points: stepPoints),
                with: .color(strokeColor),
                style: StrokeStyle(lineWidth: seriesIndex == 0 ? 1.9 : 1.4, lineCap: .square, lineJoin: .miter),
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

public struct IsaacChartVellumBackdrop: View, Equatable {
    public let seed: Int
    public let phaseOffset: CGSize
    public let amplitude: CGFloat
    public let vignetteEndRadius: CGFloat

    public init(
        seed: Int,
        phaseOffset: CGSize = .zero,
        amplitude: CGFloat = 1.35,
        vignetteEndRadius: CGFloat = 240,
    ) {
        self.seed = seed
        self.phaseOffset = phaseOffset
        self.amplitude = amplitude
        self.vignetteEndRadius = vignetteEndRadius
    }

    public var body: some View {
        let wobbly = IsaacWobblyRectShape(seed: seed, amplitude: amplitude)
        ZStack {
            wobbly
                .fill(Color.black.opacity(0.46))
                .offset(x: 1.5, y: 2.0)

            ZStack {
                Color(red: 0.42, green: 0.34, blue: 0.25)
                PeakmonTiledPixelCanvas(
                    tileName: "isaac_chart_paper",
                    tileSize: 256,
                    phaseOffset: phaseOffset,
                    smoothInterpolation: true,
                    staggerRows: true,
                    seed: seed,
                )
                Color(red: 0.86, green: 0.76, blue: 0.58)
                    .opacity(0.14)
                RadialGradient(
                    colors: [.clear, Color.black.opacity(0.30)],
                    center: .center,
                    startRadius: 28,
                    endRadius: vignetteEndRadius,
                )
            }
            .clipShape(wobbly)
        }
        .allowsHitTesting(false)
    }
}
