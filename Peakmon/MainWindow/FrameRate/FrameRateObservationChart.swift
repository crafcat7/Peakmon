//
//  FrameRateObservationChart.swift
//  Peakmon
//
//  Recorded window averages with time-specific inspection, styled across
//  Liquid Glass, Minecraft, Terraria, Binding of Isaac, and Microsoft Metro.
//

import PeakmonCore
import PeakmonUI
import SwiftUI

struct FrameRateObservationChart: View {
    @Environment(\.peakmonTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme

    let session: FrameRateObservationSession
    let elapsed: TimeInterval
    @Binding var selectedTime: Date?

    @State private var hoverTime: Date?
    @FocusState private var isFocused: Bool

    private let duration = FrameRateObservationSession.observationDuration
    private let continuityTolerance: TimeInterval = 0.3

    private var seriesColor: Color {
        switch theme {
        case .liquidGlass: .accentColor
        case .minecraft: Color(hex: "#58E84C") ?? .green
        case .terraria: Color(hex: "#4CC3FF") ?? .cyan
        case .isaac: Color(hex: "#E0363C") ?? .red
        case .metro: Color(hex: "#0078D7") ?? .blue
        }
    }

    var body: some View {
        let readings = visibleReadings
        let yMaximum = max(10, ceil((readings.map(\.framesPerSecond).max() ?? 0) * 1.15 / 10) * 10)
        let activeTheme = theme
        let isDark = colorScheme == .dark
        let traceColor = seriesColor

        GeometryReader { proxy in
            let plot = plotRect(for: proxy.size)

            ZStack(alignment: .topLeading) {
                Canvas(rendersAsynchronously: false) { context, size in
                    let plot = plotRect(for: size)
                    drawWellBackground(in: &context, plot: plot, yMaximum: yMaximum, theme: activeTheme, isDark: isDark)

                    if let startedAt = session.startedAt {
                        var plotContext = context
                        plotContext.clip(to: Path(plot))
                        drawGaps(readings, startedAt: startedAt, in: &plotContext, plot: plot, theme: activeTheme)
                        drawReadings(
                            readings,
                            startedAt: startedAt,
                            in: &plotContext,
                            plot: plot,
                            yMaximum: yMaximum,
                            color: traceColor,
                            theme: activeTheme,
                        )
                        drawMarkers(startedAt: startedAt, in: &plotContext, plot: plot, theme: activeTheme)

                        if session.endedAt == nil {
                            let x = positionX(min(duration, max(0, elapsed)), in: plot)
                            var line = Path()
                            line.move(to: CGPoint(x: x, y: plot.minY))
                            line.addLine(to: CGPoint(x: x, y: plot.maxY))
                            plotContext.stroke(
                                line,
                                with: .color(traceColor.opacity(0.45)),
                                style: StrokeStyle(lineWidth: 1.0, dash: [3, 4]),
                            )
                        }
                    }

                    drawAxesAndLabels(in: &context, plot: plot, yMaximum: yMaximum, theme: activeTheme, isDark: isDark)
                }

                if let inspection = inspection(at: hoverTime ?? selectedTime, readings: readings, plot: plot, yMaximum: yMaximum) {
                    FrameRateInspectionOverlay(
                        inspection: inspection,
                        plot: plot,
                        traceColor: traceColor,
                    )
                }
            }
            .contentShape(.rect)
            .onContinuousHover { phase in
                switch phase {
                case .active(let location):
                    hoverTime = time(at: location, plot: plot)
                case .ended:
                    hoverTime = nil
                }
            }
            .gesture(SpatialTapGesture().onEnded { value in
                guard let time = time(at: value.location, plot: plot) else { return }
                hoverTime = nil
                selectedTime = time
                isFocused = true
            })
        }
        .clipped()
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(.escape) {
            guard selectedTime != nil else { return .ignored }
            selectedTime = nil
            return .handled
        }
        .onChange(of: selectedTime) { _, time in
            if time != nil {
                hoverTime = nil
                isFocused = true
            }
        }
        .onChange(of: session.startedAt) { _, _ in
            hoverTime = nil
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Frame rate trend")
        .accessibilityValue(accessibilityValue(for: readings))
        .accessibilityHint("Click to pin a time. Press Escape to clear.")
        .help("Click to pin a time. Press Escape to clear.")
    }

    private var visibleReadings: [FrameRateReading] {
        session.readings.sorted { $0.intervalStart < $1.intervalStart }
    }

    private func accessibilityValue(for readings: [FrameRateReading]) -> Text {
        if let time = hoverTime ?? selectedTime, let startedAt = session.startedAt {
            let seconds = String(format: "%.1f", time.timeIntervalSince(startedAt))
            var value = Text("Inspection time: \(seconds) seconds.")
            guard let reading = readings.last(where: { time >= $0.intervalStart && time <= $0.intervalEnd }) else {
                return value + Text(verbatim: " ") + Text("Not measured")
            }
            let fps = String(format: "%.1f", reading.framesPerSecond)
            let start = String(format: "%.3f", reading.intervalStart.timeIntervalSince(startedAt))
            let end = String(format: "%.3f", reading.intervalEnd.timeIntervalSince(startedAt))
            value = value + Text(verbatim: " ") + Text("Frame rate: \(fps) FPS.")
                + Text(verbatim: " ") + Text("Recorded window: \(start) to \(end) seconds.")
            if let interval = reading.frameIntervalMilliseconds {
                let milliseconds = String(format: "%.2f", interval)
                value = value + Text(verbatim: " ") + Text("Mean frame-on-glass interval: \(milliseconds) milliseconds.")
            }
            return value
        }
        guard let latest = readings.max(by: { $0.intervalEnd < $1.intervalEnd }) else {
            return Text("No reading available")
        }
        let fps = String(format: "%.1f", latest.framesPerSecond)
        let count = String(readings.count)
        return Text("Latest window: \(fps) FPS. Recorded windows: \(count).")
    }

    private func plotRect(for size: CGSize) -> CGRect {
        CGRect(x: 56, y: 12, width: max(1, size.width - 76), height: max(1, size.height - 46))
    }

    private func time(at location: CGPoint, plot: CGRect) -> Date? {
        guard let startedAt = session.startedAt, plot.contains(location) else { return nil }
        return startedAt.addingTimeInterval((location.x - plot.minX) / plot.width * duration)
    }

    private func inspection(at time: Date?, readings: [FrameRateReading], plot: CGRect, yMaximum: Double) -> FrameRateInspection? {
        guard let time, let startedAt = session.startedAt else { return nil }
        let seconds = time.timeIntervalSince(startedAt)
        guard seconds >= 0, seconds <= duration else { return nil }
        let reading = readings.last { time >= $0.intervalStart && time <= $0.intervalEnd }
        let x = positionX(seconds, in: plot)
        return FrameRateInspection(
            time: time,
            startedAt: startedAt,
            reading: reading,
            x: x,
            point: reading.map { CGPoint(x: x, y: positionY($0.framesPerSecond, in: plot, maximum: yMaximum)) },
            isPinned: time == selectedTime,
        )
    }

    private func drawWellBackground(
        in context: inout GraphicsContext,
        plot: CGRect,
        yMaximum: Double,
        theme: PeakmonTheme,
        isDark: Bool,
    ) {
        switch theme {
        case .liquidGlass:
            break
        case .minecraft:
            context.fill(Path(plot), with: .color(Color(red: 0.08, green: 0.09, blue: 0.10).opacity(0.86)))
        case .terraria:
            context.fill(
                Path(plot),
                with: .linearGradient(
                    Gradient(colors: [
                        Color(red: 0.04, green: 0.05, blue: 0.14).opacity(0.86),
                        Color(red: 0.07, green: 0.10, blue: 0.24).opacity(0.80),
                    ]),
                    startPoint: CGPoint(x: plot.midX, y: plot.minY),
                    endPoint: CGPoint(x: plot.midX, y: plot.maxY),
                ),
            )
        case .isaac:
            context.fill(Path(plot), with: .color(Color(red: 0.12, green: 0.09, blue: 0.08).opacity(0.76)))
        case .metro:
            context.fill(Path(plot), with: .color(isDark ? Color.white.opacity(0.025) : Color.black.opacity(0.02)))
        }

        let grid: Color = switch theme {
        case .minecraft: Color(red: 0.42, green: 0.90, blue: 0.45).opacity(0.10)
        case .terraria: Color(red: 0.48, green: 0.72, blue: 1.0).opacity(0.13)
        case .isaac: Color(red: 0.88, green: 0.78, blue: 0.65).opacity(0.10)
        case .metro: isDark ? Color.white.opacity(0.09) : Color.black.opacity(0.08)
        case .liquidGlass: Color.gray.opacity(0.13)
        }

        for fraction in [0.0, 0.25, 0.5, 0.75, 1.0] {
            let y = plot.maxY - plot.height * fraction
            var line = Path()
            line.move(to: CGPoint(x: plot.minX, y: y))
            line.addLine(to: CGPoint(x: plot.maxX, y: y))
            context.stroke(line, with: .color(grid), lineWidth: theme.isPixelArt ? 1.0 : 0.5)
        }
        for seconds in [0.0, 15, 30, 45, 60] {
            let x = positionX(seconds, in: plot)
            var line = Path()
            line.move(to: CGPoint(x: x, y: plot.minY))
            line.addLine(to: CGPoint(x: x, y: plot.maxY))
            context.stroke(line, with: .color(grid.opacity(0.75)), lineWidth: theme.isPixelArt ? 1.0 : 0.5)
        }
    }

    private func drawAxesAndLabels(
        in context: inout GraphicsContext,
        plot: CGRect,
        yMaximum: Double,
        theme: PeakmonTheme,
        isDark: Bool,
    ) {
        switch theme {
        case .minecraft:
            context.fill(Path(CGRect(x: plot.minX, y: plot.minY, width: plot.width, height: 2)), with: .color(Color.black.opacity(0.85)))
            context.fill(Path(CGRect(x: plot.minX, y: plot.minY, width: 2, height: plot.height)), with: .color(Color.black.opacity(0.85)))
            context.fill(Path(CGRect(x: plot.minX, y: plot.maxY - 1.5, width: plot.width, height: 1.5)), with: .color(Color.white.opacity(0.22)))
            context.fill(Path(CGRect(x: plot.maxX - 1.5, y: plot.minY, width: 1.5, height: plot.height)), with: .color(Color.white.opacity(0.22)))
        case .terraria:
            context.stroke(Path(plot), with: .color(Color(red: 0.04, green: 0.03, blue: 0.11)), lineWidth: 2)
            context.stroke(Path(plot.insetBy(dx: 1, dy: 1)), with: .color(Color(red: 0.94, green: 0.75, blue: 0.30).opacity(0.65)), lineWidth: 1.2)
        case .isaac:
            context.stroke(Path(plot), with: .color(Color(red: 0.05, green: 0.03, blue: 0.03)), lineWidth: 2.2)
        case .metro:
            context.stroke(Path(plot), with: .color(isDark ? Color.white.opacity(0.16) : Color.black.opacity(0.14)), lineWidth: 1.0)
        case .liquidGlass:
            var axes = Path()
            axes.move(to: CGPoint(x: plot.minX, y: plot.minY))
            axes.addLine(to: CGPoint(x: plot.minX, y: plot.maxY))
            axes.addLine(to: CGPoint(x: plot.maxX, y: plot.maxY))
            context.stroke(axes, with: .color(.gray.opacity(0.3)), lineWidth: 0.8)
        }

        let tickColor: Color = switch theme {
        case .terraria: Color(red: 0.96, green: 0.84, blue: 0.54)
        case .isaac: Color(red: 0.88, green: 0.80, blue: 0.68)
        case .minecraft: Color(red: 0.86, green: 0.86, blue: 0.86)
        case .liquidGlass, .metro: Color.secondary
        }
        let labelFont: Font = theme.isPixelArt ? .peakmonPixel(size: 9.0) : .caption2.monospacedDigit()

        for fraction in [0.0, 0.25, 0.5, 0.75, 1.0] {
            let y = plot.maxY - plot.height * fraction
            let format = yMaximum < 40 ? "%.1f" : "%.0f"
            context.draw(
                Text(verbatim: String(format: format, yMaximum * fraction))
                    .font(labelFont)
                    .foregroundStyle(tickColor),
                at: CGPoint(x: plot.minX - 8, y: y),
                anchor: .trailing,
            )
        }
        for seconds in [0.0, 15, 30, 45, 60] {
            let x = positionX(seconds, in: plot)
            context.draw(
                Text(verbatim: "\(Int(seconds)) s")
                    .font(labelFont)
                    .foregroundStyle(tickColor),
                at: CGPoint(x: x, y: plot.maxY + 16),
            )
        }
    }

    private func drawGaps(
        _ readings: [FrameRateReading],
        startedAt: Date,
        in context: inout GraphicsContext,
        plot: CGRect,
        theme: PeakmonTheme,
    ) {
        guard !readings.isEmpty else { return }
        let endSeconds = min(duration, max(0, session.endedAt?.timeIntervalSince(startedAt) ?? elapsed))
        var coveredEnd: TimeInterval = 0
        for reading in readings {
            let start = max(0, reading.intervalStart.timeIntervalSince(startedAt))
            if start - coveredEnd > continuityTolerance {
                drawGap(from: coveredEnd, to: min(start, endSeconds), in: &context, plot: plot, theme: theme)
            }
            coveredEnd = max(coveredEnd, reading.intervalEnd.timeIntervalSince(startedAt))
        }
        if endSeconds - coveredEnd > continuityTolerance {
            drawGap(from: coveredEnd, to: endSeconds, in: &context, plot: plot, theme: theme)
        }
    }

    private func drawGap(
        from start: TimeInterval,
        to end: TimeInterval,
        in context: inout GraphicsContext,
        plot: CGRect,
        theme: PeakmonTheme,
    ) {
        guard end > start else { return }
        let x = positionX(start, in: plot)
        let rect = CGRect(x: x, y: plot.minY, width: positionX(end, in: plot) - x, height: plot.height)
        context.fill(Path(rect), with: .color(theme.isPixelArt ? .black.opacity(0.28) : .gray.opacity(0.035)))
        for boundary in [rect.minX, rect.maxX] {
            var line = Path()
            line.move(to: CGPoint(x: boundary, y: plot.minY))
            line.addLine(to: CGPoint(x: boundary, y: plot.maxY))
            context.stroke(line, with: .color(.gray.opacity(0.32)), style: StrokeStyle(lineWidth: 0.9, dash: [4, 5]))
        }
        if rect.width >= 100 {
            context.draw(
                Text("Not measured")
                    .font(theme.isPixelArt ? .peakmonPixel(size: 9.5) : .caption2)
                    .foregroundStyle(.secondary),
                at: CGPoint(x: rect.midX, y: rect.midY),
            )
        }
    }

    private func drawReadings(
        _ readings: [FrameRateReading],
        startedAt: Date,
        in context: inout GraphicsContext,
        plot: CGRect,
        yMaximum: Double,
        color: Color,
        theme: PeakmonTheme,
    ) {
        var points: [CGPoint] = []
        var previous: FrameRateReading?
        for reading in readings {
            let start = min(duration, max(0, reading.intervalStart.timeIntervalSince(startedAt)))
            let end = min(duration, max(0, reading.intervalEnd.timeIntervalSince(startedAt)))
            guard end > start else { continue }
            if let previous, reading.intervalStart.timeIntervalSince(previous.intervalEnd) > continuityTolerance {
                drawSegment(points, in: &context, plot: plot, color: color, theme: theme)
                points.removeAll(keepingCapacity: true)
            }
            let y = positionY(reading.framesPerSecond, in: plot, maximum: yMaximum)
            points.append(CGPoint(x: positionX(start, in: plot), y: y))
            points.append(CGPoint(x: positionX(end, in: plot), y: y))
            previous = reading
        }
        drawSegment(points, in: &context, plot: plot, color: color, theme: theme)
    }

    private func drawSegment(
        _ points: [CGPoint],
        in context: inout GraphicsContext,
        plot: CGRect,
        color: Color,
        theme: PeakmonTheme,
    ) {
        guard let first = points.first, let last = points.last else { return }
        var area = Path()
        area.move(to: CGPoint(x: first.x, y: plot.maxY))
        for point in points { area.addLine(to: point) }
        area.addLine(to: CGPoint(x: last.x, y: plot.maxY))
        area.closeSubpath()

        var line = Path()
        line.move(to: first)
        for point in points.dropFirst() { line.addLine(to: point) }

        switch theme {
        case .liquidGlass:
            context.fill(
                area,
                with: .linearGradient(
                    Gradient(colors: [color.opacity(0.14), color.opacity(0)]),
                    startPoint: CGPoint(x: plot.midX, y: plot.minY),
                    endPoint: CGPoint(x: plot.midX, y: plot.maxY),
                ),
            )
            context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            context.fill(Path(ellipseIn: CGRect(x: last.x - 2.5, y: last.y - 2.5, width: 5, height: 5)), with: .color(color))

        case .minecraft:
            var scanCtx = context
            scanCtx.clip(to: area)
            scanCtx.fill(Path(plot), with: .color(color.opacity(0.18)))
            var sy = floor(plot.minY)
            while sy < plot.maxY {
                scanCtx.fill(Path(CGRect(x: plot.minX, y: sy, width: plot.width, height: 1.4)), with: .color(color.opacity(0.22)))
                sy += 3.5
            }
            context.stroke(line, with: .color(.black.opacity(0.85)), style: StrokeStyle(lineWidth: 3.6, lineCap: .square, lineJoin: .miter))
            context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 2.2, lineCap: .square, lineJoin: .miter))
            let head = CGRect(x: last.x - 3, y: last.y - 3, width: 6, height: 6)
            context.fill(Path(head.insetBy(dx: -1, dy: -1)), with: .color(.black))
            context.fill(Path(head), with: .color(.white))

        case .terraria:
            context.fill(
                area,
                with: .linearGradient(
                    Gradient(colors: [color.opacity(0.32), color.opacity(0.03)]),
                    startPoint: CGPoint(x: plot.midX, y: plot.minY),
                    endPoint: CGPoint(x: plot.midX, y: plot.maxY),
                ),
            )
            context.stroke(line, with: .color(color.opacity(0.30)), style: StrokeStyle(lineWidth: 5.0, lineCap: .round, lineJoin: .round))
            context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 2.2, lineCap: .square, lineJoin: .miter))
            var diamond = Path()
            diamond.move(to: CGPoint(x: last.x, y: last.y - 4))
            diamond.addLine(to: CGPoint(x: last.x + 4, y: last.y))
            diamond.addLine(to: CGPoint(x: last.x, y: last.y + 4))
            diamond.addLine(to: CGPoint(x: last.x - 4, y: last.y))
            diamond.closeSubpath()
            context.fill(diamond, with: .color(Color(red: 1.0, green: 0.92, blue: 0.56)))

