//
//  PeakmonTheme.swift
//  PeakmonUI
//
//  High-craft stylized visual theme engine for Peakmon (v3):
//    • liquidGlass — Native macOS translucent glass & continuous curves
//    • minecraft   — True 1:1 seamless pixel-tiled mossy deepslate brick wall + warm torchlight,
//                    embedded PeakmonPixel.ttf bitmap font, 4-corner riveted 3D block frames,
//                    per-card 16x16 block material headers, recessed dark HUD inner wells,
//                    unified stone Hotbar tray, 16x16 pixel item sprites, Heart/Armor meters
//    • terraria    — Seamless 1:1 pixel-tiled twilight dungeon & cyan-moss wall + starry sky,
//                    embedded PeakmonPixel.ttf numbers, jewel-tone royal RPG panels, recessed
//                    arcane inner wells, 4 ruby-set golden scrollwork corner brackets, Valkyrie
//                    wing top bar, HUD Life Hearts + Mana Stars + Potions, ruby-crested boss bars
//    • metro       — Microsoft Modern UI sharp 90° Live Tiles, Swiss light type & Pivot nav
//

import AppKit
import CoreText
import SwiftUI

public enum PeakmonTheme: String, CaseIterable, Identifiable, Codable, Sendable {
    case liquidGlass
    case minecraft
    case terraria
    case metro

    public static let storageKey = "peakmon.visualTheme"
    public static let useThemePaletteKey = "peakmon.useThemePalette"
    public static let `default`: Self = .liquidGlass

    public var id: String { rawValue }

    public var titleKey: String {
        switch self {
        case .liquidGlass: "Liquid Glass"
        case .minecraft: "Minecraft"
        case .terraria: "Terraria"
        case .metro: "Microsoft Metro"
        }
    }

    public var badgeKey: String {
        switch self {
        case .liquidGlass: "NATIVE"
        case .minecraft: "VOXEL PIXEL"
        case .terraria: "FANTASY PIXEL"
        case .metro: "MODERN UI"
        }
    }

    public var subtitleKey: String {
        switch self {
        case .liquidGlass:
            "macOS translucent glass, continuous curves, and soft semantic tints."
        case .minecraft:
            "3D stone-bevel blocks, recessed inventory slots, and segmented XP bars."
        case .terraria:
            "Royal sapphire panels, gilded corner gems, and glossy arcane gauges."
        case .metro:
            "Sharp 90° Live Tiles, light Swiss numerals, and clean pivot navigation."
        }
    }

    public var systemImage: String {
        switch self {
        case .liquidGlass: "sparkles.rectangle.stack"
        case .minecraft: "square.grid.3x3.topleft.filled"
        case .terraria: "wand.and.stars"
        case .metro: "rectangle.split.2x2.fill"
        }
    }

    public var isPixelArt: Bool {
        switch self {
        case .minecraft, .terraria: true
        case .liquidGlass, .metro: false
        }
    }

    public var usesSharpGeometry: Bool {
        self != .liquidGlass
    }

    public func resolvedCornerRadius(_ base: CGFloat) -> CGFloat {
        switch self {
        case .liquidGlass: base
        case .minecraft, .terraria, .metro: 0
        }
    }

    public var previewSwatches: [Color] {
        switch self {
        case .liquidGlass:
            [
                Color(hex: "#007AFF") ?? .blue,
                Color(hex: "#AF52DE") ?? .purple,
                Color(hex: "#34C759") ?? .green,
                Color(hex: "#FF9500") ?? .orange,
            ]
        case .minecraft:
            [
                Color(hex: "#66EE33") ?? .green,
                Color(hex: "#3CE6E6") ?? .cyan,
                Color(hex: "#FFAA00") ?? .orange,
                Color(hex: "#FF4B42") ?? .red,
            ]
        case .terraria:
            [
                Color(hex: "#F24455") ?? .red,
                Color(hex: "#4D8BFF") ?? .blue,
                Color(hex: "#FFC233") ?? .yellow,
                Color(hex: "#42E37A") ?? .green,
            ]
        case .metro:
            [
                Color(hex: "#0078D7") ?? .blue,
                Color(hex: "#00ABA9") ?? .teal,
                Color(hex: "#7E57C2") ?? .purple,
                Color(hex: "#DA532C") ?? .orange,
            ]
        }
    }

    public func primaryAccent(for colorScheme: ColorScheme) -> Color {
        switch self {
        case .liquidGlass:
            return .accentColor
        case .minecraft:
            return Color(hex: "#66EE33") ?? .green
        case .terraria:
            return Color(hex: "#F5C84C") ?? .yellow
        case .metro:
            return Color(hex: "#0078D7") ?? .blue
        }
    }

