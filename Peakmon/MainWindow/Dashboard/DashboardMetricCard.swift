//
//  DashboardMetricCard.swift
//  Peakmon
//
//  Shared 3-slot chrome for every dashboard metric card: header,
//  headline, detail (flexes), footer — supporting Liquid Glass,
//  Minecraft block plaques, Terraria ruby-filigree RPG bars,
//  Binding of Isaac torn parchment scraps + item pedestal sprites,
//  and Microsoft Metro Live Tiles!
//

import PeakmonUI
import SwiftUI

let dashboardRateSparklineSampleLimit = 60
let dashboardCardMinHeight: CGFloat = 300
let dashboardPerCoreChartHeight: CGFloat = 46
let dashboardRateCardMinHeight: CGFloat = 220

let dashboardSummarySpacing: CGFloat = 6
let dashboardHeadlineUnitSpacing: CGFloat = 5
let dashboardHeadlineNumberSize: CGFloat = 42
let dashboardRateHeadlineNumberSize: CGFloat = 38
let dashboardMetricBarTopPadding: CGFloat = 2
let dashboardDetailTopPadding: CGFloat = 9
let dashboardCardBottomPadding: CGFloat = 20
let dashboardCardFooterContentHeight: CGFloat = 34
let dashboardCardFooterSpacing: CGFloat = 8
let dashboardCardFooterBlockHeight: CGFloat = 43

enum DashboardCardSizeClass: Sendable {
    case hero
    case regular
    case compact
}

private struct DashboardCardSizeClassKey: EnvironmentKey {
    static let defaultValue: DashboardCardSizeClass = .regular
}

private struct DashboardCardTargetHeightKey: EnvironmentKey {
    static let defaultValue: CGFloat? = nil
}

extension EnvironmentValues {
    var dashboardCardTargetHeight: CGFloat? {
        get { self[DashboardCardTargetHeightKey.self] }
        set { self[DashboardCardTargetHeightKey.self] = newValue }
    }

    var dashboardCardSizeClass: DashboardCardSizeClass {
        get { self[DashboardCardSizeClassKey.self] }
        set { self[DashboardCardSizeClassKey.self] = newValue }
    }
}

struct DashboardSectionLabel: View {
    @Environment(\.peakmonTheme) private var theme
    let title: String

    var body: some View {
        Text(LocalizedStringKey(title))
            .font(theme.isPixelArt
                  ? .peakmonPixel(size: 9.5)
                  : .system(size: 10, weight: theme == .metro ? .semibold : .bold))
            .tracking(theme == .metro ? 0.25 : 0.5)
            .foregroundStyle(sectionColor)
            .shadow(color: theme.isPixelArt ? .black.opacity(0.85) : .clear, radius: 0, x: 1, y: 1)
            .textCase(theme == .metro ? .lowercase : .uppercase)
    }

    private var sectionColor: Color {
        switch theme {
        case .terraria:
            Color(red: 0.96, green: 0.80, blue: 0.42)
        case .minecraft:
            Color(red: 0.82, green: 0.80, blue: 0.76)
        case .isaac:
            Color(red: 0.86, green: 0.78, blue: 0.65)
        case .liquidGlass, .metro:
            Color.secondary
        }
    }
}

struct DashboardMetricCard<Headline: View, Detail: View, Footer: View>: View {
    let title: String
    let systemImage: String
    let tint: Color
    let minHeight: CGFloat
    let showsFooter: Bool
    let showsFooterDivider: Bool
    let isEmphasized: Bool
    let hudMeterFraction: Double?

    @Environment(\.dashboardCardTargetHeight) private var targetHeight
    @Environment(\.dashboardCardSizeClass) private var sizeClass
    @Environment(\.peakmonTheme) private var theme

    @ViewBuilder var headline: () -> Headline
    @ViewBuilder var detail: () -> Detail
    @ViewBuilder var footer: () -> Footer

