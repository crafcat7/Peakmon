//
//  DashboardProcessesPanel.swift
//  Peakmon
//
//  Full-width "Processes" table at the bottom of the metric grid,
//  upgraded with Minecraft chiseled-stone block header, Binding of Isaac
//  torn fibrous parchment tag & cellar ledger, Terraria gilded frame,
//  and Microsoft Metro sharp Live Tile table chrome!
//

import AppKit
import PeakmonCore
import PeakmonUI
import SwiftUI

struct DashboardProcessesPanel: View {
    @Environment(ProcessesStore.self) private var processesStore
    @Environment(\.cardSettings) private var cardSettings
    @Environment(\.peakmonTheme) private var theme

    @State private var sortKey: ProcessGrouping.GroupSortKey = .cpu
    @State private var sortAscending = false
    @State private var inspecting: ProcessGroup?
    @State private var selectedID: ProcessGroup.ID?

    let scrollHeight: CGFloat

    init(scrollHeight: CGFloat = 320) {
        self.scrollHeight = scrollHeight
    }

    private var tint: Color { cardSettings.tint(.processes) }

    var body: some View {
        let groups = ProcessGrouping.group(processesStore.latestProcesses, sortedBy: sortKey, ascending: sortAscending)
        let maxCPU = max(groups.map(\.totalCPU).max() ?? 100, 1)

        return VStack(alignment: .leading, spacing: theme == .minecraft ? 15 : 12) {
            header(groupCount: groups.count, processCount: processesStore.latestProcesses.count)
            tableBody(groups: groups, maxCPU: maxCPU)
        }
        .padding(.top, theme == .minecraft ? 9.5 : (theme.isPixelArt ? 11 : 18))
        .padding(.horizontal, 20)
        .padding(.bottom, 18)
        .peakmonGlassSurface(
            tint: tint,
            tintOpacity: DashboardCardMetrics.cardTintOpacity,
            showsMaterialHeader: true,
            role: .processes,
        )
        .environment(\.peakmonCardRole, .processes)
        .peakmonSurfaceStroke(Color.gray.opacity(0.18), cornerRadius: 14, lineWidth: 0.5)
        .peakmonSurfaceClip(cornerRadius: 14)
        .sheet(item: $inspecting) { g in
            CardSettingsScope {
                ProcessDetailSheet(group: g) {
                    inspecting = nil
                }
            }
        }
    }

