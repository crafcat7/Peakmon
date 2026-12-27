//
//  MetricCardView.swift
//  PeakmonUI
//
//  Unified card surface used by the Menu Bar Popover across all 5 themes,
//  including full-bleed Windows 8 / Windows Phone Metro Live Tiles.
//

import SwiftUI

public struct MetricCardView<Content: View, Accessory: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.peakmonTheme) private var theme

    private let title: String
    private let systemImage: String
    private let tint: Color
    private let minimumHeight: CGFloat
    private let accessory: Accessory
    private let content: Content

    public init(
        title: String,
        systemImage: String,
        tint: Color = .accentColor,
        minimumHeight: CGFloat = 160,
        @ViewBuilder accessory: () -> Accessory,
        @ViewBuilder content: () -> Content,
    ) {
        self.title = title
        self.systemImage = systemImage
        self.tint = tint
        self.minimumHeight = minimumHeight
        self.accessory = accessory()
        self.content = content()
    }
}

extension MetricCardView where Accessory == EmptyView {
    public init(
        title: String,
        systemImage: String,
        tint: Color = .accentColor,
        minimumHeight: CGFloat = 160,
        @ViewBuilder content: () -> Content,
    ) {
        self.init(
            title: title,
            systemImage: systemImage,
            tint: tint,
            minimumHeight: minimumHeight,
            accessory: { EmptyView() },
            content: content,
        )
    }
}

extension MetricCardView {
    private var inferredRole: PeakmonCardRole {
        PeakmonCardRole.infer(systemImage: systemImage, title: title)
    }

    public var body: some View {
        let role = inferredRole
        let hPad: CGFloat = switch theme {
        case .terraria: 16
        case .minecraft, .isaac: 14
        case .liquidGlass, .metro: 13
        }
        return VStack(alignment: .leading, spacing: theme.isPixelArt ? 8 : 9) {
            headerRow(role: role)
            content
        }
        .padding(.horizontal, hPad)
        .padding(.top, theme == .terraria ? 9 : (theme.isPixelArt ? 8 : 11))
        .padding(.bottom, theme == .terraria ? 11 : (theme.isPixelArt ? 10 : 11))
        .frame(minHeight: minimumHeight)
        .peakmonGlassSurface(
            tint: tint,
            cornerRadius: 10,
            tintOpacity: DashboardCardMetrics.cardTintOpacity,
            showsMaterialHeader: true,
            role: role,
        )
        .environment(\.peakmonCardRole, role)
        .peakmonSurfaceStroke(cardStroke, cornerRadius: 10, lineWidth: 0.5)
        .peakmonSurfaceClip(cornerRadius: 10)
    }

    @ViewBuilder
    private func headerRow(role: PeakmonCardRole) -> some View {
        switch theme {
        case .liquidGlass:
            HStack(spacing: 8) {
                Image(systemName: systemImage)
                    .foregroundStyle(tint)
                    .imageScale(.medium)
                Text(LocalizedStringKey(title))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(role == .processes ? .primary : .secondary)
                Spacer()
                accessory
            }

        case .minecraft:
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    PeakmonIconBadge(systemImage: systemImage, tint: tint, boxSize: 15, glyphSize: 9, role: role)
                    Text(LocalizedStringKey(title))
                        .font(.peakmonPixel(size: 10.5))
                        .textCase(.uppercase)
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.95), radius: 0, x: 1.5, y: 1.5)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(role.minecraftBodyColor(isDark: true))
                .overlay {
                    ZStack {
                        Rectangle().strokeBorder(Color.black.opacity(0.9), lineWidth: 1.5)
                        Rectangle().inset(by: 1.5).strokeBorder(Color.white.opacity(0.24), lineWidth: 1)
                    }
                }

                Spacer(minLength: 4)

                accessory
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.black.opacity(0.54))
            }

        case .terraria:
            HStack(spacing: 7) {
                PeakmonIconBadge(systemImage: systemImage, tint: tint, boxSize: 15, glyphSize: 9, role: role)
                Text(LocalizedStringKey(title))
                    .peakmonCardTitle()
                Spacer(minLength: 4)
                accessory
            }

        case .isaac:
            HStack(spacing: 7) {
                IsaacParchmentTag(title: title, systemImage: systemImage, tint: tint)
                PeakmonIconBadge(systemImage: systemImage, tint: tint, boxSize: 15, glyphSize: 9, role: role)
                Spacer(minLength: 4)
                accessory
            }

        case .metro:
            HStack(spacing: 8) {
                PeakmonIconBadge(systemImage: systemImage, tint: tint, boxSize: 17, glyphSize: 10, role: role)
                Text(LocalizedStringKey(title))
                    .font(.system(size: 13.5, weight: .semibold, design: .default))
                    .textCase(.lowercase)
                    .foregroundStyle(Color.white)
                Spacer()
                accessory
                    .foregroundStyle(Color.white)
            }
        }
    }

    private var cardStroke: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.14)
            : Color.black.opacity(0.08)
    }
}

public struct MetricStatLabel: View {
    @Environment(\.peakmonTheme) private var theme
    @Environment(\.peakmonMetroIsLiveTile) private var metroIsLiveTile

    private let label: String
    private let value: String
    private let tint: Color

    public init(label: String, value: String, tint: Color = .primary) {
        self.label = label
        self.value = value
        self.tint = tint
    }

    public var body: some View {
        let onLiveTile = theme == .metro && metroIsLiveTile
        VStack(alignment: .leading, spacing: 2) {
            Text(LocalizedStringKey(label))
                .font(theme.isPixelArt ? .peakmonPixel(size: 9.0) : .caption2)
                .foregroundStyle(onLiveTile ? Color.white.opacity(0.76) : .secondary)
                .textCase(theme == .metro ? .lowercase : .uppercase)
                .lineLimit(1)
            Text(value)
                .font(valueFont)
                .foregroundStyle(onLiveTile ? Color.white : tint)
                .shadow(color: theme.isPixelArt ? .black.opacity(0.9) : .clear, radius: 0, x: 1, y: 1)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .truncationMode(.tail)
                .frame(minHeight: 16, alignment: .leading)
        }
    }

    private var valueFont: Font {
        switch theme {
        case .liquidGlass:
            .callout.monospacedDigit().weight(.medium)
        case .minecraft, .terraria, .isaac:
            .peakmonPixel(size: 11.0)
        case .metro:
            .system(size: 13.5, weight: .light, design: .default).monospacedDigit()
        }
    }
}
