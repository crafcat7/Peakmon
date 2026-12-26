//
//  MainWindowTopBar.swift
//  Peakmon
//
//  Top navigation control of the unified main window:
//    • liquidGlass: Floating continuous Capsule pill
//    • minecraft:   Stepped Voxel 3D Stone Hotbar Tray flanked by pixel Wall Torches
//    • terraria:    Flanked by Golden Valkyrie Pixel Wings, gilded royal-sapphire tabs
//    • isaac:       Organically Chipped Basalt Stone Plaque flanked by Blue Soul Fires,
//                   with real Deckle-Torn Fibrous Parchment active tab
//    • metro:       Authentic Windows 8 / Windows Phone frameless lowercase Panorama Pivot
//

import PeakmonUI
import SwiftUI

struct MainWindowTopBar: View {
    @Binding var selection: MainWindowTab
    @Environment(\.peakmonTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(PeakmonTheme.storageKey) private var themeRawValue = PeakmonTheme.default.rawValue

    @Namespace private var pillNamespace

    var body: some View {
        switch theme {
        case .liquidGlass:
            liquidGlassBar
        case .minecraft:
            minecraftHotbar
        case .terraria:
            terrariaWingedBannerBar
        case .isaac:
            isaacBasementDoorBar
        case .metro:
            metroPivotBar
        }
    }

    // MARK: - 1. Liquid Glass

    private var liquidGlassBar: some View {
        HStack(spacing: 4) {
            ForEach(MainWindowTab.allCases) { tab in
                glassTabButton(tab)
            }
            Divider()
                .frame(height: 16)
                .padding(.horizontal, 2)
            quickThemeMenu
                .padding(.trailing, 4)
        }
        .padding(4)
        .background(
            Capsule(style: .continuous)
                .fill(.regularMaterial),
        )
        .overlay {
            Capsule(style: .continuous)
                .strokeBorder(.white.opacity(0.08), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Main navigation")
    }

    @ViewBuilder
    private func glassTabButton(_ tab: MainWindowTab) -> some View {
        let isSelected = selection == tab

        Button {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                selection = tab
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: tab.systemImage)
                    .font(.system(size: 12, weight: .semibold))
                Text(LocalizedStringKey(tab.title))
                    .font(.system(size: 13, weight: .semibold))
                updateDot(for: tab, isSelected: isSelected)
            }
            .foregroundStyle(isSelected ? Color.white : Color.primary.opacity(0.7))
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background {
                if isSelected {
                    Capsule(style: .continuous)
                        .fill(Color.accentColor)
                        .matchedGeometryEffect(id: "pill", in: pillNamespace)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(LocalizedStringKey(tab.title)))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    // MARK: - 2. Minecraft Stepped Voxel 3D Stone Hotbar Tray

    private func minecraftTabSprite(for tab: MainWindowTab) -> String {
        switch tab {
        case .dashboard: "mc_icon_compass"
        case .history: "mc_icon_chest"
        case .frameRate: "mc_icon_redstone"
        case .settings: "mc_icon_crafting"
        }
    }

    private var minecraftHotbar: some View {
        let trayStone = Color(red: 0.44, green: 0.45, blue: 0.47)
        let slotRecess = Color(red: 0.17, green: 0.17, blue: 0.19)
        let activeOakFill = Color(red: 0.32, green: 0.22, blue: 0.13)
        let grassGreen = Color(red: 0.38, green: 0.88, blue: 0.24)
        let goldText = Color(red: 1.0, green: 0.88, blue: 0.36)
        let trayShape = VoxelNotchedRectShape(notch: 3.5)

        return HStack(spacing: 10) {
            PeakmonPixelSprite("mc_torch", size: 26)
                .allowsHitTesting(false)

            HStack(spacing: 4) {
                ForEach(MainWindowTab.allCases) { tab in
                    let isSelected = selection == tab
                    Button {
                        selection = tab
                    } label: {
                        HStack(spacing: 6) {
                            PeakmonPixelSprite(minecraftTabSprite(for: tab), size: 15)
                            Text(LocalizedStringKey(tab.title))
                                .font(.peakmonPixel(size: 11))
                                .foregroundStyle(isSelected ? goldText : Color.white.opacity(0.90))
                                .shadow(color: .black.opacity(0.95), radius: 0, x: 1.5, y: 1.5)
                            updateDot(for: tab, isSelected: isSelected)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background {
                            ZStack {
                                Rectangle().fill(isSelected ? activeOakFill : slotRecess)
                                Rectangle()
                                    .strokeBorder(
                                        isSelected ? grassGreen : Color.black.opacity(0.85),
                                        lineWidth: isSelected ? 2 : 1.5,
                                    )
                                if isSelected {
                                    Rectangle()
                                        .inset(by: 2)
                                        .strokeBorder(goldText.opacity(0.75), lineWidth: 1)
                                } else {
                                    VStack(spacing: 0) {
                                        Spacer(minLength: 0)
                                        Rectangle().fill(Color.white.opacity(0.16)).frame(height: 1)
                                    }
                                }
                            }
                            .allowsHitTesting(false)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                quickThemeMenu
                    .padding(.horizontal, 3)
                    .padding(.vertical, 2)
                    .background {
                        ZStack {
                            Rectangle().fill(slotRecess)
                            Rectangle().strokeBorder(Color.black.opacity(0.85), lineWidth: 1.5)
                        }
                        .allowsHitTesting(false)
                    }
            }
            .padding(5)
            .background {
                ZStack {
                    trayShape.fill(trayStone)
                    trayShape
                        .inset(by: 2)
                        .stroke(
                            LinearGradient(
                                colors: [Color.white.opacity(0.42), Color.black.opacity(0.55)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing,
                            ),
                            lineWidth: 2,
                        )
                    trayShape.stroke(Color(red: 0.05, green: 0.05, blue: 0.06), lineWidth: 2)
                }
                .allowsHitTesting(false)
            }

            PeakmonPixelSprite("mc_torch", size: 26, flipX: true)
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Main navigation")
    }

    // MARK: - 3. Terraria Valkyrie-Winged & Ruby-Crested Royal Bar

    private var terrariaWingedBannerBar: some View {
        let gold = Color(red: 0.95, green: 0.77, blue: 0.30)
        let darkInk = Color(red: 0.06, green: 0.05, blue: 0.14)
        let inactiveFill = Color(red: 0.22, green: 0.27, blue: 0.48)
        let activeAzure = LinearGradient(
            colors: [
                Color(red: 0.22, green: 0.52, blue: 0.88),
                Color(red: 0.15, green: 0.37, blue: 0.70),
            ],
            startPoint: .top,
            endPoint: .bottom,
        )

        return HStack(spacing: 0) {
            PeakmonPixelSprite("tr_wing_left", width: 26, height: 22)
                .offset(x: 3)
                .allowsHitTesting(false)

            HStack(spacing: 3) {
                ForEach(MainWindowTab.allCases) { tab in
                    let isSelected = selection == tab
                    Button {
                        selection = tab
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: tab.systemImage)
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundStyle(isSelected ? Color.white : Color.white.opacity(0.75))
                            Text(LocalizedStringKey(tab.title))
                                .font(.peakmonPixel(size: 11))
                                .foregroundStyle(isSelected ? Color.white : Color.white.opacity(0.84))
                                .shadow(color: .black.opacity(0.85), radius: 0, x: 1.5, y: 1.5)
                            updateDot(for: tab, isSelected: isSelected)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background {
                            ZStack {
                                if isSelected {
                                    activeAzure
                                } else {
                                    inactiveFill
                                }
                                Rectangle().strokeBorder(darkInk, lineWidth: 1.5)
                                Rectangle()
                                    .inset(by: 1.5)
                                    .strokeBorder(
                                        isSelected ? gold : Color(red: 0.52, green: 0.58, blue: 0.78).opacity(0.65),
                                        lineWidth: isSelected ? 1.8 : 1.0,
                                    )
                            }
                            .allowsHitTesting(false)
                        }
                        .overlay {
                            if isSelected {
                                VStack(spacing: 0) {
                                    PeakmonPixelSprite("tr_bar_crest", width: 22, height: 8)
                                        .offset(y: -4)
                                    Spacer(minLength: 0)
                                    PeakmonPixelSprite("tr_bar_crest", width: 22, height: 8, flipY: true)
                                        .offset(y: 4)
                                }
                                .allowsHitTesting(false)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                quickThemeMenu
                    .padding(.horizontal, 4)
            }
            .padding(3)
            .background {
                let tray = VoxelNotchedRectShape(notch: 3)
                ZStack {
                    tray.fill(Color(red: 0.12, green: 0.15, blue: 0.34))
                    tray.stroke(darkInk, lineWidth: 2)
                    tray.inset(by: 2).stroke(gold.opacity(0.85), lineWidth: 1.5)
                }
                .allowsHitTesting(false)
            }

            PeakmonPixelSprite("tr_wing_left", width: 26, height: 22, flipX: true)
                .offset(x: -3)
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Main navigation")
    }

    // MARK: - 4. Binding of Isaac Chipped Stone & Torn Parchment Bar

    private func isaacTabSprite(for tab: MainWindowTab) -> String {
        switch tab {
        case .dashboard: "isaac_heart_soul"
        case .history: "isaac_chest"
        case .frameRate: "isaac_brimstone"
        case .settings: "isaac_d6"
        }
    }

    private var isaacBasementDoorBar: some View {
        let ink = Color(red: 0.05, green: 0.03, blue: 0.03)
        let plaqueShape = IsaacChippedSlabShape(seed: 517)

        return HStack(spacing: 10) {
            PeakmonPixelSprite("isaac_blue_fire", width: 22, height: 26)
                .allowsHitTesting(false)

            HStack(spacing: 5) {
                ForEach(MainWindowTab.allCases) { tab in
                    let isSelected = selection == tab
                    Button {
                        selection = tab
                    } label: {
                        HStack(spacing: 6) {
                            PeakmonPixelSprite(isaacTabSprite(for: tab), size: 15)
                            Text(LocalizedStringKey(tab.title))
                                .font(.peakmonPixel(size: 11))
                                .foregroundStyle(
                                    isSelected
                                        ? Color(red: 0.13, green: 0.08, blue: 0.06)
                                        : Color(red: 0.86, green: 0.80, blue: 0.72),
                                )
                                .shadow(color: isSelected ? .clear : .black.opacity(0.95), radius: 0, x: 1.5, y: 1.5)
                            updateDot(for: tab, isSelected: isSelected)
                        }
                        .padding(.horizontal, 13)
                        .padding(.vertical, 6)
                        .background {
                            if isSelected {
                                IsaacParchmentSurface(seed: tab.title.count * 31 + 11)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                Rectangle()
                    .fill(ink.opacity(0.70))
                    .frame(width: 2, height: 18)
                    .padding(.horizontal, 2)

                quickThemeMenu
                    .padding(.trailing, 4)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background {
                ZStack {
                    plaqueShape.fill(Color.black.opacity(0.55)).offset(x: 2, y: 3)
                    ZStack {
                        Color(red: 0.25, green: 0.21, blue: 0.19)
                        PeakmonTiledPixelCanvas(
                            tileName: "isaac_slab_tex",
                            tileSize: 320,
                            smoothInterpolation: true,
                            stochasticFlips: true,
                            seed: 517,
                        )
                    }
                    .clipShape(plaqueShape)
                    plaqueShape.inset(by: 2).stroke(Color.white.opacity(0.12), lineWidth: 1.2)
                    plaqueShape.stroke(ink, lineWidth: 2.8)
                }
                .allowsHitTesting(false)
            }

            PeakmonPixelSprite("isaac_blue_fire", width: 22, height: 26, flipX: true)
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Main navigation")
    }

    // MARK: - 5. Authentic Windows 8 / Windows Phone Frameless Panorama Pivot Header

    private var metroPivotBar: some View {
        HStack(alignment: .center, spacing: 28) {
            ForEach(MainWindowTab.allCases) { tab in
                let isSelected = selection == tab
                Button {
                    withAnimation(.easeOut(duration: 0.16)) {
                        selection = tab
                    }
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(LocalizedStringKey(tab.title))
                            .font(.system(size: 25, weight: .light, design: .default))
                            .textCase(.lowercase)
                            .foregroundStyle(isSelected ? Color.white : Color.white.opacity(0.36))
                        updateDot(for: tab, isSelected: isSelected)
                    }
                    .padding(.vertical, 2)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            Spacer(minLength: 16)

            quickThemeMenu
                .frame(width: 28, height: 28)
                .background(Color.white.opacity(0.06))
                .overlay {
                    Rectangle()
                        .strokeBorder(Color.white.opacity(0.45), lineWidth: 1.2)
                        .allowsHitTesting(false)
                }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Main navigation")
    }

    // MARK: - Helpers

    @ViewBuilder
    private func updateDot(for tab: MainWindowTab, isSelected: Bool) -> some View {
        if tab == .settings, AppUpdateController.shared.availableVersion != nil {
            Circle()
                .fill(isSelected ? .white : .purple)
                .frame(width: 5, height: 5)
                .accessibilityLabel("Update available")
        }
    }

    @State private var showingThemePopover = false

    private var quickThemeMenu: some View {
        Button {
            showingThemePopover.toggle()
        } label: {
            Image(systemName: theme.systemImage)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(theme == .liquidGlass ? Color.secondary : (theme == .metro ? Color.white : theme.primaryAccent(for: colorScheme)))
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .popover(isPresented: $showingThemePopover, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(PeakmonTheme.allCases) { candidate in
                    let active = candidate == theme
                    Button {
                        themeRawValue = candidate.rawValue
                        showingThemePopover = false
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: candidate.systemImage)
                                .frame(width: 16)
                                .foregroundStyle(candidate.primaryAccent(for: colorScheme))
                            Text(LocalizedStringKey(candidate.titleKey))
                                .font(.system(size: 12.5, weight: active ? .semibold : .regular))
                            Spacer(minLength: 10)
                            if active {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(candidate.primaryAccent(for: colorScheme))
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            active ? candidate.primaryAccent(for: colorScheme).opacity(0.14) : Color.clear,
                            in: .rect(cornerRadius: 6),
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(8)
            .frame(width: 205)
        }
        .help("Switch visual theme")
        .accessibilityLabel("Switch visual theme")
    }
}
