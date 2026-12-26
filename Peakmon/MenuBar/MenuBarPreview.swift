//
//  MenuBarPreview.swift
//  Peakmon
//
//  Settings-page widgets that visualise the user's `MenuBarSegment`
//  selection, adapting container geometry and controls to PeakmonTheme.
//

import PeakmonCore
import PeakmonUI
import SwiftUI

struct MenuBarLivePreview: View {
    let segments: [MenuBarSegment]
    let store: MetricsStore

    @Environment(\.cardSettings) private var cardSettings
    @Environment(\.peakmonTheme) private var theme
    @Environment(HistoryIssuesStore.self) private var historyIssuesStore

    var body: some View {
        let boxRadius = theme.resolvedCornerRadius(8)
        let pillRadius = theme.resolvedCornerRadius(99)

        GeometryReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    content
                        .padding(.horizontal, 12)
                        .frame(height: 30)
                        .background(
                            LinearGradient(
                                colors: [Color.black.opacity(0.9), Color.black.opacity(0.75)],
                                startPoint: .top,
                                endPoint: .bottom,
                            ),
                            in: .rect(cornerRadius: pillRadius),
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: pillRadius)
                                .stroke(
                                    theme == .terraria
                                        ? Color(red: 0.94, green: 0.75, blue: 0.30).opacity(0.55)
                                        : Color.white.opacity(0.18),
                                    lineWidth: theme.isPixelArt ? 1.3 : 0.8,
                                )
                        }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 6)
                .frame(minWidth: proxy.size.width)
            }
        }
        .frame(height: 42)
        .frame(maxWidth: .infinity)
        .background {
            switch theme {
            case .liquidGlass:
                RoundedRectangle(cornerRadius: boxRadius)
                    .fill(Color.gray.opacity(0.08))
            case .isaac:
                let shape = IsaacWobblyRectShape(seed: 61, amplitude: 1.0)
                ZStack {
                    shape.fill(Color.black.opacity(0.32))
                    shape.stroke(Color(red: 0.05, green: 0.03, blue: 0.03), lineWidth: 2.0)
                }
            case .minecraft, .terraria:
                let shape = VoxelNotchedRectShape(notch: 2.5)
                ZStack {
                    shape.fill(Color.black.opacity(0.32))
                    shape.stroke(theme == .terraria ? Color(red: 0.96, green: 0.78, blue: 0.30).opacity(0.45) : Color.black.opacity(0.8), lineWidth: 1.5)
                }
            case .metro:
                ZStack {
                    Rectangle().fill(Color.black.opacity(0.28))
                    Rectangle().strokeBorder(Color.white.opacity(0.20), lineWidth: 1.0)
                }
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if segments.isEmpty {
            Text("Peakmon")
                .foregroundStyle(.white.opacity(0.85))
                .font(theme.isPixelArt ? .peakmonPixel(size: 11) : .system(size: 12, weight: .medium))
        } else {
            HStack(spacing: 6) {
                ForEach(Array(segments.enumerated()), id: \.offset) { index, segment in
                    if index > 0 {
                        Rectangle()
                            .fill(Color.white.opacity(0.35))
                            .frame(width: 0.5, height: 16)
                    }
                    MenuBarSegmentBlock(
                        segment: segment,
                        store: store,
                        tints: [
                            .cpu: cardSettings.tint(.cpu),
                            .memory: cardSettings.tint(.memory),
                            .disk: cardSettings.tint(.disk),
                            .network: cardSettings.tint(.network),
                            .gpu: cardSettings.tint(.gpu),
                            .power: cardSettings.tint(.power),
                        ],
                        historyIssuesStore: historyIssuesStore,
                    )
                }
            }
            .font(.system(size: 11, weight: .medium).monospacedDigit())
            .foregroundStyle(.white)
        }
    }
}

struct MenuBarSegmentRow: View {
    @Environment(\.peakmonTheme) private var theme
    let segment: MenuBarSegment
    let isSelected: Bool
    var showsDragHandle: Bool = false
    let onToggle: () -> Void