    public func slotHex(for slotRawValue: String, colorScheme: ColorScheme = .dark) -> String? {
        let isDark = isPixelArt ? true : (colorScheme == .dark)
        switch self {
        case .liquidGlass:
            return nil
        case .minecraft:
            return switch slotRawValue {
            case "cpu": "#5AC8FF"
            case "memory": "#45D6BE"
            case "gpu": "#45B8FF"
            case "battery": "#66EE33"
            case "disk": "#58E84C"
            case "network": "#58E84C"
            case "power": "#4C8EFF"
            case "processes": "#E08338"
            default: nil
            }
        case .terraria:
            return switch slotRawValue {
            case "cpu": "#4CC3FF"
            case "memory": "#B070FF"
            case "gpu": "#9E86FF"
            case "battery": "#62E884"
            case "disk": "#42C8FF"
            case "network": "#4EE082"
            case "power": "#7395FF"
            case "processes": "#FF944D"
            default: nil
            }
        case .metro:
            return switch slotRawValue {
            case "cpu": "#0078D7"
            case "memory": isDark ? "#8E6CEF" : "#603CBA"
            case "gpu": isDark ? "#00C2BF" : "#00ABA9"
            case "battery": isDark ? "#7CD420" : "#60A917"
            case "disk": isDark ? "#16B85E" : "#008A00"
            case "network": isDark ? "#F02898" : "#D80073"
            case "power": isDark ? "#F5AF19" : "#C97E00"
            case "processes": "#DA532C"
            default: nil
            }
        }
    }

    public func slotColor(for slotRawValue: String, fallback: Color, colorScheme: ColorScheme = .dark) -> Color {
        guard let hex = slotHex(for: slotRawValue, colorScheme: colorScheme),
              let color = Color(hex: hex)
        else {
            return fallback
        }
        return color
    }
}

// MARK: - Semantic Card Role (drives Block Materials, Pixel Sprites & Jewel Tones)

public enum PeakmonCardRole: String, Sendable {
    case cpu
    case memory
    case gpu
    case power
    case disk
    case network
    case battery
    case processes
    case banner
    case generic

    public static func infer(systemImage: String? = nil, title: String? = nil) -> Self {
        let key = (title ?? "").lowercased()
        if key.contains("cpu") { return .cpu }
        if key.contains("mem") { return .memory }
        if key.contains("gpu") { return .gpu }
        if key.contains("power") { return .power }
        if key.contains("disk") { return .disk }
        if key.contains("net") { return .network }
        if key.contains("batt") { return .battery }
        if key.contains("process") { return .processes }

        switch systemImage {
        case "cpu": return .cpu
        case "memorychip": return .memory
        case "cpu.fill": return .gpu
        case "bolt.fill": return .power
        case "internaldrive": return .disk
        case "network": return .network
        case let s? where s.hasPrefix("battery"): return .battery
        case "list.bullet.rectangle": return .processes
        default: return .generic
        }
    }

    /// Minecraft 16x16 block texture used for the card's top material strip.
    public var minecraftHeaderTile: String {
        switch self {
        case .cpu: "mc_tile_grass"
        case .memory: "mc_tile_deepslate"
        case .gpu: "mc_tile_stonebrick"
        case .power, .battery: "mc_tile_mossy"
        case .network: "mc_tile_darkoak"
        case .disk: "mc_tile_oak"
        case .processes, .banner, .generic: "mc_tile_chiseled"
        }
    }

    /// Minecraft 16x16 item sprite shown inside the card's raised title plaque.
    public var minecraftSpriteName: String {
        switch self {
        case .cpu: "mc_icon_redstone"
        case .memory: "mc_icon_enderpearl"
        case .gpu: "mc_icon_pickaxe"
        case .power, .battery: "mc_icon_blaze"
        case .disk: "mc_icon_chest"
        case .network: "mc_icon_compass"
        case .processes, .banner, .generic: "mc_icon_crafting"
        }
    }

    /// Minecraft card body fill matched to its block material family.
    /// Always uses authentic dark-dungeon block tones regardless of host Light/Dark mode!
    public func minecraftBodyColor(isDark _: Bool = true) -> Color {
        switch self {
        case .cpu: Color(red: 0.345, green: 0.238, blue: 0.152)      // Rich Grass-Block Dirt Brown
        case .memory: Color(red: 0.165, green: 0.198, blue: 0.252)   // Deepslate Slate-Navy
        case .gpu: Color(red: 0.315, green: 0.324, blue: 0.342)      // Carved Stone Brick Gray
        case .power, .battery: Color(red: 0.268, green: 0.292, blue: 0.275) // Mossy Dungeon Slate
        case .network: Color(red: 0.265, green: 0.178, blue: 0.108)  // Dark Oak Plank Wood
        case .disk: Color(red: 0.295, green: 0.252, blue: 0.195)     // Oak Chest Frame Wood-Stone
        case .banner: Color(red: 0.285, green: 0.292, blue: 0.310)   // Carved Andesite Banner Slab
        case .processes, .generic: Color(red: 0.205, green: 0.212, blue: 0.235)
        }
    }