    init(
        title: String,
        systemImage: String,
        tint: Color,
        minHeight: CGFloat = dashboardCardMinHeight,
        showsFooter: Bool? = nil,
        showsFooterDivider: Bool = true,
        isEmphasized: Bool = false,
        hudMeterFraction: Double? = nil,
        @ViewBuilder headline: @escaping () -> Headline,
        @ViewBuilder detail: @escaping () -> Detail = { EmptyView() },
        @ViewBuilder footer: @escaping () -> Footer = { EmptyView() },
    ) {
        self.title = title
        self.systemImage = systemImage
        self.tint = tint
        self.minHeight = minHeight
        self.showsFooter = showsFooter ?? (Footer.self != EmptyView.self)
        self.showsFooterDivider = showsFooterDivider
        self.isEmphasized = isEmphasized
        self.hudMeterFraction = hudMeterFraction
        self.headline = headline
        self.detail = detail
        self.footer = footer
    }

    private var inferredRole: PeakmonCardRole {
        PeakmonCardRole.infer(systemImage: systemImage, title: title)
    }

    var body: some View {
        let role = inferredRole
        return ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: headerBodySpacing) {
                header(role: role)

                headline()

                detail()

                Spacer(minLength: 0)
            }
            .padding(.top, effectiveTopPadding)
            .padding(.horizontal, effectiveHorizontalPadding)
            .padding(.bottom, contentBottomPadding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            footerBlock
                .padding(.horizontal, effectiveHorizontalPadding)
                .offset(y: footerTopOffset)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: resolvedHeight, alignment: .top)
        .peakmonGlassSurface(
            tint: isEmphasized ? tint : nil,
            showsMaterialHeader: true,
            role: role,
        )
        .environment(\.peakmonCardRole, role)
        .peakmonSurfaceStroke(
            isEmphasized ? tint.opacity(0.24) : Color.gray.opacity(0.18),
            cornerRadius: 14,
            lineWidth: 0.5,
        )
        .peakmonSurfaceClip(cornerRadius: 14)
    }

    private var headerBodySpacing: CGFloat {
        switch theme {
        case .minecraft: 13
        case .isaac: 11
        case .terraria: 10
        case .liquidGlass, .metro: 8
        }
    }

    private var effectiveTopPadding: CGFloat {
        switch theme {
        case .minecraft: 9
        case .isaac: 10
        case .terraria: 11
        case .liquidGlass, .metro: contentPadding
        }
    }

    private var hasFooter: Bool {
        showsFooter
    }

    private var resolvedHeight: CGFloat {
        targetHeight ?? minHeight
    }

    private var effectiveHorizontalPadding: CGFloat {
        theme.isPixelArt ? contentPadding + 3 : contentPadding
    }

    private var effectiveBottomInset: CGFloat {
        theme.isPixelArt ? 16 : contentPadding
    }

    private var contentBottomPadding: CGFloat {
        hasFooter
            ? effectiveBottomInset + dashboardCardFooterBlockHeight
            : effectiveBottomInset
    }

    private var footerTopOffset: CGFloat {
        resolvedHeight - effectiveBottomInset - dashboardCardFooterBlockHeight
    }

    private var contentPadding: CGFloat {
        switch sizeClass {
        case .hero: 16
        case .regular: 15
        case .compact: 13
        }
    }

    @ViewBuilder
    private func header(role: PeakmonCardRole) -> some View {
        switch theme {
        case .minecraft:
            HStack(spacing: 0) {
                HStack(spacing: 7) {
                    PeakmonIconBadge(
                        systemImage: systemImage,
                        tint: tint,
                        boxSize: 17,
                        glyphSize: 10,
                        role: role,
                    )
                    Text(LocalizedStringKey(title))
                        .peakmonCardTitle()
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(role.minecraftBodyColor(isDark: true))
                .overlay {
                    ZStack {
                        Rectangle().strokeBorder(Color.black.opacity(0.92), lineWidth: 2)
                        Rectangle().inset(by: 2).strokeBorder(Color.white.opacity(0.26), lineWidth: 1)
                    }
                }
                Spacer()
            }
            .frame(height: 29, alignment: .leading)

        case .terraria:
            let frac = min(max(hudMeterFraction ?? 0.65, 0.15), 1.0)
            HStack(spacing: 7) {
                PeakmonIconBadge(
                    systemImage: systemImage,
                    tint: tint,
                    boxSize: 18,
                    glyphSize: 10,
                    role: role,
                )

                Text(LocalizedStringKey(title))
                    .peakmonCardTitle()
                    .lineLimit(1)

                if role == .memory || role == .power {
                    HStack(spacing: 3) {
                        if role == .power {
                            PeakmonPixelSprite("tr_star_full", size: 13)
                        }
                        PeakmonPixelSprite("tr_crystal", width: 10, height: 14)
                        if role == .memory {
                            PeakmonPixelSprite("tr_crystal", width: 10, height: 14)
                        }
                    }
                } else {
                    PeakmonPixelMeterIcons(
                        fullSprite: "tr_heart_full",
                        emptySprite: "tr_heart_empty",
                        count: sizeClass == .compact ? 4 : 5,
                        fraction: frac,
                        iconWidth: 12,
                        iconHeight: 11,
                        spacing: 2,
                    )
                }

                Spacer(minLength: 4)

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 4) {
                        if role == .memory || role == .power {
                            PeakmonPixelMeterIcons(
                                fullSprite: "tr_heart_full",
                                emptySprite: "tr_heart_empty",
                                count: 5,
                                fraction: frac,
                                iconWidth: 12,
                                iconHeight: 11,
                                spacing: 2,
                            )
                            PeakmonPixelSprite("tr_potion_mana", width: 12, height: 14)
                        } else {
                            PeakmonPixelMeterIcons(
                                fullSprite: "tr_star_full",
                                emptySprite: "tr_star_empty",
                                count: sizeClass == .compact ? 4 : 5,
                                fraction: min(1.0, frac + 0.2),
                                iconWidth: 12,
                                iconHeight: 12,
                                spacing: 2,
                            )
                            PeakmonPixelSprite("tr_potion_red", width: 12, height: 14)
                        }
                    }
                    PeakmonPixelSprite(
                        (role == .memory || role == .power) ? "tr_potion_mana" : "tr_potion_red",
                        width: 12,
                        height: 14,
                    )
                }
            }

        case .isaac:
            // Torn aged-parchment scrap + iconic Isaac Item Pedestal Sprites!
            HStack(spacing: 10) {
                IsaacParchmentTag(title: title, systemImage: systemImage, tint: tint)
                isaacHeaderPedestalSprites(for: role)
                Spacer(minLength: 4)
            }
            .frame(height: 29, alignment: .leading)

        case .liquidGlass, .metro:
            HStack(spacing: 7) {
                PeakmonIconBadge(
                    systemImage: systemImage,
                    tint: tint,
                    boxSize: 20,
                    glyphSize: 10,
                    role: role,
                )

                Text(LocalizedStringKey(title))
                    .peakmonCardTitle()

                Spacer()
            }
        }
    }

    @ViewBuilder
    private func isaacHeaderPedestalSprites(for role: PeakmonCardRole) -> some View {
        switch role {
        case .cpu:
            PeakmonPixelSprite("isaac_d6", size: 25)
        case .memory:
            HStack(spacing: 3) {
                PeakmonPixelSprite("isaac_heart_red", width: 18, height: 17)
                PeakmonPixelSprite("isaac_heart_red", width: 18, height: 17)
                PeakmonPixelSprite("isaac_heart_soul", width: 18, height: 17)
            }
        case .gpu:
            PeakmonPixelSprite("isaac_brimstone", width: 23, height: 25)
        case .power, .battery:
            HStack(spacing: 6) {
                PeakmonPixelSprite("isaac_coin", width: 19, height: 17)
                PeakmonPixelSprite("isaac_battery", width: 27, height: 17)
            }
        case .network:
            HStack(spacing: 6) {
                PeakmonPixelSprite("isaac_tear", width: 18, height: 21)
                PeakmonPixelSprite("isaac_spider", width: 23, height: 18)
            }
        case .disk:
            HStack(spacing: 6) {
                PeakmonPixelSprite("isaac_chest", width: 23, height: 20)
                PeakmonPixelSprite("isaac_key", width: 23, height: 14)
            }
        case .processes, .banner, .generic:
            PeakmonPixelSprite("isaac_coin", width: 19, height: 17)
        }
    }

    @ViewBuilder
    private var footerBlock: some View {
        if hasFooter {
            VStack(alignment: .leading, spacing: dashboardCardFooterSpacing) {
                if showsFooterDivider || theme.isPixelArt {
                    if theme == .terraria {
                        Rectangle()
                            .fill(Color(red: 0.94, green: 0.75, blue: 0.30).opacity(0.32))
                            .frame(height: 1)
                    } else if theme == .isaac {
                        Rectangle()
                            .fill(Color.black.opacity(0.55))
                            .frame(height: 1.5)
                    } else if theme == .minecraft {
                        Rectangle()
                            .fill(Color.white.opacity(0.12))
                            .frame(height: 1)
                    } else {
                        Divider().opacity(0.5)
                    }
                } else {
                    Color.clear.frame(height: 1)
                }
                footer()
                    .frame(
                        maxWidth: .infinity,
                        minHeight: dashboardCardFooterContentHeight,
                        idealHeight: dashboardCardFooterContentHeight,
                        maxHeight: dashboardCardFooterContentHeight,
                        alignment: .bottom,
                    )
            }
            .frame(height: dashboardCardFooterBlockHeight, alignment: .top)
        }
    }
}

