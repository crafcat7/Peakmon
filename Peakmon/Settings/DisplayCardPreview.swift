//
//  DisplayCardPreview.swift
//  Peakmon
//
//  Lightweight Popover layout preview and drag target, styled
//  dynamically via PeakmonTheme.
//

import PeakmonUI
import SwiftUI

struct DisplayCardPreview: View {
    @Environment(\.peakmonTheme) private var theme
    @Binding var order: [CardTintSlot]
    let visibility: [CardTintSlot: Bool]
    let tints: [CardTintSlot: Color]

    @State private var dropTarget: CardTintSlot?

    var body: some View {
        let outerRadius = theme.resolvedCornerRadius(12)
        VStack(alignment: .leading, spacing: 10) {
            VStack(spacing: 10) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    rowView(row)
                }
            }
            .padding(12)
            .background(
                theme.isPixelArt
                    ? AnyShapeStyle(Color.black.opacity(0.30))
                    : AnyShapeStyle(previewBackground),
                in: .rect(cornerRadius: outerRadius),
            )
            .overlay {
                RoundedRectangle(cornerRadius: outerRadius)
                    .stroke(
                        theme.isPixelArt ? Color.black.opacity(0.65) : Color.gray.opacity(0.18),
                        lineWidth: theme.isPixelArt ? 1.5 : 0.5,
                    )
            }

            Text("Drag to reorder. Metric cards stay paired; Battery and Processes remain full width.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.82), value: order)
    }

    private var previewBackground: LinearGradient {
        LinearGradient(
            colors: [Color.gray.opacity(0.10), Color.gray.opacity(0.05)],
            startPoint: .top,
            endPoint: .bottom,
        )
    }

    private var rows: [DashboardLayout.Row] {
        DashboardLayout.rows(from: order.map {
            DashboardLayout.VisibleCard(
                slot: $0,
                width: CardWidth.defaultValue(for: $0),
            )
        })
    }

    @ViewBuilder
    private func rowView(_ row: DashboardLayout.Row) -> some View {
        switch row {
        case let .single(card):
            thumbnail(for: card.slot)
                .frame(maxWidth: .infinity)
        case let .pair(lhs, rhs):
            HStack(spacing: 10) {
                thumbnail(for: lhs.slot)
                    .frame(maxWidth: .infinity)
                thumbnail(for: rhs.slot)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func thumbnail(for slot: CardTintSlot) -> some View {
        let isVisible = visibility[slot] ?? true
        let tint = tints[slot] ?? .accentColor

        return DisplayCardThumbnail(
            slot: slot,
            tint: tint,
            isVisible: isVisible,
            isDropTarget: dropTarget == slot,
        )
        .draggable(slot) {
            DisplayCardThumbnail(
                slot: slot,
                tint: tint,
                isVisible: isVisible,
                isDropTarget: false,
            )
            .frame(width: 180)
        }
        .dropDestination(for: CardTintSlot.self) { dropped, _ in
            dropTarget = nil
            guard let source = dropped.first,
                  source != slot,
                  CardWidth.defaultValue(for: source) == CardWidth.defaultValue(for: slot) else {
                return false
            }
            move(source: source, near: slot)
            return true
        } isTargeted: { targeted in
            if targeted {
                dropTarget = slot
            } else if dropTarget == slot {
                dropTarget = nil
            }
        }
    }

    private func move(source: CardTintSlot, near target: CardTintSlot) {
        guard let fromIndex = order.firstIndex(of: source),
              let toIndex = order.firstIndex(of: target),
              fromIndex != toIndex else { return }

        var next = order
        next.remove(at: fromIndex)
        guard let adjustedTarget = next.firstIndex(of: target) else { return }
        let insertion = fromIndex < toIndex ? adjustedTarget + 1 : adjustedTarget
        next.insert(source, at: min(insertion, next.endIndex))
        order = next
    }
}

private struct DisplayCardThumbnail: View {
    @Environment(\.peakmonTheme) private var theme
    let slot: CardTintSlot
    let tint: Color
    let isVisible: Bool
    let isDropTarget: Bool

    var body: some View {
        let radius = theme.resolvedCornerRadius(8)
        let role = PeakmonCardRole.infer(systemImage: slot.systemImage, title: slot.title)

        return HStack(spacing: 10) {
            PeakmonIconBadge(
                systemImage: slot.systemImage,
                tint: isVisible ? tint : .gray,
                boxSize: 26,
                glyphSize: 13,
                role: role,
            )

            VStack(alignment: .leading, spacing: 2) {
                Text(LocalizedStringKey(slot.title))
                    .font(theme.isPixelArt
                          ? .peakmonPixel(size: 10.5)
                          : .system(size: 13, weight: .semibold))
                    .lineLimit(1)
                if !isVisible {
                    Text("Hidden")
                        .font(theme.isPixelArt ? .peakmonPixel(size: 8.5) : .system(size: 10, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 0)

            Image(systemName: "line.3.horizontal")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            (theme.isPixelArt ? Color.black.opacity(0.42) : Color(nsColor: .controlBackgroundColor))
                .opacity(isVisible ? 1 : 0.55),
            in: .rect(cornerRadius: radius),
        )
        .overlay {
            RoundedRectangle(cornerRadius: radius)
                .stroke(
                    isDropTarget ? tint : Color.gray.opacity(theme.isPixelArt ? 0.32 : 0.16),
                    lineWidth: isDropTarget ? 1.8 : (theme.isPixelArt ? 1.2 : 0.5),
                )
        }
        .opacity(isVisible ? 1 : 0.85)
        .contentShape(.rect)
    }
}