    /// Terraria 16x16 pixel sprite when available (falls back to gilded RPG badge).
    public var terrariaSpriteName: String? {
        switch self {
        case .memory: "tr_potion_mana"
        case .gpu: "tr_anvil"
        case .power: "tr_crystal"
        default: nil
        }
    }

    /// Rich fantasy jewel-tone panel colors matching Terraria Fancy RPG cards.
    /// Always uses rich midnight jewel tones regardless of host Light/Dark mode!
    public func terrariaPanelGradient(isDark _: Bool = true) -> (top: Color, bottom: Color) {
        switch self {
        case .cpu:
            (Color(red: 0.165, green: 0.325, blue: 0.535), Color(red: 0.112, green: 0.232, blue: 0.405)) // Royal Cerulean
        case .memory:
            (Color(red: 0.265, green: 0.220, blue: 0.482), Color(red: 0.188, green: 0.155, blue: 0.365)) // Arcane Amethyst
        case .gpu:
            (Color(red: 0.175, green: 0.225, blue: 0.468), Color(red: 0.122, green: 0.158, blue: 0.355)) // Deep Cobalt
        case .power, .battery:
            (Color(red: 0.178, green: 0.258, blue: 0.325), Color(red: 0.124, green: 0.184, blue: 0.238)) // Abyssal Slate-Teal
        case .network:
            (Color(red: 0.312, green: 0.202, blue: 0.325), Color(red: 0.225, green: 0.142, blue: 0.242)) // Twilight Plum
        case .disk:
            (Color(red: 0.138, green: 0.285, blue: 0.422), Color(red: 0.098, green: 0.205, blue: 0.318)) // Deep Ocean Sapphire
        case .banner:
            (Color(red: 0.148, green: 0.202, blue: 0.432), Color(red: 0.108, green: 0.148, blue: 0.335)) // Starlight Indigo
        case .processes, .generic:
            (Color(red: 0.138, green: 0.175, blue: 0.382), Color(red: 0.098, green: 0.128, blue: 0.288))
        }
    }
}

private struct PeakmonThemeEnvironmentKey: EnvironmentKey {
    static let defaultValue: PeakmonTheme = .default
}

private struct PeakmonCardRoleEnvironmentKey: EnvironmentKey {
    static let defaultValue: PeakmonCardRole = .generic
}

public extension EnvironmentValues {
    var peakmonTheme: PeakmonTheme {
        get { self[PeakmonThemeEnvironmentKey.self] }
        set { self[PeakmonThemeEnvironmentKey.self] = newValue }
    }

    var peakmonCardRole: PeakmonCardRole {
        get { self[PeakmonCardRoleEnvironmentKey.self] }
        set { self[PeakmonCardRoleEnvironmentKey.self] = newValue }
    }
}

// MARK: - Pixel Art Asset Cache, Embedded Pixel Font & Nearest-Neighbor Primitives

@MainActor
public enum PeakmonThemeAssets {
    private static var cache: [String: NSImage] = [:]
    private static var didAttemptFontRegistration = false
    private static var hasRegisteredPixelFont = false

    public static let pixelFontPostScriptName = "PeakmonPixel-Regular"

    public static func ensurePixelFontRegistered() -> Bool {
        if didAttemptFontRegistration {
            return hasRegisteredPixelFont
        }
        didAttemptFontRegistration = true

        let candidates: [URL?] = [
            Bundle.main.url(forResource: "PeakmonPixel", withExtension: "ttf", subdirectory: "ThemeAssets"),
            Bundle.main.url(forResource: "PeakmonPixel", withExtension: "ttf"),
            ProcessInfo.processInfo.environment["PEAKMON_THEME_ASSETS_DIR"].map {
                URL(fileURLWithPath: $0).appendingPathComponent("PeakmonPixel.ttf")
            },
        ]
        for candidate in candidates {
            if let url = candidate, FileManager.default.fileExists(atPath: url.path) {
                var error: Unmanaged<CFError>?
                let ok = CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error)
                if ok || NSFont(name: pixelFontPostScriptName, size: 12) != nil {
                    hasRegisteredPixelFont = true
                    return true
                }
            }
        }
        hasRegisteredPixelFont = (NSFont(name: pixelFontPostScriptName, size: 12) != nil)
        return hasRegisteredPixelFont
    }

    public static func image(_ name: String) -> NSImage? {
        if let cached = cache[name] {
            return cached
        }
        let candidates: [URL?] = [
            Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "ThemeAssets"),
            Bundle.main.url(forResource: name, withExtension: "png"),
            ProcessInfo.processInfo.environment["PEAKMON_THEME_ASSETS_DIR"].map {
                URL(fileURLWithPath: $0).appendingPathComponent("\(name).png")
            },
        ]
        for candidate in candidates {
            if let url = candidate, let img = NSImage(contentsOf: url) {
                cache[name] = img
                return img
            }
        }
        return nil
    }
}