struct DashboardRateBalance {
    let title: String
    let trailing: String?
    let fraction: Double
    let primaryLabel: String
    let primaryValue: String
    let primaryColor: Color
    let secondaryLabel: String
    let secondaryValue: String
    let secondaryColor: Color
}

struct DashboardRateBalanceDetail: View {
    let balance: DashboardRateBalance

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DashboardRateBalanceBlock(balance: balance)
        }
        .frame(maxHeight: .infinity, alignment: .bottom)
    }
}

private struct DashboardRateBalanceBlock: View {
    @Environment(\.peakmonTheme) private var theme
    let balance: DashboardRateBalance

    var body: some View {
        let clamped = min(max(balance.fraction, 0), 1)
        let primaryFill: Color = switch theme {
        case .minecraft: Color(hex: "#58E84C") ?? .green
        case .isaac: Color(hex: "#58A6EC") ?? .blue
        case .liquidGlass, .terraria, .metro: balance.primaryColor
        }

        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                DashboardSectionLabel(title: balance.title)
                Spacer(minLength: 8)
                if let trailing = balance.trailing {
                    Text(trailing)
                        .font(theme.isPixelArt
                              ? .peakmonPixel(size: 10.5)
                              : .caption.monospacedDigit())
                        .foregroundStyle(theme.isPixelArt ? Color.white.opacity(0.88) : .secondary)
                        .shadow(color: theme.isPixelArt ? .black.opacity(0.85) : .clear, radius: 0, x: 1, y: 1)
                        .lineLimit(1)
                }
            }

            PeakmonMultiSegmentBarView(
                segments: [
                    .init(fraction: clamped, color: primaryFill),
                    .init(
                        fraction: theme.isPixelArt ? 0 : max(0, 1 - clamped),
                        color: balance.secondaryColor.opacity(0.45),
                    ),
                ],
                trackColor: balance.secondaryColor.opacity(0.22),
                height: 6,
                showsOrnateCrest: true,
            )

            HStack(spacing: 16) {
                MetricChipView(
                    label: balance.primaryLabel,
                    value: balance.primaryValue,
                    color: theme == .isaac ? (Color(hex: "#D83036") ?? .red) : primaryFill,
                )
                MetricChipView(
                    label: balance.secondaryLabel,
                    value: balance.secondaryValue,
                    color: theme == .isaac ? (Color(hex: "#58A6EC") ?? .blue) : balance.secondaryColor,
                )
                Spacer(minLength: 0)
            }
        }
        .frame(height: 68, alignment: .topLeading)
    }
}
