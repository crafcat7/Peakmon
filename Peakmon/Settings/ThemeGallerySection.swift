//
//  ThemeGallerySection.swift
//  Peakmon
//
//  Interactive 5-theme gallery for Settings → Display. Renders live
//  miniature specimens using each theme's real surface renderer, gauge
//  bar, and typography across Liquid Glass, Minecraft, Terraria,
//  Binding of Isaac, and Microsoft Metro.
//

import PeakmonUI
import SwiftUI

struct ThemeGallerySection: View {
    @AppStorage(PeakmonTheme.storageKey) private var themeRawValue = PeakmonTheme.default.rawValue
    @AppStorage(PeakmonTheme.useThemePaletteKey) private var useThemePalette = true
    @Environment(\.colorScheme) private var colorScheme

    private var selectedTheme: PeakmonTheme {
        PeakmonTheme(rawValue: themeRawValue) ?? .default
    }

    var body: some View {
        SettingsSection(
            "Visual Theme",
            systemImage: "paintbrush.pointed.fill",
            iconTint: selectedTheme.primaryAccent(for: colorScheme),
        ) {
            VStack(alignment: .leading, spacing: 14) {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 220), spacing: 12, alignment: .top)],
                    alignment: .leading,
                    spacing: 12,
                ) {
                    ForEach(PeakmonTheme.allCases) { candidate in
                        ThemeSpecimenCard(
                            candidate: candidate,
                            isSelected: candidate == selectedTheme,
                            onSelect: {
                                withAnimation(.easeOut(duration: 0.2)) {
                                    themeRawValue = candidate.rawValue
                                }
                            },
                        )
                    }
                }

                PeakmonDivider()

                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Use theme color palette")
                            .font(.callout.weight(.medium))
                        Text("Automatically apply each theme's curated metric colors across cards and menu bar charts.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer(minLength: 12)

                    Toggle("", isOn: $useThemePalette)
                        .labelsHidden()
                        .peakmonSwitch()
                        .disabled(selectedTheme == .liquidGlass)
                        .opacity(selectedTheme == .liquidGlass ? 0.45 : 1.0)
                }
            }
        }
    }
}

private struct ThemeSpecimenCard: View {
    let candidate: PeakmonTheme
    let isSelected: Bool
    let onSelect: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    private var accent: Color {
        candidate.primaryAccent(for: colorScheme)
    }