    @ViewBuilder
    private func header(groupCount: Int, processCount: Int) -> some View {
        let summaryText = "\(groupCount) apps · \(processCount) processes · \(sortKey == .cpu ? "CPU%" : "Memory")"

        switch theme {
        case .minecraft:
            HStack(spacing: 10) {
                HStack(spacing: 7) {
                    PeakmonIconBadge(
                        systemImage: "list.bullet.rectangle",
                        tint: tint,
                        boxSize: 17,
                        glyphSize: 10,
                        role: .processes,
                    )
                    Text("Processes")
                        .peakmonCardTitle()
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(PeakmonCardRole.processes.minecraftBodyColor(isDark: true))
                .overlay {
                    ZStack {
                        Rectangle().strokeBorder(Color.black.opacity(0.92), lineWidth: 2)
                        Rectangle().inset(by: 2).strokeBorder(Color.white.opacity(0.28), lineWidth: 1)
                    }
                }

                Spacer()

                Text(summaryText)
                    .font(.peakmonPixel(size: 10))
                    .foregroundStyle(Color.white.opacity(0.92))
                    .shadow(color: .black.opacity(0.9), radius: 0, x: 1, y: 1)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.black.opacity(0.56))
                    .overlay {
                        Rectangle().strokeBorder(Color.black.opacity(0.85), lineWidth: 1.5)
                    }
                    .padding(.trailing, 38)
            }
            .frame(height: 29)

        case .isaac:
            HStack(spacing: 10) {
                IsaacParchmentTag(
                    title: "Processes",
                    systemImage: "list.bullet.rectangle",
                    tint: tint,
                )
                PeakmonPixelSprite("isaac_coin", size: 19)
                PeakmonPixelSprite("isaac_skull", size: 18)

                Spacer()

                Text(summaryText)
                    .font(.peakmonPixel(size: 10))
                    .foregroundStyle(Color(red: 0.90, green: 0.82, blue: 0.68))
                    .shadow(color: .black.opacity(0.9), radius: 0, x: 1, y: 1)
            }
            .frame(height: 30)

        case .terraria:
            HStack(spacing: 8) {
                PeakmonIconBadge(
                    systemImage: "list.bullet.rectangle",
                    tint: tint,
                    boxSize: 18,
                    glyphSize: 10,
                    role: .processes,
                )
                Text("Processes")
                    .peakmonCardTitle()
                PeakmonPixelSprite("tr_crystal", size: 14)

                Spacer()

                Text(summaryText)
                    .font(.peakmonPixel(size: 10))
                    .foregroundStyle(Color(red: 0.96, green: 0.84, blue: 0.54))
                    .shadow(color: .black.opacity(0.9), radius: 0, x: 1, y: 1)
            }

        case .liquidGlass, .metro:
            HStack(spacing: 9) {
                PeakmonIconBadge(
                    systemImage: "list.bullet.rectangle",
                    tint: tint,
                    boxSize: 20,
                    glyphSize: 10,
                    role: .processes,
                )
                Text("Processes")
                    .peakmonCardTitle()
                Spacer()
                Text("\(groupCount) apps · \(processCount) processes · sorted by \(sortKey == .cpu ? "CPU%" : "Memory")")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func tableBody(groups: [ProcessGroup], maxCPU: Double) -> some View {
        VStack(spacing: 0) {
            columnHeader
            tableDivider
            if groups.isEmpty {
                Text("Collecting process data…")
                    .font(theme.isPixelArt ? .peakmonPixel(size: 11) : .callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 32)
                    .frame(height: scrollHeight, alignment: .topLeading)
            } else {
                ScrollView(.vertical, showsIndicators: true) {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(groups.enumerated()), id: \.element.id) { idx, g in
                            row(g, maxCPU: maxCPU)
                                .background(rowBackground(id: g.id, index: idx))
                        }
                    }
                }
                .frame(height: scrollHeight)
            }
        }
        .background {
            if theme == .minecraft {
                Rectangle().fill(Color.black.opacity(0.32))
                    .overlay {
                        Rectangle().strokeBorder(Color.black.opacity(0.75), lineWidth: 1.5)
                    }
                    .allowsHitTesting(false)
            } else if theme == .terraria {
                Rectangle().fill(Color(red: 0.04, green: 0.05, blue: 0.14).opacity(0.45))
                    .overlay {
                        Rectangle().strokeBorder(Color(red: 0.94, green: 0.75, blue: 0.30).opacity(0.32), lineWidth: 1)
                    }
                    .allowsHitTesting(false)
            } else if theme == .isaac {
                Rectangle().fill(Color.black.opacity(0.24))
                    .overlay {
                        Rectangle().strokeBorder(Color(red: 0.05, green: 0.03, blue: 0.03), lineWidth: 2)
                    }
                    .allowsHitTesting(false)
            }
        }
    }

    @ViewBuilder
    private var tableDivider: some View {
        if theme == .terraria {
            Rectangle().fill(Color(red: 0.94, green: 0.75, blue: 0.30).opacity(0.35)).frame(height: 1)
        } else if theme == .isaac {
            Rectangle().fill(Color.black.opacity(0.65)).frame(height: 1.5)
        } else if theme == .minecraft {
            Rectangle().fill(Color.black.opacity(0.75)).frame(height: 1.5)
        } else {
            Divider().opacity(0.4)
        }
    }

    private var columnHeader: some View {
        HStack(spacing: 12) {
            Text("Application")
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("PIDs")
                .frame(width: 110, alignment: .trailing)
            sortableHeader(label: "CPU%", key: .cpu, width: 220)
                .help("Per-process CPU usage; 100% equals one logical core.")
            sortableHeader(label: "MEM", key: .memory, width: 100)
        }
        .font(theme.isPixelArt ? .peakmonPixel(size: 9.5) : .caption2.weight(.semibold))
        .textCase(theme == .metro ? .lowercase : .uppercase)
        .foregroundStyle(theme.isPixelArt ? Color.white.opacity(0.72) : Color.secondary)
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
    }

    private func sortableHeader(label: String, key: ProcessGrouping.GroupSortKey, width: CGFloat)
        -> some View
    {
        let activeColor: Color = switch theme {
        case .minecraft: Color(red: 1.0, green: 0.88, blue: 0.36)
        case .terraria: Color(red: 0.98, green: 0.84, blue: 0.42)
        case .isaac: Color(red: 0.95, green: 0.86, blue: 0.68)
        case .liquidGlass, .metro: Color.primary
        }

        return Button {
            if sortKey == key {
                sortAscending.toggle()
            } else {
                sortKey = key
                sortAscending = false
            }
        } label: {
            HStack(spacing: 4) {
                if sortKey == key {
                    Image(systemName: sortAscending ? "arrow.up" : "arrow.down")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(activeColor)
                }
                Text(LocalizedStringKey(label))
                    .foregroundStyle(sortKey == key ? activeColor : (theme.isPixelArt ? Color.white.opacity(0.65) : .secondary))
            }
            .frame(width: width, alignment: .trailing)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(Text("Sort by \(label)"))
    }

    private func row(_ g: ProcessGroup, maxCPU: Double) -> some View {
        Button {
            if selectedID == g.id {
                inspecting = g
            } else {
                selectedID = g.id
            }
        } label: {
            rowContent(g, maxCPU: maxCPU)
        }
        .buttonStyle(.plain)
    }

    private func rowContent(_ g: ProcessGroup, maxCPU: Double) -> some View {
        let badgeRadius = theme.resolvedCornerRadius(99)

        return HStack(spacing: 12) {
            HStack(spacing: 10) {
                appIcon(for: g)
                    .frame(width: 18, height: 18)
                Text(g.displayName)
                    .font(theme.isPixelArt
                          ? .system(size: 12.5, weight: .semibold, design: .monospaced)
                          : .callout)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if g.children.count > 1 {
                    Text("\(g.children.count)")
                        .font(theme.isPixelArt
                              ? .peakmonPixel(size: 9)
                              : .caption2.monospacedDigit().weight(.semibold))
                        .foregroundStyle(theme.isPixelArt ? Color.white.opacity(0.9) : .secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(
                            theme.isPixelArt ? Color.black.opacity(0.45) : Color.secondary.opacity(0.15),
                            in: .rect(cornerRadius: badgeRadius),
                        )
                        .overlay {
                            if theme.usesSharpGeometry {
                                Rectangle()
                                    .strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
                            }
                        }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text("\(g.children[0].pid)\(g.children.count > 1 ? " +\(g.children.count - 1)" : "")")
                .font(theme.isPixelArt ? .peakmonPixel(size: 10) : .callout.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 110, alignment: .trailing)

            cpuCell(g.totalCPU, maxCPU: maxCPU)
                .frame(width: 220, alignment: .trailing)

            Text(DashboardFormatting.bytesShort(Double(g.totalMemory)))
                .font(theme.isPixelArt ? .peakmonPixel(size: 10.5) : .callout.monospacedDigit())
                .foregroundStyle(theme.isPixelArt ? Color.white.opacity(0.90) : .secondary)
                .frame(width: 100, alignment: .trailing)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 10)
        .contentShape(.rect)
    }

    private func rowBackground(id: ProcessGroup.ID, index: Int) -> Color {
        if selectedID == id {
            return tint.opacity(theme.isPixelArt ? 0.28 : 0.18)
        }
        if theme.isPixelArt {
            return index.isMultiple(of: 2) ? Color.clear : Color.white.opacity(0.035)
        }
        return index.isMultiple(of: 2) ? Color.clear : Color.primary.opacity(0.03)
    }

    @ViewBuilder
    private func appIcon(for g: ProcessGroup) -> some View {
        if !g.bundlePath.isEmpty {
            Image(nsImage: AppIconCache.shared.icon(forBundleAt: g.bundlePath))
                .resizable()
                .interpolation(.high)
        } else {
            Image(systemName: "gearshape")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.tertiary)
                .frame(width: 18, height: 18)
        }
    }

    private func cpuCell(_ cpu: Double, maxCPU: Double) -> some View {
        let ratio = min(1, max(0, cpu / maxCPU))
        let cpuTint = DashboardFormatting.cpuTint(cpu)
        return HStack(spacing: 8) {
            ProportionalBarView(
                fraction: ratio,
                color: cpuTint,
                height: 6,
                showsOrnateCrest: false,
            )
            .frame(maxHeight: .infinity, alignment: .center)
            .frame(height: 14)

            Text(String(format: "%.1f%%", cpu))
                .font(theme.isPixelArt
                      ? .peakmonPixel(size: 10.5)
                      : .callout.monospacedDigit())
                .foregroundStyle(cpuTint)
                .shadow(color: theme.isPixelArt ? .black.opacity(0.85) : .clear, radius: 0, x: 1, y: 1)
                .frame(width: 68, alignment: .trailing)
        }
    }
}

private final class AppIconCache {
    static let shared = AppIconCache()
    private let lock = NSLock()
    private var storage: [String: NSImage] = [:]

    func icon(forBundleAt path: String) -> NSImage {
        lock.lock()
        if let cached = storage[path] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let image = NSWorkspace.shared.icon(forFile: path)
        lock.lock()
        storage[path] = image
        lock.unlock()
        return image
    }
}
