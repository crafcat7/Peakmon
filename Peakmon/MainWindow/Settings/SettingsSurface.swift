//
//  SettingsSurface.swift
//  Peakmon
//
//  Detail surface for `MainWindowTab.settings`, adapting its header
//  icon badge and sub-switcher geometry to all 5 PeakmonThemes.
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

            PeakmonDivider()
                .padding(.horizontal, theme == .liquidGlass ? 0 : 24)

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
                          ? .peakmonPixel(size: 14)
                          : (theme == .metro ? .system(size: 20, weight: .light) : .headline))
                    .textCase(theme == .metro ? .lowercase : nil)
                    .shadow(color: theme.isPixelArt ? .black.opacity(0.9) : .clear, radius: 0, x: 1.5, y: 1.5)
                Text(LocalizedStringKey(selection.subtitle))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 20)

            subSwitcher
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .frame(maxWidth: 1120)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var subSwitcher: some View {
        switch theme {
        case .liquidGlass:
            HStack(spacing: 4) {
                ForEach(SettingsCategory.allCases) { category in
                    glassSubPillButton(category)
                }
            }
            .padding(4)
            .background(
                RoundedRectangle(cornerRadius: 99, style: .continuous)
                    .fill(.quaternary.opacity(0.5)),
            )

        case .metro:
            HStack(spacing: 18) {
                ForEach(SettingsCategory.allCases) { category in
                    let active = selection == category
                    Button {
                        withAnimation(.easeOut(duration: 0.15)) {
                            selection = category
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(LocalizedStringKey(category.title))
                                .font(.system(size: 16, weight: active ? .semibold : .light))
                                .textCase(.lowercase)
                                .foregroundStyle(active ? Color.white : Color.white.opacity(0.42))
                            Rectangle()
                                .fill(active ? (Color(hex: "#0078D7") ?? .blue) : Color.clear)
                                .frame(height: 2.5)
                        }
                        .fixedSize()
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }

        case .minecraft, .terraria, .isaac:
            PeakmonSegmentedPicker(
                selection: $selection,
                options: SettingsCategory.allCases.map { .init($0.title, value: $0) },
            )
        }
    }

    @ViewBuilder
    private func glassSubPillButton(_ category: SettingsCategory) -> some View {
        let isSelected = selection == category
        let accent = category.tint

        Button {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                selection = category
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: category.systemImage)
                    .font(.system(size: 11, weight: .medium))
                Text(LocalizedStringKey(category.title))
                    .font(.system(size: 12, weight: .medium))
            }
            .foregroundStyle(isSelected ? Color.primary : Color.secondary)
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 99, style: .continuous)
                        .fill(accent.opacity(0.18))
                        .matchedGeometryEffect(id: "subpill", in: subPillNamespace)
                        .overlay {
                            RoundedRectangle(cornerRadius: 99, style: .continuous)
                                .stroke(accent.opacity(0.18), lineWidth: 0.5)
                        }
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 99, style: .continuous))
        }
        .buttonStyle(.plain)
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
