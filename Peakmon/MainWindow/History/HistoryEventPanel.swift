//
//  HistoryEventPanel.swift
//  Peakmon
//
//  Shared anomaly presentation for History and Dashboard,
//  upgraded for Liquid Glass, Minecraft, Terraria, Binding of Isaac, and Metro!
//

import PeakmonCore
import PeakmonUI
import SwiftUI

struct HistoryEventPanel: View {
    @Environment(\.peakmonTheme) private var theme

    let events: [HistoryAnomalyEvent]
    let supportsAnomalies: Bool
    let focusedEventID: UUID?

    private var orderedEvents: [HistoryAnomalyEvent] {
        events.sorted {
            if $0.severity != $1.severity {
                return $0.severity > $1.severity
            }
            return $0.startDate > $1.startDate
        }
    }

    @ViewBuilder
    var body: some View {
        if events.isEmpty {
            compactEmptyPanel
        } else {
            expandedPanel
        }
    }

    @ViewBuilder
    private var panelTitle: some View {
        if theme == .isaac {
            HStack(spacing: 8) {
                IsaacParchmentTag(
                    title: "Anomalies",
                    systemImage: "exclamationmark.triangle.fill",
                    tint: .red,
                )
                PeakmonPixelSprite("isaac_skull_red", size: 17)
            }
        } else {
            Text("Anomalies")
                .font(theme.isPixelArt ? .peakmonPixel(size: 12) : .headline)
                .textCase(theme == .metro ? .lowercase : nil)
                .shadow(color: theme.isPixelArt ? .black.opacity(0.9) : .clear, radius: 0, x: 1.5, y: 1.5)
                .lineLimit(1)
        }
    }

    private var compactEmptyPanel: some View {
        HStack(spacing: 10) {
            panelTitle

            if supportsAnomalies {
                countBadge
            }

            Spacer(minLength: 12)

            Text(LocalizedStringKey(supportsAnomalies ? "No anomalies in this range" : "Not monitored for anomalies"))
                .font(theme.isPixelArt ? .peakmonPixel(size: 10) : .callout)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.82)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .peakmonGlassSurface(role: .banner)
        .peakmonSurfaceStroke(Color.gray.opacity(0.18), cornerRadius: 14, lineWidth: 0.5)
        .peakmonSurfaceClip(cornerRadius: 14)
    }

    private var expandedPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                panelTitle
                Spacer()
                countBadge
            }

            VStack(spacing: 0) {
                ForEach(Array(orderedEvents.enumerated()), id: \.element.id) { index, event in
                    HistoryEventRow(
                        event: event,
                        isFocused: event.id == focusedEventID,
                    )
                    .id(event.id)
                    if index < orderedEvents.count - 1 {
                        Divider().opacity(0.5)
                    }
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .peakmonGlassSurface(role: .processes)
        .peakmonSurfaceStroke(Color.gray.opacity(0.18), cornerRadius: 14, lineWidth: 0.5)
        .peakmonSurfaceClip(cornerRadius: 14)
    }

    private var countBadge: some View {
        let radius = theme.resolvedCornerRadius(99)
        return Text("\(events.count)")
            .font(theme.isPixelArt ? .peakmonPixel(size: 10) : .caption.monospacedDigit().weight(.semibold))
            .foregroundStyle(theme.isPixelArt ? Color.white.opacity(0.9) : .secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                theme.isPixelArt ? Color.black.opacity(0.42) : Color.secondary.opacity(0.15),
                in: .rect(cornerRadius: radius),
            )
            .overlay {
                if theme.usesSharpGeometry {
                    Rectangle().strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
                }
            }
    }
}

private struct HistoryEventRow: View {
    @Environment(\.peakmonTheme) private var theme
    let event: HistoryAnomalyEvent
    let isFocused: Bool