    var body: some View {
        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 10) {
                specimenStage
                    .frame(height: 88)
                    .frame(maxWidth: .infinity)
                    .clipped()
                    .allowsHitTesting(false)

                HStack(spacing: 6) {
                    Image(systemName: candidate.systemImage)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(accent)

                    Text(LocalizedStringKey(candidate.titleKey))
                        .font(candidate.isPixelArt
                              ? .peakmonPixel(size: 11)
                              : .subheadline.weight(.semibold))
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    if isSelected {
                        Image(systemName: candidate.usesSharpGeometry ? "checkmark.square.fill" : "checkmark.circle.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(accent)
                    }
                }

                HStack(spacing: 6) {
                    Text(LocalizedStringKey(candidate.badgeKey))
                        .font(candidate.isPixelArt
                              ? .peakmonPixel(size: 8.5)
                              : .system(size: 9.5, weight: .bold))
                        .tracking(0.45)
                        .foregroundStyle(accent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            accent.opacity(0.14),
                            in: .rect(cornerRadius: candidate == .liquidGlass ? 99 : 0),
                        )

                    Spacer(minLength: 4)

                    HStack(spacing: 4) {
                        ForEach(Array(candidate.previewSwatches.enumerated()), id: \.offset) { _, swatch in
                            Group {
                                switch candidate {
                                case .liquidGlass:
                                    Circle().fill(swatch).frame(width: 7, height: 7)
                                case .minecraft:
                                    Rectangle().fill(swatch).frame(width: 7, height: 7)
                                        .overlay { Rectangle().stroke(Color.black.opacity(0.5), lineWidth: 0.8) }
                                case .terraria:
                                    Rectangle().fill(swatch).frame(width: 6, height: 6)
                                        .rotationEffect(.degrees(45))
                                case .isaac:
                                    Circle().fill(swatch).frame(width: 7, height: 7)
                                        .overlay { Circle().stroke(Color.black.opacity(0.85), lineWidth: 1.2) }
                                case .metro:
                                    Rectangle().fill(swatch).frame(width: 7, height: 7)
                                }
                            }
                        }
                    }
                }

                Text(LocalizedStringKey(candidate.subtitleKey))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 30, alignment: .topLeading)
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .environment(\.peakmonTheme, candidate)
            .peakmonGlassSurface(
                tint: isSelected ? accent : nil,
                cornerRadius: 11,
                tintOpacity: isSelected ? 0.13 : 0.05,
            )
            .overlay {
                selectionBorder
                    .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(LocalizedStringKey(candidate.titleKey)))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    @ViewBuilder
    private var selectionBorder: some View {
        if isSelected {
            switch candidate {
            case .liquidGlass:
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(accent, lineWidth: 1.8)
            case .isaac:
                IsaacChippedSlabShape(seed: 997)
                    .stroke(accent, lineWidth: 2.2)
            case .minecraft, .terraria:
                VoxelNotchedRectShape(notch: 4)
                    .stroke(accent, lineWidth: 2.2)
            case .metro:
                Rectangle()
                    .strokeBorder(accent, lineWidth: 2.2)
            }
        } else if candidate == .liquidGlass {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(Color.gray.opacity(0.18), lineWidth: 0.5)
        }
    }

    private var specimenStage: some View {
        let primarySwatch = candidate.previewSwatches[0]
        let secondarySwatch = candidate.previewSwatches[1]

        return ZStack {
            if candidate == .liquidGlass {
                LinearGradient(
                    colors: [
                        Color(red: 0.11, green: 0.19, blue: 0.38),
                        Color(red: 0.25, green: 0.14, blue: 0.42),
                        Color(red: 0.09, green: 0.27, blue: 0.34),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing,
                )
            } else {
                PeakmonThemeBackdropView(theme: candidate)
            }

            HStack(spacing: 8) {
                specimenMiniCard(
                    title: "CPU",
                    value: "42.8%",
                    systemImage: "cpu",
                    swatch: primarySwatch,
                    fraction: 0.64,
                    role: .cpu,
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                specimenMiniCard(
                    title: "MEM",
                    value: "24 GB",
                    systemImage: "memorychip",
                    swatch: secondarySwatch,
                    fraction: 0.48,
                    role: .memory,
                )
                .frame(width: 84, alignment: .topLeading)
                .frame(maxHeight: .infinity, alignment: .topLeading)
            }
            .padding(8)
            .environment(\.peakmonTheme, candidate)
            .environment(\.colorScheme, .dark)
        }
        .clipShape(.rect(cornerRadius: candidate == .liquidGlass ? 8 : 0, style: .continuous))
        .overlay {
            if candidate != .liquidGlass {
                Rectangle()
                    .strokeBorder(Color.black.opacity(0.45), lineWidth: 1)
            } else {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8)
            }
        }
    }

    @ViewBuilder
    private func specimenMiniCard(
        title: String,
        value: String,
        systemImage: String,
        swatch: Color,
        fraction: Double,
        role: PeakmonCardRole,
    ) -> some View {
        let inner = VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                PeakmonIconBadge(
                    systemImage: systemImage,
                    tint: swatch,
                    boxSize: 13,
                    glyphSize: 7.5,
                    role: role,
                )
                Text(title)
                    .peakmonCardTitle()
                    .lineLimit(1)
            }
            Text(value)
                .peakmonHeroNumber(size: title == "CPU" ? 15 : 14)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            ProportionalBarView(
                fraction: fraction,
                color: swatch,
                height: 4.5,
                showsOrnateCrest: false,
            )
        }
        .padding(7)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

        if candidate == .liquidGlass {
            inner
                .background(
                    LinearGradient(
                        colors: [Color.white.opacity(0.20), swatch.opacity(0.16)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing,
                    ),
                    in: .rect(cornerRadius: 8, style: .continuous),
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.30), lineWidth: 0.8)
                }
        } else {
            inner
                .peakmonGlassSurface(
                    tint: swatch,
                    cornerRadius: 8,
                    tintOpacity: 0.12,
                    showsMaterialHeader: candidate == .metro,
                    role: role,
                )
        }
    }
}