    @State private var isHovering = false
    @State private var isHandleHovering = false

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onToggle) {
                HStack(spacing: 12) {
                    actionBadge
                        .frame(width: 22)

                    Image(systemName: segment.systemImage)
                        .font(.system(size: 14))
                        .foregroundStyle(.secondary)
                        .frame(width: 20)

                    Text(LocalizedStringKey(segment.title))
                        .font(theme.isPixelArt ? .peakmonPixel(size: 10.5) : .system(size: 13))
                        .foregroundStyle(.primary)

                    Spacer()
                }
            }
            .buttonStyle(.plain)

            if showsDragHandle {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(isHandleHovering ? .primary : .tertiary)
                    .padding(.horizontal, 4)
                    .onHover { isHandleHovering = $0 }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .contentShape(.rect)
        .background(
            isHovering ? Color.primary.opacity(0.06) : Color.clear,
        )
        .onHover { isHovering = $0 }
        .animation(.easeInOut(duration: 0.12), value: isHovering)
    }

    @ViewBuilder
    private var actionBadge: some View {
        if theme == .liquidGlass {
            Image(systemName: isSelected ? "minus.circle.fill" : "plus.circle.fill")
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(isSelected ? Color.red.opacity(0.85) : Color.accentColor)
        } else {
            let fill = isSelected ? Color(red: 0.72, green: 0.16, blue: 0.18) : (theme == .metro ? (Color(hex: "#0078D7") ?? .blue) : Color(red: 0.22, green: 0.56, blue: 0.26))
            ZStack {
                Rectangle().fill(fill)
                Rectangle().strokeBorder(theme == .metro ? Color.white.opacity(0.75) : Color.black.opacity(0.85), lineWidth: 1.4)
                Image(systemName: isSelected ? "minus" : "plus")
                    .font(.system(size: 9, weight: .black))
                    .foregroundStyle(.white)
            }
            .frame(width: 17, height: 17)
        }
    }
}

struct MenuBarSegmentList: View {
    @Environment(\.peakmonTheme) private var theme
    let title: String
    let items: [MenuBarSegment]
    let emptyHint: String?
    let reorderable: Bool
    let onToggle: (MenuBarSegment) -> Void
    var onMove: ((MenuBarSegment, MenuBarSegment) -> Void)?

    @State private var dropTarget: MenuBarSegment?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(LocalizedStringKey(title))
                .font(theme.isPixelArt ? .peakmonPixel(size: 9.5) : .caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(theme == .metro ? .lowercase : .uppercase)
                .padding(.leading, 4)

            container
        }
    }

    private var container: some View {
        let radius = theme.resolvedCornerRadius(10)
        return Group {
            if items.isEmpty, let hint = emptyHint {
                Text(LocalizedStringKey(hint))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            } else {
                rowsStack
            }
        }
        .frame(maxWidth: .infinity)
        .background {
            switch theme {
            case .liquidGlass:
                RoundedRectangle(cornerRadius: radius)
                    .fill(Color.gray.opacity(0.06))
                    .overlay {
                        RoundedRectangle(cornerRadius: radius)
                            .stroke(Color.gray.opacity(0.18), lineWidth: 0.5)
                    }
            case .isaac:
                let shape = IsaacWobblyRectShape(seed: 77, amplitude: 1.0)
                ZStack {
                    shape.fill(Color.black.opacity(0.28))
                    shape.stroke(Color(red: 0.05, green: 0.03, blue: 0.03), lineWidth: 2.0)
                }
            case .minecraft, .terraria:
                let shape = VoxelNotchedRectShape(notch: 2.5)
                ZStack {
                    shape.fill(Color.black.opacity(0.28))
                    shape.stroke(theme == .terraria ? Color(red: 0.96, green: 0.78, blue: 0.30).opacity(0.45) : Color.black.opacity(0.75), lineWidth: 1.5)
                }
            case .metro:
                ZStack {
                    Rectangle().fill(Color.black.opacity(0.22))
                    Rectangle().strokeBorder(Color.white.opacity(0.18), lineWidth: 1.0)
                }
            }
        }
    }

    private var rowsStack: some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, segment in
                row(for: segment)
                if index < items.count - 1 {
                    PeakmonDivider().padding(.leading, 50)
                }
            }
        }
    }

    @ViewBuilder
    private func row(for segment: MenuBarSegment) -> some View {
        let isTarget = dropTarget == segment
        let base = MenuBarSegmentRow(
            segment: segment,
            isSelected: reorderable,
            showsDragHandle: reorderable,
        ) {
            onToggle(segment)
        }
        .overlay(alignment: .top) {
            if isTarget {
                Rectangle()
                    .fill(Color.accentColor)
                    .frame(height: 2)
            }
        }

        if reorderable {
            base
                .draggable(segment)
                .dropDestination(for: MenuBarSegment.self) { dropped, _ in
                    guard let source = dropped.first, source != segment else { return false }
                    onMove?(source, segment)
                    dropTarget = nil
                    return true
                } isTargeted: { targeted in
                    dropTarget = targeted ? segment : (dropTarget == segment ? nil : dropTarget)
                }
        } else {
            base
        }
    }
}
