//
//  SettingsSurface.swift
//  Peakmon
//
//  Detail surface for `MainWindowTab.settings`, adapting its header
//  icon badge and sub-switcher geometry to PeakmonTheme.
//

import PeakmonUI
import SwiftUI

struct SettingsSurface: View {
    @Binding var selection: SettingsCategory
    @Environment(\.peakmonTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme

    @Namespace private var subPillNamespace

    var body: some View {
        VStack(spacing: 0) {
            settingsHeader

            Divider()
                .opacity(0.5)

            pageContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var settingsHeader: some View {
        HStack(spacing: 12) {
            PeakmonIconBadge(
                systemImage: selection.systemImage,
                tint: selection.tint,
                boxSize: 30,
                glyphSize: 14,
            )

            VStack(alignment: .leading, spacing: 2) {
                Text(LocalizedStringKey(selection.title))
                    .font(theme.isPixelArt
                          ? .system(size: 14, weight: .bold, design: .monospaced)
                          : .headline)
                    .textCase(theme == .metro ? .lowercase : nil)
                Text(LocalizedStringKey(selection.subtitle))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 20)

            subPill
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .frame(maxWidth: 1120)
        .frame(maxWidth: .infinity)
    }

    private var subPill: some View {
        let radius = theme.resolvedCornerRadius(99)
        return HStack(spacing: 4) {
            ForEach(SettingsCategory.allCases) { category in
                subPillButton(category, radius: radius)
            }
        }
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(.quaternary.opacity(0.5)),
        )
        .overlay {
            if theme.usesSharpGeometry {
                Rectangle()
                    .strokeBorder(Color.primary.opacity(0.16), lineWidth: 1)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Settings section")
    }

    @ViewBuilder
    private func subPillButton(_ category: SettingsCategory, radius: CGFloat) -> some View {
        let isSelected = selection == category
        let accent = theme == .liquidGlass ? category.tint : theme.primaryAccent(for: colorScheme)

        Button {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                selection = category
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: category.systemImage)
                    .font(.system(size: 11, weight: .medium))
                Text(LocalizedStringKey(category.title))
                    .font(theme.isPixelArt
                          ? .system(size: 11.5, weight: .bold, design: .monospaced)
                          : .system(size: 12, weight: .medium))
                    .textCase(theme == .metro ? .lowercase : nil)
            }
            .foregroundStyle(isSelected ? Color.primary : Color.secondary)
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(accent.opacity(0.18))
                        .matchedGeometryEffect(id: "subpill", in: subPillNamespace)
                        .overlay {
                            RoundedRectangle(cornerRadius: radius, style: .continuous)
                                .stroke(accent.opacity(theme == .liquidGlass ? 0.18 : 0.65), lineWidth: theme == .liquidGlass ? 0.5 : 1.5)
                        }
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(LocalizedStringKey(category.title)))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    @ViewBuilder
    private var pageContent: some View {
        Group {
            switch selection {
            case .general: GeneralPage()
            case .display: DisplayPage()
            }
        }
        .transition(.opacity.combined(with: .move(edge: .trailing)))
        .id(selection)
    }
}