public extension Font {
    /// Authentic crisp 90° bitmap-outline pixel font (`PeakmonPixel.ttf`),
    /// with CoreText fallback to system glyphs for CJK characters.
    @MainActor
    static func peakmonPixel(size: CGFloat) -> Font {
        if PeakmonThemeAssets.ensurePixelFontRegistered() {
            return .custom(PeakmonThemeAssets.pixelFontPostScriptName, size: size)
        }
        return .system(size: size, weight: .heavy, design: .monospaced)
    }
}

/// Nearest-neighbor pixel-art sprite view (zero bilinear blur, optional X/Y mirror).
public struct PeakmonPixelSprite: View {
    let name: String
    let width: CGFloat
    let height: CGFloat
    var flipX: Bool = false
    var flipY: Bool = false

    public init(_ name: String, width: CGFloat, height: CGFloat, flipX: Bool = false, flipY: Bool = false) {
        self.name = name
        self.width = width
        self.height = height
        self.flipX = flipX
        self.flipY = flipY
    }

    public init(_ name: String, size: CGFloat = 18, flipX: Bool = false, flipY: Bool = false) {
        self.init(name, width: size, height: size, flipX: flipX, flipY: flipY)
    }

    public var body: some View {
        if let img = PeakmonThemeAssets.image(name) {
            Image(nsImage: img)
                .interpolation(.none)
                .resizable()
                .frame(width: width, height: height)
                .scaleEffect(x: flipX ? -1 : 1, y: flipY ? -1 : 1)
        }
    }
}

/// Horizontally repeating nearest-neighbor 16x16 pixel block strip.
public struct PeakmonTiledPixelStrip: View {
    let tileName: String
    let tileSize: CGFloat
    let height: CGFloat

    public init(tileName: String, tileSize: CGFloat = 36, height: CGFloat = 36) {
        self.tileName = tileName
        self.tileSize = tileSize
        self.height = height
    }

    public var body: some View {
        if let img = PeakmonThemeAssets.image(tileName) {
            GeometryReader { proxy in
                let count = max(1, Int(ceil(proxy.size.width / tileSize)) + 1)
                HStack(spacing: 0) {
                    ForEach(0..<count, id: \.self) { _ in
                        Image(nsImage: img)
                            .interpolation(.none)
                            .resizable()
                            .frame(width: tileSize, height: tileSize)
                    }
                }
                .frame(width: proxy.size.width, height: height, alignment: .topLeading)
                .clipped()
            }
            .frame(height: height)
        }
    }
}

/// Seamless 2D nearest-neighbor pixel-art wall tiler — keeps exact 2pt macro-pixel sharpness
/// at ANY window dimension (eliminating blurry stretched-image mosaic artifacts!).
public struct PeakmonTiledPixelCanvas: View {
    let tileName: String
    let tileSize: CGFloat

    public init(tileName: String, tileSize: CGFloat = 128) {
        self.tileName = tileName
        self.tileSize = tileSize
    }

    public var body: some View {
        if let img = PeakmonThemeAssets.image(tileName) {
            GeometryReader { proxy in
                let cols = max(1, Int(ceil(proxy.size.width / tileSize)) + 1)
                let rows = max(1, Int(ceil(proxy.size.height / tileSize)) + 1)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(0..<rows, id: \.self) { _ in
                        HStack(spacing: 0) {
                            ForEach(0..<cols, id: \.self) { _ in
                                Image(nsImage: img)
                                    .interpolation(.none)
                                    .resizable()
                                    .frame(width: tileSize, height: tileSize)
                            }
                        }
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
                .clipped()
            }
        }
    }
}

/// Row of pixel HUD icons (Minecraft Hearts, Minecraft Armor Chestplates, Terraria Hearts, Terraria Mana Stars).
public struct PeakmonPixelMeterIcons: View {
    let fullSprite: String
    let emptySprite: String
    let count: Int
    let fraction: Double
    let iconWidth: CGFloat
    let iconHeight: CGFloat
    let spacing: CGFloat

    public init(
        fullSprite: String,
        emptySprite: String,
        count: Int = 5,
        fraction: Double,
        iconWidth: CGFloat = 13,
        iconHeight: CGFloat = 12,
        spacing: CGFloat = 2,
    ) {
        self.fullSprite = fullSprite
        self.emptySprite = emptySprite
        self.count = count
        self.fraction = fraction
        self.iconWidth = iconWidth
        self.iconHeight = iconHeight
        self.spacing = spacing
    }

