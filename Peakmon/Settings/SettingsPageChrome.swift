//
//  SettingsPageChrome.swift
//  Peakmon
//
//  Reusable building blocks for the Settings detail views, styled
//  dynamically via PeakmonTheme and PeakmonStylizedControls.
//

import PeakmonUI
import SwiftUI

// MARK: - Page

struct SettingsPage<Content: View>: View {
    let content: Content

    init(
        @ViewBuilder content: () -> Content,
    ) {
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                content
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 18)
            .frame(maxWidth: 1120, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .top)
        }
    }
}

struct SettingsOverviewRow<Primary: View, Secondary: View, Tertiary: View>: View {
    let primary: Primary
    let secondary: Secondary
    let tertiary: Tertiary

    init(
        @ViewBuilder primary: () -> Primary,
        @ViewBuilder secondary: () -> Secondary,
        @ViewBuilder tertiary: () -> Tertiary,
    ) {
        self.primary = primary()
        self.secondary = secondary()
        self.tertiary = tertiary()
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 16) {
                primary
                    .frame(minWidth: 300, maxWidth: .infinity, alignment: .top)
                secondary
                    .frame(minWidth: 300, maxWidth: .infinity, alignment: .top)
                tertiary
                    .frame(minWidth: 260, maxWidth: .infinity, alignment: .top)
            }

            VStack(spacing: 16) {
                primary
                secondary
                tertiary
            }
        }
    }
}

// MARK: - Responsive groups

struct SettingsAdaptiveGrid<Content: View>: View {
    let minimumColumnWidth: CGFloat
    let content: Content

    init(
        minimumColumnWidth: CGFloat = 340,
        @ViewBuilder content: () -> Content,
    ) {
        self.minimumColumnWidth = minimumColumnWidth
        self.content = content()
    }

    var body: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: minimumColumnWidth), spacing: 16, alignment: .top)],
            alignment: .leading,
            spacing: 16,
        ) {
            content
        }
    }
}

struct SettingsCardTile<Content: View>: View {
    @Environment(\.peakmonTheme) private var theme

    let title: String
    let systemImage: String
    let tint: Color
    @Binding var isOn: Bool
    let content: Content

    init(
        title: String,
        systemImage: String,
        tint: Color,
        isOn: Binding<Bool>,
        @ViewBuilder content: () -> Content,
    ) {
        self.title = title
        self.systemImage = systemImage
        self.tint = tint
        _isOn = isOn
        self.content = content()
    }

    private var role: PeakmonCardRole {
        PeakmonCardRole.infer(systemImage: systemImage, title: title)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 9) {
                if theme == .isaac {
                    IsaacParchmentTag(title: title, systemImage: systemImage, tint: tint)
                } else {
                    PeakmonIconBadge(
                        systemImage: systemImage,
                        tint: tint,
                        boxSize: 22,
                        glyphSize: 11,
                        role: role,
                    )

                    Text(LocalizedStringKey(title))
                        .font(theme.isPixelArt
                              ? .peakmonPixel(size: 11)
                              : .subheadline.weight(.semibold))
                        .textCase(theme == .metro ? .lowercase : nil)
                        .shadow(color: theme.isPixelArt ? .black.opacity(0.9) : .clear, radius: 0, x: 1, y: 1)
                }

                Spacer()

                Toggle("Show \(title)", isOn: $isOn)
                    .labelsHidden()
                    .peakmonSwitch()
            }

            PeakmonDivider()

            content
        }
        .padding(15)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .peakmonGlassSurface(
            tint: tint,
            cornerRadius: 10,
            tintOpacity: isOn ? 0.09 : 0.04,
            role: role,
        )
        .environment(\.peakmonCardRole, role)
        .peakmonSurfaceStroke(
            isOn ? tint.opacity(0.18) : Color.gray.opacity(0.14),
            cornerRadius: 10,
            lineWidth: 0.5,
        )
        .peakmonSurfaceClip(cornerRadius: 10)
        .opacity(isOn ? 1 : 0.72)
        .animation(.easeOut(duration: 0.18), value: isOn)
    }
}

// MARK: - Section

struct SettingsSection<Content: View>: View {
    @Environment(\.peakmonTheme) private var theme

    let title: String
    let footer: String?
    let systemImage: String?
    let iconTint: Color?
    let content: Content

    init(
        _ title: String,
        systemImage: String? = nil,
        iconTint: Color? = nil,
        footer: String? = nil,
        @ViewBuilder content: () -> Content,
    ) {
        self.title = title
        self.footer = footer
        self.systemImage = systemImage
        self.iconTint = iconTint
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                if theme == .isaac {
                    IsaacParchmentTag(
                        title: title,
                        systemImage: systemImage ?? "gearshape.fill",
                        tint: iconTint ?? .red,
                    )
                } else {
                    if let systemImage {
                        PeakmonIconBadge(
                            systemImage: systemImage,
                            tint: iconTint ?? .secondary,
                            boxSize: 20,
                            glyphSize: 11,
                        )
                    }
                    Text(LocalizedStringKey(title))
                        .font(theme.isPixelArt
                              ? .peakmonPixel(size: 11)
                              : (theme == .metro ? .system(size: 14, weight: .semibold) : .caption.weight(.semibold)))
                        .shadow(color: theme.isPixelArt ? .black.opacity(0.9) : .clear, radius: 0, x: 1, y: 1)
                        .textCase(theme == .metro ? .lowercase : nil)
                }

                Spacer()
            }
            .padding(.horizontal, theme == .terraria || theme == .isaac ? 20 : 16)
            .padding(.top, theme == .terraria || theme == .isaac ? 14 : 12)
            .padding(.bottom, 12)

            PeakmonDivider()
                .padding(.horizontal, theme == .liquidGlass ? 0 : 16)

            content
                .padding(.horizontal, theme == .terraria || theme == .isaac ? 20 : 16)
                .padding(.vertical, theme == .terraria || theme == .isaac ? 18 : 16)
                .frame(maxWidth: .infinity, alignment: .leading)

            if let footer {
                Text(LocalizedStringKey(footer))
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, theme == .terraria || theme == .isaac ? 20 : 16)
                    .padding(.bottom, 14)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .peakmonGlassSurface(
            tint: iconTint,
            cornerRadius: 11,
            tintOpacity: 0.08,
        )
        .peakmonSurfaceStroke(
            (iconTint ?? .gray).opacity(0.16),
            cornerRadius: 11,
            lineWidth: 0.5,
        )
        .peakmonSurfaceClip(cornerRadius: 11)
    }
}

// MARK: - Coming soon badge

struct ComingSoonBadge: View {
    @Environment(\.peakmonTheme) private var theme

    var body: some View {
        Text("Coming soon")
            .font(theme.isPixelArt ? .peakmonPixel(size: 9) : .caption2.weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                Color.gray.opacity(0.18),
                in: .rect(cornerRadius: theme.resolvedCornerRadius(99)),
            )
    }
}