    var body: some View {
        let badgeRadius = theme.resolvedCornerRadius(99)
        let cardRadius = theme.resolvedCornerRadius(9)

        return HStack(alignment: .top, spacing: 12) {
            PeakmonIconBadge(
                systemImage: event.kind.systemImage,
                tint: event.severity.tint,
                boxSize: 24,
                glyphSize: 12,
            )

            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 12) {
                    HStack(spacing: 8) {
                        Text(LocalizedStringKey(event.kind.title))
                            .font(theme.isPixelArt ? .peakmonPixel(size: 11) : .subheadline.weight(.semibold))
                            .shadow(color: theme.isPixelArt ? .black.opacity(0.85) : .clear, radius: 0, x: 1, y: 1)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Text(LocalizedStringKey(event.severity.title))
                            .font(theme.isPixelArt ? .peakmonPixel(size: 9) : .caption2.weight(.semibold))
                            .foregroundStyle(event.severity.tint)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(event.severity.tint.opacity(0.16), in: .rect(cornerRadius: badgeRadius))
                            .overlay {
                                if theme.usesSharpGeometry {
                                    Rectangle().strokeBorder(event.severity.tint.opacity(0.55), lineWidth: 1)
                                }
                            }
                    }

                    Spacer(minLength: 16)

                    VStack(alignment: .trailing, spacing: 2) {
                        Text(LocalizedStringKey(peakValueText))
                            .font(theme.isPixelArt ? .peakmonPixel(size: 11) : .callout.monospacedDigit().weight(.medium))
                            .shadow(color: theme.isPixelArt ? .black.opacity(0.85) : .clear, radius: 0, x: 1, y: 1)
                            .lineLimit(1)
                        Text(timeRange)
                            .font(theme.isPixelArt ? .peakmonPixel(size: 9) : .caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Text(event.reason)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                if !event.processes.isEmpty {
                    processAttribution
                }
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 11)
        .background(
            isFocused ? Color.primary.opacity(0.05) : Color.clear,
            in: .rect(cornerRadius: cardRadius),
        )
        .overlay(alignment: .leading) {
            if isFocused {
                RoundedRectangle(cornerRadius: badgeRadius)
                    .fill(event.severity.tint.opacity(0.82))
                    .frame(width: 3)
                    .padding(.vertical, 10)
            }
        }
    }

    private var timeRange: String {
        let start = event.startDate.formatted(date: .omitted, time: .shortened)
        let end = event.endDate.formatted(date: .omitted, time: .shortened)
        return "\(start) - \(end)"
    }

    private var processAttribution: some View {
        let radius = theme.resolvedCornerRadius(8)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                processAttributionLabel

                ForEach(Array(event.processes.prefix(3))) { process in
                    processChip(process)
                }

                Spacer(minLength: 0)
            }

            HStack(spacing: 8) {
                processAttributionLabel
                Text(processSummary)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            theme.isPixelArt ? Color.black.opacity(0.28) : Color.primary.opacity(0.045),
            in: .rect(cornerRadius: radius),
        )
        .overlay {
            if theme.usesSharpGeometry {
                Rectangle().strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
            }
        }
    }

    private var processAttributionLabel: some View {
        Label("Possible causes", systemImage: "person.2.fill")
            .font(theme.isPixelArt ? .peakmonPixel(size: 9) : .caption2.weight(.semibold))
            .foregroundStyle(.secondary)
            .fixedSize()
    }

    private func processChip(_ process: HistoryAnomalyProcessSnapshot) -> some View {
        let radius = theme.resolvedCornerRadius(99)
        return HStack(spacing: 5) {
            Text(process.name)
                .font(.caption2.weight(.medium))
                .lineLimit(1)
                .truncationMode(.middle)
            Text(processMetric(process))
                .font(theme.isPixelArt ? .peakmonPixel(size: 8.5) : .caption2.monospacedDigit().weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            theme.isPixelArt ? Color.black.opacity(0.45) : Color.primary.opacity(0.06),
            in: .rect(cornerRadius: radius),
        )
        .overlay {
            RoundedRectangle(cornerRadius: radius)
                .stroke(Color.primary.opacity(0.14), lineWidth: theme.isPixelArt ? 1.0 : 0.5)
        }
    }

    private var processSummary: String {
        event.processes.prefix(3).map { process in
            "\(process.name)  \(processMetric(process))"
        }
        .joined(separator: "   ·   ")
    }

    private func processMetric(_ process: HistoryAnomalyProcessSnapshot) -> String {
        switch event.kind {
        case .memoryPressure, .memorySwapHigh:
            DashboardFormatting.bytesShort(Double(process.memoryBytes))
        default:
            "\(Int(process.cpuPercent.rounded()))% CPU"
        }
    }

    private var peakValueText: String {
        if event.metricKind == .memoryPressureLevel {
            return memoryPressureLabel(Int(event.peakValue))
        }
        return formatMetricValue(event.peakValue, unit: event.unit)
    }
}

extension HistoryAnomalyKind {
    var title: String {
        switch self {
        case .cpuSustainedHigh: "CPU sustained high"
        case .gpuSustainedHigh: "GPU sustained high"
        case .memoryPressure: "Memory pressure"
        case .memorySwapHigh: "Swap elevated"
        case .powerSustainedHigh: "Power sustained high"
        case .diskReadSustainedHigh: "Disk read sustained"
        case .diskWriteSustainedHigh: "Disk write sustained"
        case .networkInSustainedHigh: "Network receive sustained"
        case .networkOutSustainedHigh: "Network send sustained"
        case .thermalCPUHigh: "CPU thermal high"
        case .thermalGPUHigh: "GPU thermal high"
        }
    }

    var systemImage: String {
        switch self {
        case .cpuSustainedHigh: "cpu"
        case .gpuSustainedHigh: "cpu.fill"
        case .memoryPressure: "memorychip"
        case .memorySwapHigh: "arrow.left.arrow.right"
        case .powerSustainedHigh: "bolt.fill"
        case .diskReadSustainedHigh, .diskWriteSustainedHigh: "internaldrive"
        case .networkInSustainedHigh, .networkOutSustainedHigh: "network"
        case .thermalCPUHigh, .thermalGPUHigh: "thermometer.medium"
        }
    }
}

extension HistoryAnomalySeverity {
    var title: String {
        switch self {
        case .low: "Low"
        case .medium: "Medium"
        case .high: "High"
        }
    }

    var tint: Color {
        switch self {
        case .low: .yellow
        case .medium: .orange
        case .high: .red
        }
    }
}

func formatMetricValue(_ value: Double?, unit: MetricUnit) -> String {
    guard let value else { return "--" }
    switch unit {
    case .percent, .ratio:
        return String(format: "%.0f%%", value)
    case .bytes:
        return DashboardFormatting.bytesShort(value)
    case .bytesPerSecond:
        return DashboardFormatting.rateShort(value)
    case .count:
        return String(format: "%.0f", value)
    case .watts:
        return DashboardFormatting.wattsChip(value)
    case .celsius:
        return "\(Int(value.rounded()))°C"
    case .rpm:
        return String(format: "%.0f rpm", value)
    }
}

func durationText(_ interval: TimeInterval?) -> String {
    guard let interval else { return "--" }
    let seconds = max(0, Int(interval.rounded()))
    if seconds < 60 {
        return "\(seconds)s"
    }
    let minutes = seconds / 60
    if minutes < 60 {
        return "\(minutes)m"
    }
    let hours = minutes / 60
    let remainder = minutes % 60
    if remainder == 0 {
        return "\(hours)h"
    }
    return "\(hours)h \(remainder)m"
}

func memoryPressureLabel(_ level: Int) -> String {
    switch level {
    case 2: "Warning"
    case 4: "Urgent"
    case 8: "Critical"
    default: "Normal"
    }
}