    public var body: some View {
        let clamped = min(max(fraction, 0), 1)
        let litCount = Int((clamped * Double(count)).rounded())
        HStack(spacing: spacing) {
            ForEach(0..<count, id: \.self) { index in
                PeakmonPixelSprite(
                    index < litCount ? fullSprite : emptySprite,
                    width: iconWidth,
                    height: iconHeight,
                )
            }
        }
    }
}

// MARK: - Window & Popover Canvas Backdrops

public struct PeakmonThemeBackdropView: View {
    @Environment(\.peakmonTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme

    public var explicitTheme: PeakmonTheme?

    public init(theme: PeakmonTheme? = nil) {
        self.explicitTheme = theme
    }

    private var activeTheme: PeakmonTheme {
        explicitTheme ?? theme
    }

    public var body: some View {
        switch activeTheme {
        case .liquidGlass:
            Color.clear

        case .minecraft:
            ZStack {
                Color(red: 0.10, green: 0.10, blue: 0.12)

                // Razor-sharp 1:1 seamless pixel mossy deepslate brick wall (2pt per pixel!)
                PeakmonTiledPixelCanvas(tileName: "mc_wall_tile", tileSize: 128)

                // Warm amber torchlight illumination pools flanking the top Hotbar + dungeon vignette
                GeometryReader { proxy in
                    let w = proxy.size.width
                    let h = proxy.size.height
                    ZStack {
                        RadialGradient(
                            colors: [
                                Color(red: 1.0, green: 0.62, blue: 0.16).opacity(0.24),
                                Color(red: 0.95, green: 0.42, blue: 0.08).opacity(0.08),
                                .clear,
                            ],
                            center: UnitPoint(x: max(0.14, 0.5 - 240.0 / max(w, 600)), y: 0.04),
                            startRadius: 4,
                            endRadius: 210,
                        )
                        RadialGradient(
                            colors: [
                                Color(red: 1.0, green: 0.62, blue: 0.16).opacity(0.24),
                                Color(red: 0.95, green: 0.42, blue: 0.08).opacity(0.08),
                                .clear,
                            ],
                            center: UnitPoint(x: min(0.86, 0.5 + 240.0 / max(w, 600)), y: 0.04),
                            startRadius: 4,
                            endRadius: 210,
                        )
                        RadialGradient(
                            colors: [
                                .clear,
                                Color.black.opacity(0.42),
                            ],
                            center: .center,
                            startRadius: min(w, h) * 0.30,
                            endRadius: max(w, h) * 0.78,
                        )
                    }
                }
            }
            .ignoresSafeArea()

        case .terraria:
            ZStack {
                Color(red: 0.05, green: 0.05, blue: 0.13)

                // Razor-sharp 1:1 seamless pixel twilight dungeon brick & glowing cyan moss wall!
                PeakmonTiledPixelCanvas(tileName: "tr_wall_tile", tileSize: 128)

                // Starry midnight sky canopy at top + glowing cyan magic-mushroom cavern aura below
                GeometryReader { proxy in
                    let h = proxy.size.height
                    ZStack(alignment: .top) {
                        LinearGradient(
                            colors: [
                                Color(red: 0.04, green: 0.06, blue: 0.18).opacity(0.96),
                                Color(red: 0.08, green: 0.10, blue: 0.28).opacity(0.76),
                                .clear,
                            ],
                            startPoint: .top,
                            endPoint: UnitPoint(x: 0.5, y: min(0.32, 190.0 / max(h, 400))),
                        )

                        // Crisp 2pt pixel stars twinkling in the upper midnight canopy
                        Canvas { context, size in
                            let starCount = max(18, Int(size.width / 38))
                            for i in 0..<starCount {
                                let sx = CGFloat((i * 137 + 29) % max(1, Int(size.width - 8)))
                                let sy = CGFloat((i * 53 + 11) % 105)
                                let isGold = i.isMultiple(of: 3)
                                let starColor = isGold
                                    ? Color(red: 1.0, green: 0.88, blue: 0.46).opacity(0.85)
                                    : Color(red: 0.58, green: 0.88, blue: 1.0).opacity(0.78)
                                let p: CGFloat = i.isMultiple(of: 5) ? 3.0 : 2.0
                                context.fill(Path(CGRect(x: sx, y: sy, width: p, height: p)), with: .color(starColor))
                            }
                        }
                        .frame(height: 120)

                        // Cyan glowing mushroom bioluminescence at lower cavern edges
                        RadialGradient(
                            colors: [
                                Color(red: 0.16, green: 0.82, blue: 0.96).opacity(0.18),
                                .clear,
                            ],
                            center: UnitPoint(x: 0.08, y: 0.88),
                            startRadius: 10,
                            endRadius: 280,
                        )
                        RadialGradient(
                            colors: [
                                Color(red: 0.36, green: 0.62, blue: 1.0).opacity(0.16),
                                .clear,
                            ],
                            center: UnitPoint(x: 0.92, y: 0.84),
                            startRadius: 10,
                            endRadius: 280,
                        )
                    }
                }
            }
            .ignoresSafeArea()

        case .metro:
            (colorScheme == .dark
                ? (Color(hex: "#111111") ?? .black)
                : (Color(hex: "#F2F2F2") ?? .white))
                .ignoresSafeArea()
        }
    }
}

// MARK: - Stylized Panel Chrome Renderers

/// Authentic multi-layered Minecraft block-material card container:
///   • 4-sided chunky 3D beveled stone/wood outer wall + 4 iron/stone corner rivet blocks
///   • Material block top banner (Grass+Dirt, Deepslate Bricks, Stone Bricks, Mossy Bricks, Oak/Dark Oak Planks)
///   • Recessed dark HUD inner well (`#12100E`) giving tactile Minecraft GUI slot depth!
struct MinecraftPanelChrome: View {
    let role: PeakmonCardRole
    let showsHeaderStrip: Bool
    let isDark: Bool