        case .isaac:
            context.fill(
                area,
                with: .linearGradient(
                    Gradient(colors: [color.opacity(0.34), color.opacity(0.03)]),
                    startPoint: CGPoint(x: plot.midX, y: plot.minY),
                    endPoint: CGPoint(x: plot.midX, y: plot.maxY),
                ),
            )
            let ink = Color(red: 0.05, green: 0.03, blue: 0.03)
            context.stroke(line, with: .color(ink), style: StrokeStyle(lineWidth: 4.2, lineCap: .round, lineJoin: .round))
            context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
            let head = CGRect(x: last.x - 4, y: last.y - 4, width: 8, height: 8)
            context.fill(Path(ellipseIn: head), with: .color(ink))
            context.fill(Path(ellipseIn: head.insetBy(dx: 1.5, dy: 1.5)), with: .color(color))

        case .metro:
            context.fill(area, with: .color(color.opacity(0.18)))
            context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 2.0, lineCap: .butt, lineJoin: .miter))
            context.fill(Path(CGRect(x: last.x - 3, y: last.y - 3, width: 6, height: 6)), with: .color(color))
        }
    }

    private func drawMarkers(
        startedAt: Date,
        in context: inout GraphicsContext,
        plot: CGRect,
        theme: PeakmonTheme,
    ) {
        let markColor = theme == .terraria ? Color(red: 1.0, green: 0.80, blue: 0.28) : Color.orange
        for marker in session.markers {
            let seconds = marker.timestamp.timeIntervalSince(startedAt)
            guard seconds >= 0, seconds <= duration else { continue }
            let selected = selectedTime.map { abs($0.timeIntervalSince(marker.timestamp)) < 0.001 } ?? false
            let x = positionX(seconds, in: plot)
            var line = Path()
            line.move(to: CGPoint(x: x, y: plot.minY))
            line.addLine(to: CGPoint(x: x, y: plot.maxY))
            context.stroke(
                line,
                with: .color(markColor.opacity(selected ? 0.95 : 0.62)),
                style: StrokeStyle(lineWidth: selected ? 1.8 : 1.0, dash: selected ? [] : [3, 4]),
            )
            let r: CGFloat = selected ? 3.5 : 2.5
            let cap = CGRect(x: x - r, y: plot.minY, width: r * 2, height: r * 2)
            if theme.usesSharpGeometry {
                context.fill(Path(cap), with: .color(markColor))
            } else {
                context.fill(Path(ellipseIn: cap), with: .color(markColor))
            }
        }
    }

    private func positionX(_ seconds: TimeInterval, in plot: CGRect) -> CGFloat {
        plot.minX + plot.width * seconds / duration
    }

    private func positionY(_ fps: Double, in plot: CGRect, maximum: Double) -> CGFloat {
        plot.maxY - plot.height * min(1, max(0, fps / maximum))
    }
}

