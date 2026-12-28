//
//  ProcessRow.swift
//  Peakmon
//
//  Single row inside the Top Processes popover card, themed via PeakmonTheme.
//

import PeakmonCore
import PeakmonUI
import SwiftUI

struct ProcessRow: View {
    @Environment(\.peakmonTheme) private var theme
    let snapshot: ProcessSnapshot
    let showMemory: Bool

    var body: some View {
        HStack(spacing: 8) {
            Text(snapshot.name)
                .font(theme.isPixelArt
                      ? .system(size: 11, weight: .semibold, design: .monospaced)
                      : .caption.monospaced())
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)

            Text(metricText)
                .font(theme.isPixelArt
                      ? .peakmonPixel(size: 9.5)
                      : .caption.monospacedDigit().weight(.semibold))
                .foregroundStyle(metricColor)
                .shadow(color: theme.isPixelArt ? .black.opacity(0.85) : .clear, radius: 0, x: 1, y: 1)
                .frame(minWidth: 56, alignment: .trailing)
        }
        .contentShape(.rect)
        .help("PID \(snapshot.pid) — \(detailedTooltip)")
    }

    private var metricColor: Color {
        guard theme == .liquidGlass else { return .primary }
        return showMemory ? .secondary : DashboardFormatting.cpuTint(snapshot.cpuPercent)
    }

    private var metricText: String {
        if showMemory {
            return DashboardFormatting.bytesShort(Double(snapshot.memoryBytes))
        }
        if snapshot.cpuPercent >= 100 {
            return String(format: "%.0f%%", snapshot.cpuPercent)
        }
        return String(format: "%.1f%%", snapshot.cpuPercent)
    }

    private var detailedTooltip: String {
        let cpu = String(format: "%.1f%% CPU", snapshot.cpuPercent)
        let ram = DashboardFormatting.bytesShort(Double(snapshot.memoryBytes)) + " RAM"
        return "\(cpu) · \(ram)"
    }
}