    var body: some View {
        let bodyColor = role.minecraftBodyColor(isDark: true)
        let borderOuter = Color(red: 0.05, green: 0.05, blue: 0.06)
        let rimStone = Color(red: 0.36, green: 0.37, blue: 0.39)
        let highlight = Color.white.opacity(0.28)
        let shadow = Color.black.opacity(0.58)

        ZStack(alignment: .top) {
            // Outer stone rim + material block body
            Rectangle()
                .fill(rimStone)

            Rectangle()
                .fill(bodyColor)
                .padding(4.5)

            // Authentic 16x16 tiled Minecraft block material header banner
            if showsHeaderStrip {
                VStack(spacing: 0) {
                    PeakmonTiledPixelStrip(
                        tileName: role.minecraftHeaderTile,
                        tileSize: 36,
                        height: 36,
                    )
                    Rectangle()
                        .fill(Color.black.opacity(0.72))
                        .frame(height: 2.5)
                    Rectangle()
                        .fill(Color.white.opacity(0.14))
                        .frame(height: 1)
                }
                .padding(4.5)
            }

            // Recessed dark HUD inner console well (matching the AI target concept!)
            GeometryReader { proxy in
                let topInset: CGFloat = showsHeaderStrip ? 49 : 9
                let sideInset: CGFloat = 10
                let bottomInset: CGFloat = 10
                let wellW = max(0, proxy.size.width - sideInset * 2)
                let wellH = max(0, proxy.size.height - topInset - bottomInset)
                if wellW > 16, wellH > 16 {
                    ZStack {
                        Rectangle()
                            .fill(Color.black.opacity(showsHeaderStrip ? 0.34 : 0.26))
                        // Top/left dark recessed inner bevel + bottom/right highlight rim
                        Canvas { context, size in
                            context.fill(Path(CGRect(x: 0, y: 0, width: size.width, height: 2)), with: .color(Color.black.opacity(0.68)))
                            context.fill(Path(CGRect(x: 0, y: 0, width: 2, height: size.height)), with: .color(Color.black.opacity(0.68)))
                            context.fill(Path(CGRect(x: 0, y: size.height - 1.5, width: size.width, height: 1.5)), with: .color(Color.white.opacity(0.14)))
                            context.fill(Path(CGRect(x: size.width - 1.5, y: 0, width: 1.5, height: size.height)), with: .color(Color.white.opacity(0.14)))
                        }
                    }
                    .frame(width: wellW, height: wellH)
                    .offset(x: sideInset, y: topInset)
                }
            }
        }
        .overlay(alignment: .topTrailing) {
            if showsHeaderStrip, (role == .memory || role == .disk) {
                PeakmonPixelSprite("mc_tile_chiseled", size: 32)
                    .overlay {
                        Rectangle().strokeBorder(Color.black.opacity(0.75), lineWidth: 1.5)
                    }
                    .padding(.top, 6.5)
                    .padding(.trailing, 18)
            }
        }
        .overlay {
            // Chunky 3D stone bezel + 2pt outer black pixel contour
            GeometryReader { proxy in
                let w = proxy.size.width
                let h = proxy.size.height
                Canvas { context, _ in
                    guard w > 10, h > 10 else { return }
                    let p: CGFloat = 2.5
                    context.fill(Path(CGRect(x: 2, y: 2, width: w - 4, height: p)), with: .color(highlight))
                    context.fill(Path(CGRect(x: 2, y: 2, width: p, height: h - 4)), with: .color(highlight))
                    context.fill(Path(CGRect(x: 2, y: h - 2 - p, width: w - 4, height: p)), with: .color(shadow))
                    context.fill(Path(CGRect(x: w - 2 - p, y: 2, width: p, height: h - 4)), with: .color(shadow))
                }
            }
            Rectangle()
                .strokeBorder(borderOuter, lineWidth: 2)
        }
        // 4 Iron/Stone Chiseled Corner Rivet Blocks at all 4 corners!
        .overlay(alignment: .topLeading) {
            PeakmonPixelSprite("mc_corner_cap", size: 13)
        }
        .overlay(alignment: .topTrailing) {
            PeakmonPixelSprite("mc_corner_cap", size: 13, flipX: true)
        }
        .overlay(alignment: .bottomLeading) {
            PeakmonPixelSprite("mc_corner_cap", size: 13, flipY: true)
        }
        .overlay(alignment: .bottomTrailing) {
            PeakmonPixelSprite("mc_corner_cap", size: 13, flipX: true, flipY: true)
        }
    }
}

/// Ornate 16-bit Terraria Fancy-UI panel:
///   • Rich jewel-tone royal RPG slate body (Cerulean, Amethyst, Cobalt, Slate-Teal, Plum, Ocean)
///   • Recessed inner arcane dark-velvet chamber + antique gold inner hairline
///   • Double gilded golden filigree border rails + 4 ruby-set golden scrollwork corner brackets!
struct TerrariaPanelChrome: View {
    let role: PeakmonCardRole
    let isDark: Bool