private struct FrameRateInspection {
    let time: Date
    let startedAt: Date
    let reading: FrameRateReading?
    let x: CGFloat
    let point: CGPoint?
    let isPinned: Bool
}

private struct FrameRateInspectionOverlay: View {
    @Environment(\.peakmonTheme) private var theme
    let inspection: FrameRateInspection
    let plot: CGRect
    let traceColor: Color

    private var tooltipWidth: CGFloat { min(244, max(130, plot.width - 16)) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Path { path in
                path.move(to: CGPoint(x: inspection.x, y: plot.minY))
                path.addLine(to: CGPoint(x: inspection.x, y: plot.maxY))
            }
            .stroke(
                theme.isPixelArt ? traceColor.opacity(0.65) : Color.secondary.opacity(0.4),
                style: StrokeStyle(lineWidth: theme.isPixelArt ? 1.3 : 0.8, dash: [4, 4]),
            )

            if let point = inspection.point {
                Group {
                    if theme.usesSharpGeometry {
                        Rectangle()
                            .fill(traceColor)
                            .frame(width: 8, height: 8)
                            .overlay { Rectangle().stroke(Color.black, lineWidth: 1.5) }
                    } else {
                        Circle()
                            .fill(traceColor)
                            .frame(width: 7, height: 7)
                            .overlay { Circle().stroke(.background, lineWidth: 2) }
                    }
                }
                .position(point)
            }

            tooltip
                .frame(width: tooltipWidth, alignment: .leading)
                .offset(x: tooltipX, y: plot.minY + 10)
        }
        .allowsHitTesting(false)
    }

    private var primaryColor: Color {
        theme == .isaac ? Color(red: 0.14, green: 0.09, blue: 0.07) : .primary
    }

    private var secondaryColor: Color {
        theme == .isaac ? Color(red: 0.34, green: 0.24, blue: 0.18) : .secondary
    }

    private var accentReadoutColor: Color {
        theme == .isaac ? Color(red: 0.62, green: 0.10, blue: 0.12) : traceColor
    }

    private var tooltip: some View {
        PeakmonChartTooltipSurface {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Text(verbatim: String(format: "%.1f s", inspection.time.timeIntervalSince(inspection.startedAt)))
                        .font(theme.isPixelArt ? .peakmonPixel(size: 10) : .caption.monospacedDigit().weight(.medium))
                    Spacer(minLength: 6)
                    if inspection.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.caption2)
                            .accessibilityLabel("Pinned inspection")
                    }
                }
                .foregroundStyle(secondaryColor)

                if let reading = inspection.reading {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(verbatim: String(format: "%.1f", reading.framesPerSecond))
                            .font(theme.isPixelArt ? .peakmonPixel(size: 13) : .callout.monospacedDigit().weight(.semibold))
                            .foregroundStyle(accentReadoutColor)
                        Text("FPS")
                            .font(theme.isPixelArt ? .peakmonPixel(size: 9.5) : .caption)
                            .foregroundStyle(secondaryColor)
                    }
                    HStack(spacing: 6) {
                        Text("Recorded window")
                        Spacer(minLength: 4)
                        Text(verbatim: String(format: "%.2f–%.2f s", reading.intervalStart.timeIntervalSince(inspection.startedAt), reading.intervalEnd.timeIntervalSince(inspection.startedAt)))
                            .monospacedDigit()
                    }
                    .font(theme.isPixelArt ? .peakmonPixel(size: 9) : .caption2)
                    .foregroundStyle(secondaryColor)

                    if let interval = reading.frameIntervalMilliseconds {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("Mean frame-on-glass interval")
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 4)
                            Text(verbatim: String(format: "%.2f ms", interval))
                                .monospacedDigit()
                                .fixedSize()
                        }
                        .font(theme.isPixelArt ? .peakmonPixel(size: 9) : .caption2)
                        .foregroundStyle(secondaryColor)
                    }
                } else {
                    Text("Not measured")
                        .font(theme.isPixelArt ? .peakmonPixel(size: 10) : .caption.weight(.medium))
                        .foregroundStyle(primaryColor)
                }
            }
        }
    }

    private var tooltipX: CGFloat {
        let preferred = inspection.x > plot.midX ? inspection.x - tooltipWidth - 12 : inspection.x + 12
        return min(max(preferred, plot.minX), max(plot.minX, plot.maxX - tooltipWidth))
    }
}
