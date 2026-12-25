//
//  ThemeGallerySection.swift
//  Peakmon
//
//  Interactive 4-theme gallery for Settings → Display. Renders live
//  miniature specimens using each theme's real surface renderer, gauge
//  bar, and typography so users can compare Liquid Glass, Minecraft,
//  Terraria, and Microsoft Metro before or while switching.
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

                Divider().opacity(0.5)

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
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .controlSize(.small)
                        .disabled(selectedTheme == .liquidGlass)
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
                // Live miniature theme specimen stage
                specimenStage
                    .frame(height: 86)
                    .frame(maxWidth: .infinity)
                    .clipped()
                    .allowsHitTesting(false)

                // Title + style badge + active checkmark
                HStack(spacing: 6) {
                    Image(systemName: candidate.systemImage)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(accent)

                    Text(LocalizedStringKey(candidate.titleKey))
                        .font(candidate.isPixelArt
                              ? .system(size: 13, weight: .bold, design: .monospaced)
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
                        .font(.system(size: 9.5, weight: .bold, design: candidate.isPixelArt ? .monospaced : .default))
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
        let radius = candidate.resolvedCornerRadius(11)
        if isSelected {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(accent, lineWidth: candidate == .liquidGlass ? 1.8 : 2.0)
        } else if candidate == .liquidGlass {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(Color.gray.opacity(0.18), lineWidth: 0.5)
        }
    }

    /// Miniature dashboard preview rendered using the candidate theme's actual backdrop, card chrome, hero numeral, and progress bar.
    private var specimenStage: some View {
        let primarySwatch = candidate.previewSwatches[0]
        let secondarySwatch = candidate.previewSwatches[1]

        return ZStack {
            if candidate == .liquidGlass {
                LinearGradient(
                    colors: [
                        primarySwatch.opacity(colorScheme == .dark ? 0.22 : 0.14),
                        secondarySwatch.opacity(colorScheme == .dark ? 0.16 : 0.09),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing,
                )
            } else {
                PeakmonThemeBackdropView(theme: candidate)
            }

            HStack(spacing: 8) {
                // Mini Hero CPU Card
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 5) {
                        PeakmonIconBadge(
                            systemImage: "cpu",
                            tint: primarySwatch,
                            boxSize: 14,
                            glyphSize: 8,
                        )
                        Text("CPU")
                            .peakmonCardTitle()
                    }
                    Text("42.8%")
                        .peakmonHeroNumber(size: 16)
                        .lineLimit(1)
                    ProportionalBarView(
                        fraction: 0.64,
                        color: primarySwatch,
                        height: 5,
                    )
                }
                .padding(8)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .peakmonGlassSurface(tint: primarySwatch, cornerRadius: 8, tintOpacity: 0.12)
                .peakmonSurfaceStroke(primarySwatch.opacity(0.25), cornerRadius: 8, lineWidth: 0.5)

                // Mini Secondary Memory Card
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 5) {
                        PeakmonIconBadge(
                            systemImage: "memorychip",
                            tint: secondarySwatch,
                            boxSize: 14,
                            glyphSize: 8,
                        )
                        Text("MEM")
                            .peakmonCardTitle()
                    }
                    Text("24 GB")
                        .peakmonHeroNumber(size: 15)
                        .lineLimit(1)
                    ProportionalBarView(
                        fraction: 0.48,
                        color: secondarySwatch,
                        height: 5,
                    )
                }
                .padding(8)
                .frame(width: 82, alignment: .topLeading)
                .frame(maxHeight: .infinity, alignment: .topLeading)
                .peakmonGlassSurface(tint: secondarySwatch, cornerRadius: 8, tintOpacity: 0.12)
                .peakmonSurfaceStroke(secondarySwatch.opacity(0.25), cornerRadius: 8, lineWidth: 0.5)
            }
            .padding(8)
            .environment(\.peakmonTheme, candidate)
        }
        .clipShape(.rect(cornerRadius: candidate == .liquidGlass ? 8 : 0, style: .continuous))
        .overlay {
            if candidate != .liquidGlass {
                Rectangle()
                    .strokeBorder(Color.black.opacity(colorScheme == .dark ? 0.45 : 0.15), lineWidth: 1)
            }
        }
    }
}