    var body: some View {
        let grad = role.terrariaPanelGradient(isDark: true)
        let outerInk = Color(red: 0.05, green: 0.03, blue: 0.09)
        let brightGold = Color(red: 0.96, green: 0.78, blue: 0.30)
        let antiqueGold = Color(red: 0.68, green: 0.45, blue: 0.12)

        ZStack {
            // Jewel-tone RPG panel body
            LinearGradient(
                colors: [grad.top, grad.bottom],
                startPoint: .top,
                endPoint: .bottom,
            )
            .padding(2.5)

            // Recessed inner arcane dark-velvet chamber
            if role != .banner {
                ZStack {
                    Rectangle()
                        .fill(Color(red: 0.04, green: 0.04, blue: 0.11).opacity(0.30))
                    Rectangle()
                        .strokeBorder(antiqueGold.opacity(0.34), lineWidth: 1)
                }
                .padding(.top, 38)
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
            }

            // Double gilded golden pixel border rails
            Rectangle()
                .strokeBorder(outerInk, lineWidth: 2.5)
            Rectangle()
                .inset(by: 2.5)
                .strokeBorder(brightGold, lineWidth: 2.0)
            Rectangle()
                .inset(by: 4.5)
                .strokeBorder(antiqueGold.opacity(0.85), lineWidth: 1.0)
            Rectangle()
                .inset(by: 5.5)
                .strokeBorder(outerInk.opacity(0.55), lineWidth: 1.0)
        }
        // 4 Elaborate Ruby-Set Golden Scrollwork Corner Ornaments (24x24pt macro-pixels!)
        .overlay(alignment: .topLeading) {
            PeakmonPixelSprite("tr_corner_tl", size: 24, flipX: false, flipY: false)
        }
        .overlay(alignment: .topTrailing) {
            PeakmonPixelSprite("tr_corner_tl", size: 24, flipX: true, flipY: false)
        }
        .overlay(alignment: .bottomLeading) {
            PeakmonPixelSprite("tr_corner_tl", size: 24, flipX: false, flipY: true)
        }
        .overlay(alignment: .bottomTrailing) {
            PeakmonPixelSprite("tr_corner_tl", size: 24, flipX: true, flipY: true)
        }
    }
}

/// Razor-sharp 0pt Microsoft Metro / Modern UI Live Tile surface.
struct MetroPanelChrome: View {
    let tint: Color?
    let tintOpacity: Double
    let isDark: Bool

    var body: some View {
        let baseFill = isDark
            ? Color(red: 0.114, green: 0.114, blue: 0.118)
            : Color.white
        let borderColor: Color = if let tint {
            tint.opacity(isDark ? 0.50 : 0.42)
        } else {
            isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.12)
        }

        ZStack(alignment: .leading) {
            Rectangle()
                .fill(baseFill)

            if let tint {
                Rectangle()
                    .fill(tint.opacity(isDark ? min(0.11, tintOpacity) : min(0.07, tintOpacity * 0.8)))

                Rectangle()
                    .fill(tint)
                    .frame(width: 4)
            }
        }
        .overlay {
            Rectangle()
                .strokeBorder(borderColor, lineWidth: tint != nil ? 1.5 : 1.0)
        }
    }
}

// MARK: - Typography & Header Icon Badges

private struct PeakmonHeroNumberModifier: ViewModifier {
    @Environment(\.peakmonTheme) private var theme
    let size: CGFloat

    func body(content: Content) -> some View {
        switch theme {
        case .liquidGlass:
            content
                .font(.system(size: size, weight: .bold, design: .rounded).monospacedDigit())
        case .minecraft:
            content
                .font(.peakmonPixel(size: size * 0.84))
                .foregroundStyle(Color.white)
                .shadow(
                    color: Color.black.opacity(0.95),
                    radius: 0,
                    x: 2.5,
                    y: 2.5,
                )
        case .terraria:
            // Signature Terraria gilded warm ivory-gold pixel hero numbers with dark RPG outline shadow!
            content
                .font(.peakmonPixel(size: size * 0.84))
                .foregroundStyle(Color(red: 0.99, green: 0.91, blue: 0.70))
                .shadow(
                    color: Color(red: 0.04, green: 0.03, blue: 0.11).opacity(0.96),
                    radius: 0,
                    x: 2.5,
                    y: 2.5,
                )
        case .metro:
            content
                .font(.system(size: size * 1.07, weight: .light, design: .default).monospacedDigit())
        }
    }
}

private struct PeakmonCardTitleModifier: ViewModifier {
    @Environment(\.peakmonTheme) private var theme

    func body(content: Content) -> some View {
        switch theme {
        case .liquidGlass:
            content
                .font(.system(size: 10, weight: .bold))
                .tracking(0.55)
                .textCase(.uppercase)
        case .minecraft:
            content
                .font(.peakmonPixel(size: 11.5))
                .tracking(0.6)
                .textCase(.uppercase)
                .foregroundStyle(Color.white)
                .shadow(color: .black.opacity(0.95), radius: 0, x: 1.5, y: 1.5)
        case .terraria:
            content
                .font(.peakmonPixel(size: 11.5))
                .tracking(0.5)
                .textCase(.uppercase)
                .foregroundStyle(Color(red: 0.98, green: 0.85, blue: 0.48))
                .shadow(color: .black.opacity(0.92), radius: 0, x: 1.5, y: 1.5)
        case .metro:
            content
                .font(.system(size: 12, weight: .semibold, design: .default))
                .tracking(0.2)
                .textCase(.lowercase)
        }
    }
}

public extension View {
    func peakmonHeroNumber(size: CGFloat) -> some View {
        modifier(PeakmonHeroNumberModifier(size: size))
    }

    func peakmonCardTitle() -> some View {
        modifier(PeakmonCardTitleModifier())
    }
}

/// Theme-adaptive icon badge:
///   • liquidGlass: soft rounded tinted badge
///   • minecraft:   16x16 authentic pixel item sprite (Redstone, Ender Pearl, Diamond Pickaxe, Blaze, Chest, Compass)
///   • terraria:    16x16 Terraria pixel sprite (Mana Potion, Anvil, Crystal) or gilded RPG rune slot
///   • metro:       solid flat Metro Live-Tile square
public struct PeakmonIconBadge: View {
    @Environment(\.peakmonTheme) private var theme
    @Environment(\.peakmonCardRole) private var envRole

    let systemImage: String
    let tint: Color
    let boxSize: CGFloat
    let glyphSize: CGFloat
    let explicitRole: PeakmonCardRole?

    public init(
        systemImage: String,
        tint: Color,
        boxSize: CGFloat = 20,
        glyphSize: CGFloat = 10,
        role: PeakmonCardRole? = nil,
    ) {
        self.systemImage = systemImage
        self.tint = tint
        self.boxSize = boxSize
        self.glyphSize = glyphSize
        self.explicitRole = role
    }

    private var resolvedRole: PeakmonCardRole {
        if let explicitRole { return explicitRole }
        let inferred = PeakmonCardRole.infer(systemImage: systemImage)
        return inferred != .generic ? inferred : envRole
    }

    public var body: some View {
        switch theme {
        case .liquidGlass:
            Image(systemName: systemImage)
                .font(.system(size: glyphSize, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: boxSize, height: boxSize)
                .background(tint.opacity(0.13), in: .rect(cornerRadius: max(5, boxSize * 0.25)))
                .overlay {
                    RoundedRectangle(cornerRadius: max(5, boxSize * 0.25))
                        .stroke(tint.opacity(0.20), lineWidth: 0.5)
                }

        case .minecraft:
            PeakmonPixelSprite(resolvedRole.minecraftSpriteName, size: boxSize + 2)

        case .terraria:
            let gold = Color(red: 0.94, green: 0.75, blue: 0.30)
            if let sprite = resolvedRole.terrariaSpriteName,
               PeakmonThemeAssets.image(sprite) != nil
            {
                PeakmonPixelSprite(sprite, size: boxSize + 2)
            } else {
                ZStack {
                    Rectangle()
                        .fill(Color(red: 0.09, green: 0.12, blue: 0.28))
                    Rectangle()
                        .strokeBorder(gold, lineWidth: 1.5)
                    Image(systemName: systemImage)
                        .font(.system(size: glyphSize, weight: .bold))
                        .foregroundStyle(gold)
                }
                .frame(width: boxSize + 2, height: boxSize + 2)
            }

        case .metro:
            ZStack {
                Rectangle()
                    .fill(tint)
                Image(systemName: systemImage)
                    .font(.system(size: glyphSize, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: boxSize + 2, height: boxSize + 2)
        }
    }
}
