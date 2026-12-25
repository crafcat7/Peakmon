//
//  PeakmonTheme.swift
//  PeakmonUI
//
//  High-craft stylized visual theme engine for Peakmon:
//    • liquidGlass — Native macOS translucent glass & continuous curves
//    • minecraft   — True 1:1 seamless pixel-tiled mossy deepslate brick wall + warm torchlight,
//                    embedded PeakmonPixel.ttf bitmap font, 4-corner riveted 3D block frames,
//                    per-card 16x16 block material headers, recessed dark HUD inner wells
//    • terraria    — Seamless 1:1 pixel-tiled twilight dungeon & cyan-moss wall + starry sky,
//                    jewel-tone royal RPG panels, 4 ruby-set golden scrollwork corner brackets,
//                    Valkyrie wing top bar, HUD Life Hearts + Mana Stars + ruby-crested boss bars
//    • isaac       — The Binding of Isaac: Repentance basement planks & blue soul fires,
//                    hand-inked cracked cellar slates pinned with 4 iron tacks, torn aged-parchment
//                    title scraps, D6 / Brimstone / Soul Hearts / Penny / Battery / Key / Chest
//                    pedestal sprites, crying tear core gauges, and skull-crested Boss Health Bars
//    • metro       — Microsoft Modern UI sharp 90° Live Tiles, Swiss light type & Pivot nav
//

import AppKit
import CoreText
import SwiftUI

public enum PeakmonTheme: String, CaseIterable, Identifiable, Codable, Sendable {
    case liquidGlass
    case minecraft
    case terraria
    case isaac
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
        case .isaac: "Binding of Isaac"
        case .metro: "Microsoft Metro"
        }
    }

    public var badgeKey: String {
        switch self {
        case .liquidGlass: "NATIVE"
        case .minecraft: "VOXEL PIXEL"
        case .terraria: "FANTASY PIXEL"
        case .isaac: "BASEMENT PIXEL"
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
        case .isaac:
            "Hand-inked cellar slates, torn parchment tags, and D6 or Brimstone HUD."
        case .metro:
            "Sharp 90° Live Tiles, light Swiss numerals, and clean pivot navigation."
        }
    }

    public var systemImage: String {
        switch self {
        case .liquidGlass: "sparkles.rectangle.stack"
        case .minecraft: "square.grid.3x3.topleft.filled"
        case .terraria: "wand.and.stars"
        case .isaac: "drop.fill"
        case .metro: "rectangle.split.2x2.fill"
        }
    }

    public var isPixelArt: Bool {
        switch self {
        case .minecraft, .terraria, .isaac: true
        case .liquidGlass, .metro: false
        }
    }

    public var usesSharpGeometry: Bool {
        self != .liquidGlass
    }

    public func resolvedCornerRadius(_ base: CGFloat) -> CGFloat {
        switch self {
        case .liquidGlass: base
        case .minecraft, .terraria, .isaac, .metro: 0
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
        case .isaac:
            [
                Color(hex: "#D8242A") ?? .red,
                Color(hex: "#5C8CE0") ?? .blue,
                Color(hex: "#58C848") ?? .green,
                Color(hex: "#DAC5A2") ?? .yellow,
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
        case .isaac:
            return Color(hex: "#E0363C") ?? .red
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
        case .isaac:
            return switch slotRawValue {
            case "cpu": "#58C848"       // Active Item Charge Green
            case "memory": "#68A2E8"    // Soul Heart Blue
            case "gpu": "#D6282E"       // Brimstone Blood Crimson
            case "battery": "#62DC4E"   // 9-Volt Battery Green
            case "disk": "#58A6EC"      // Treasure / Soul Blue
            case "network": "#54CC58"   // Ipecac / Acid Tear Green
            case "power": "#8F74C8"     // Dark Rune Violet
            case "processes": "#E4B23C" // Golden Penny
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

// MARK: - Semantic Card Role (drives Block Materials, Pixel Sprites, Jewel Tones & Isaac Slates)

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

    public func minecraftBodyColor(isDark _: Bool = true) -> Color {
        switch self {
        case .cpu: Color(red: 0.345, green: 0.238, blue: 0.152)
        case .memory: Color(red: 0.165, green: 0.198, blue: 0.252)
        case .gpu: Color(red: 0.315, green: 0.324, blue: 0.342)
        case .power, .battery: Color(red: 0.268, green: 0.292, blue: 0.275)
        case .network: Color(red: 0.265, green: 0.178, blue: 0.108)
        case .disk: Color(red: 0.295, green: 0.252, blue: 0.195)
        case .banner: Color(red: 0.285, green: 0.292, blue: 0.310)
        case .processes, .generic: Color(red: 0.205, green: 0.212, blue: 0.235)
        }
    }

    public var terrariaSpriteName: String? {
        switch self {
        case .memory: "tr_potion_mana"
        case .gpu: "tr_anvil"
        case .power: "tr_crystal"
        default: nil
        }
    }

    public func terrariaPanelGradient(isDark _: Bool = true) -> (top: Color, bottom: Color) {
        switch self {
        case .cpu:
            (Color(red: 0.165, green: 0.325, blue: 0.535), Color(red: 0.112, green: 0.232, blue: 0.405))
        case .memory:
            (Color(red: 0.265, green: 0.220, blue: 0.482), Color(red: 0.188, green: 0.155, blue: 0.365))
        case .gpu:
            (Color(red: 0.175, green: 0.225, blue: 0.468), Color(red: 0.122, green: 0.158, blue: 0.355))
        case .power, .battery:
            (Color(red: 0.178, green: 0.258, blue: 0.325), Color(red: 0.124, green: 0.184, blue: 0.238))
        case .network:
            (Color(red: 0.312, green: 0.202, blue: 0.325), Color(red: 0.225, green: 0.142, blue: 0.242))
        case .disk:
            (Color(red: 0.138, green: 0.285, blue: 0.422), Color(red: 0.098, green: 0.205, blue: 0.318))
        case .banner:
            (Color(red: 0.148, green: 0.202, blue: 0.432), Color(red: 0.108, green: 0.148, blue: 0.335))
        case .processes, .generic:
            (Color(red: 0.138, green: 0.175, blue: 0.382), Color(red: 0.098, green: 0.128, blue: 0.288))
        }
    }

    /// Primary Isaac item pedestal sprite for compact icon badges / popovers.
    public var isaacPrimarySpriteName: String {
        switch self {
        case .cpu: "isaac_d6"
        case .memory: "isaac_heart_soul"
        case .gpu: "isaac_brimstone"
        case .power, .battery: "isaac_battery"
        case .disk: "isaac_chest"
        case .network: "isaac_tear"
        case .processes, .banner, .generic: "isaac_coin"
        }
    }

    /// Gritty Basement / Necropolis / Cathedral stone-slate tones for Isaac panels.
    public var isaacSlateGradient: (top: Color, bottom: Color) {
        switch self {
        case .cpu:
            (Color(red: 0.295, green: 0.255, blue: 0.232), Color(red: 0.242, green: 0.208, blue: 0.188)) // Basement Cellar Slate
        case .memory:
            (Color(red: 0.278, green: 0.258, blue: 0.258), Color(red: 0.228, green: 0.210, blue: 0.212)) // Cathedral Dust Slate
        case .gpu:
            (Color(red: 0.292, green: 0.242, blue: 0.238), Color(red: 0.235, green: 0.192, blue: 0.188)) // Sheol Blood-Ash Slate
        case .power, .battery:
            (Color(red: 0.278, green: 0.255, blue: 0.236), Color(red: 0.228, green: 0.208, blue: 0.192)) // Depths Dank Slate
        case .network:
            (Color(red: 0.265, green: 0.255, blue: 0.248), Color(red: 0.218, green: 0.208, blue: 0.202)) // Flooded Cave Slate
        case .disk:
            (Color(red: 0.292, green: 0.258, blue: 0.228), Color(red: 0.238, green: 0.208, blue: 0.184)) // Treasure Vault Slate
        case .banner, .processes, .generic:
            (Color(red: 0.285, green: 0.252, blue: 0.232), Color(red: 0.235, green: 0.206, blue: 0.188))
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

/// Row of pixel HUD icons (Minecraft Hearts/Armor, Terraria Hearts/Stars, Isaac Hearts/Pills).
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

/// Signature Binding of Isaac torn aged-parchment title scrap (`#DBC7A4`)
/// with hand-notched ragged edges and dark pixel-ink title lettering!
public struct IsaacParchmentTag: View {
    let title: String
    let systemImage: String
    let tint: Color

    public init(title: String, systemImage: String, tint: Color) {
        self.title = title
        self.systemImage = systemImage
        self.tint = tint
    }

    public var body: some View {
        HStack(spacing: 6) {
            ZStack {
                Rectangle()
                    .fill(Color(red: 0.22, green: 0.17, blue: 0.15))
                Image(systemName: systemImage)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(tint)
            }
            .frame(width: 15, height: 15)

            Text(LocalizedStringKey(title))
                .font(.peakmonPixel(size: 11))
                .tracking(0.5)
                .textCase(.uppercase)
                .foregroundStyle(Color(red: 0.15, green: 0.10, blue: 0.08))
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background {
            Canvas { context, size in
                let w = size.width
                let h = size.height
                guard w > 8, h > 8 else { return }
                let ink = Color(red: 0.07, green: 0.04, blue: 0.04)
                let paper = Color(red: 0.855, green: 0.780, blue: 0.648)
                let paperHi = Color(red: 0.925, green: 0.868, blue: 0.760)
                let paperShadow = Color(red: 0.705, green: 0.612, blue: 0.482)

                // Drop shadow onto cellar stone
                context.fill(Path(CGRect(x: 2, y: 2, width: w - 1, height: h - 1)), with: .color(Color.black.opacity(0.45)))
                // Outer black ink outline
                context.fill(Path(CGRect(x: 0, y: 0, width: w - 2, height: h - 2)), with: .color(ink))
                // Inner warm parchment scrap
                context.fill(Path(CGRect(x: 2, y: 2, width: w - 6, height: h - 6)), with: .color(paper))
                context.fill(Path(CGRect(x: 2, y: 2, width: w - 6, height: 2)), with: .color(paperHi))
                context.fill(Path(CGRect(x: 2, y: h - 6, width: w - 6, height: 2)), with: .color(paperShadow))
                // Ragged torn pixel notch on right & bottom edge
                context.fill(Path(CGRect(x: w - 5, y: h * 0.42, width: 3, height: 3)), with: .color(ink))
                context.fill(Path(CGRect(x: w * 0.58, y: h - 5, width: 3, height: 3)), with: .color(ink))
            }
            .allowsHitTesting(false)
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
                PeakmonTiledPixelCanvas(tileName: "mc_wall_tile", tileSize: 128)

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
                            colors: [.clear, Color.black.opacity(0.42)],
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
                PeakmonTiledPixelCanvas(tileName: "tr_wall_tile", tileSize: 128)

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

                        RadialGradient(
                            colors: [Color(red: 0.16, green: 0.82, blue: 0.96).opacity(0.18), .clear],
                            center: UnitPoint(x: 0.08, y: 0.88),
                            startRadius: 10,
                            endRadius: 280,
                        )
                        RadialGradient(
                            colors: [Color(red: 0.36, green: 0.62, blue: 1.0).opacity(0.16), .clear],
                            center: UnitPoint(x: 0.92, y: 0.84),
                            startRadius: 10,
                            endRadius: 280,
                        )
                    }
                }
            }
            .ignoresSafeArea()

        case .isaac:
            ZStack {
                Color(red: 0.15, green: 0.10, blue: 0.08)

                // Seamless 1:1 Basement Wooden Planks & Cellar Beams (2pt macro-pixels!)
                PeakmonTiledPixelCanvas(tileName: "isaac_wall_tile", tileSize: 128)

                // Eerie Blue Soul Fire illumination along left & right cellar walls + heavy Basement shadow vignette!
                GeometryReader { proxy in
                    let w = proxy.size.width
                    let h = proxy.size.height
                    ZStack {
                        // Left & right flickering Blue Soul Fire glow pools
                        RadialGradient(
                            colors: [
                                Color(red: 0.22, green: 0.72, blue: 1.0).opacity(0.28),
                                Color(red: 0.14, green: 0.44, blue: 0.88).opacity(0.10),
                                .clear,
                            ],
                            center: UnitPoint(x: 0.015, y: 0.32),
                            startRadius: 4,
                            endRadius: 170,
                        )
                        RadialGradient(
                            colors: [
                                Color(red: 0.22, green: 0.72, blue: 1.0).opacity(0.28),
                                Color(red: 0.14, green: 0.44, blue: 0.88).opacity(0.10),
                                .clear,
                            ],
                            center: UnitPoint(x: 0.985, y: 0.32),
                            startRadius: 4,
                            endRadius: 170,
                        )
                        RadialGradient(
                            colors: [
                                Color(red: 0.22, green: 0.72, blue: 1.0).opacity(0.24),
                                .clear,
                            ],
                            center: UnitPoint(x: 0.015, y: 0.80),
                            startRadius: 4,
                            endRadius: 150,
                        )
                        RadialGradient(
                            colors: [
                                Color(red: 0.22, green: 0.72, blue: 1.0).opacity(0.24),
                                .clear,
                            ],
                            center: UnitPoint(x: 0.985, y: 0.80),
                            startRadius: 4,
                            endRadius: 150,
                        )

                        // Blue Soul Fireplaces along cellar wall edges
                        PeakmonPixelSprite("isaac_blue_fire", width: 26, height: 30)
                            .position(x: 13, y: h * 0.32)
                        PeakmonPixelSprite("isaac_blue_fire", width: 26, height: 30, flipX: true)
                            .position(x: max(20, w - 13), y: h * 0.32)
                        PeakmonPixelSprite("isaac_blue_fire", width: 26, height: 30)
                            .position(x: 13, y: h * 0.80)
                        PeakmonPixelSprite("isaac_blue_fire", width: 26, height: 30, flipX: true)
                            .position(x: max(20, w - 13), y: h * 0.80)

                        // Upper corner basement cobwebs
                        PeakmonPixelSprite("isaac_cobweb", size: 46, flipX: true)
                            .position(x: 26, y: 26)
                        PeakmonPixelSprite("isaac_cobweb", size: 46)
                            .position(x: max(30, w - 26), y: 26)

                        // Signature heavy Isaac Basement room corner shadow vignette
                        RadialGradient(
                            colors: [
                                .clear,
                                Color.black.opacity(0.52),
                            ],
                            center: .center,
                            startRadius: min(w, h) * 0.28,
                            endRadius: max(w, h) * 0.76,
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
            Rectangle()
                .fill(rimStone)

            Rectangle()
                .fill(bodyColor)
                .padding(4.5)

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
        .allowsHitTesting(false)
    }
}

struct TerrariaPanelChrome: View {
    let role: PeakmonCardRole
    let isDark: Bool

    var body: some View {
        let grad = role.terrariaPanelGradient(isDark: true)
        let outerInk = Color(red: 0.05, green: 0.03, blue: 0.09)
        let brightGold = Color(red: 0.96, green: 0.78, blue: 0.30)
        let antiqueGold = Color(red: 0.68, green: 0.45, blue: 0.12)

        ZStack {
            LinearGradient(
                colors: [grad.top, grad.bottom],
                startPoint: .top,
                endPoint: .bottom,
            )
            .padding(2.5)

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
        .allowsHitTesting(false)
    }
}

/// Authentic Binding of Isaac: Repentance Hand-Inked Basement Slate Card:
///   • Thick hand-drawn black pixel ink outline (`#0C0807`) with organic cracked stone notches
///   • Gritty earthy cellar slate surface + subtle recessed dark pit well
///   • 4 hammered Iron Tack Pins (`isaac_pin`) at all 4 corners
///   • Ambient Basement chalk doodles (Crying Isaac, Pentagram), Attack Fly, Cobwebs & dried blood drips!
struct IsaacPanelChrome: View {
    let role: PeakmonCardRole
    let showsHeaderStrip: Bool

    var body: some View {
        let grad = role.isaacSlateGradient
        let ink = Color(red: 0.06, green: 0.04, blue: 0.04)
        let topBevel = Color.white.opacity(0.15)
        let bottomShadow = Color.black.opacity(0.45)
        let bloodDark = Color(red: 0.52, green: 0.08, blue: 0.10).opacity(0.68)

        ZStack {
            // Cracked Basement stone slab fill
            LinearGradient(
                colors: [grad.top, grad.bottom],
                startPoint: .topLeading,
                endPoint: .bottomTrailing,
            )
            .padding(2.5)

            // Recessed dark cellar pit well for card body metrics
            if showsHeaderStrip, role != .banner {
                ZStack {
                    Rectangle()
                        .fill(Color.black.opacity(0.18))
                    Rectangle()
                        .strokeBorder(Color.black.opacity(0.38), lineWidth: 1.5)
                }
                .padding(.top, 46)
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
            }

            // Hand-inked 3pt pixel border + organic stone-chip edge cracks + dried blood drips!
            GeometryReader { proxy in
                let w = proxy.size.width
                let h = proxy.size.height
                Canvas { context, _ in
                    guard w > 16, h > 16 else { return }
                    // Top & left stone bevel
                    context.fill(Path(CGRect(x: 3, y: 3, width: w - 6, height: 2)), with: .color(topBevel))
                    context.fill(Path(CGRect(x: 3, y: 3, width: 2, height: h - 6)), with: .color(topBevel))
                    // Bottom & right cellar shadow
                    context.fill(Path(CGRect(x: 3, y: h - 5, width: w - 6, height: 2.5)), with: .color(bottomShadow))
                    context.fill(Path(CGRect(x: w - 5, y: 3, width: 2.5, height: h - 6)), with: .color(bottomShadow))

                    // Hand-drawn pixel cracks & stone chips notched along borders!
                    for frac in [0.28, 0.67] {
                        let cx = w * frac
                        context.fill(Path(CGRect(x: cx, y: 0, width: 5, height: 4.5)), with: .color(ink))
                        context.fill(Path(CGRect(x: cx + 2, y: 4.5, width: 2, height: 4)), with: .color(ink.opacity(0.75)))
                        let bx = w * (1.0 - frac * 0.85)
                        context.fill(Path(CGRect(x: bx, y: h - 4.5, width: 5, height: 4.5)), with: .color(ink))
                    }
                    context.fill(Path(CGRect(x: 0, y: h * 0.52, width: 4.5, height: 4)), with: .color(ink))
                    context.fill(Path(CGRect(x: w - 4.5, y: h * 0.44, width: 4.5, height: 4)), with: .color(ink))

                    // Subtle dried pixel blood drips on CPU, GPU & Power cards (straight from the target concept!)
                    if role == .cpu || role == .gpu || role == .power {
                        let bx = w * 0.76
                        context.fill(Path(CGRect(x: bx, y: 3, width: 14, height: 4)), with: .color(bloodDark))
                        context.fill(Path(CGRect(x: bx + 3, y: 7, width: 4, height: 9)), with: .color(bloodDark))
                        context.fill(Path(CGRect(x: bx + 10, y: 7, width: 3, height: 5)), with: .color(bloodDark))
                    }
                }
            }

            // Thick 3pt black Edmund-McMillen hand-inked outer contour
            Rectangle()
                .strokeBorder(ink, lineWidth: 3)
        }
        // Subtle Basement Chalk Doodles & Cobwebs per card role!
        .overlay(alignment: .topTrailing) {
            if role == .disk {
                PeakmonPixelSprite("isaac_cobweb", size: 38)
                    .padding(4)
            } else if role == .memory {
                PeakmonPixelSprite("isaac_doodle_face", size: 36)
                    .padding(.top, 52)
                    .padding(.trailing, 18)
            } else if role == .gpu {
                PeakmonPixelSprite("isaac_fly", width: 22, height: 19)
                    .padding(.top, 55)
                    .padding(.trailing, 26)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if role == .gpu {
                PeakmonPixelSprite("isaac_doodle_pentagram", size: 42)
                    .padding(.bottom, 34)
                    .padding(.trailing, 16)
            } else if role == .network {
                PeakmonPixelSprite("isaac_doodle_face", size: 32)
                    .padding(.bottom, 16)
                    .padding(.trailing, 18)
            }
        }
        // 4 Hammered Iron Tack Nail Pins at all 4 corners!
        .overlay(alignment: .topLeading) {
            PeakmonPixelSprite("isaac_pin", size: 15)
                .padding(5)
        }
        .overlay(alignment: .topTrailing) {
            PeakmonPixelSprite("isaac_pin", size: 15)
                .padding(5)
        }
        .overlay(alignment: .bottomLeading) {
            PeakmonPixelSprite("isaac_pin", size: 15)
                .padding(5)
        }
        .overlay(alignment: .bottomTrailing) {
            PeakmonPixelSprite("isaac_pin", size: 15)
                .padding(5)
        }
        .allowsHitTesting(false)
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
        .allowsHitTesting(false)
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
                .shadow(color: Color.black.opacity(0.95), radius: 0, x: 2.5, y: 2.5)
        case .terraria:
            content
                .font(.peakmonPixel(size: size * 0.84))
                .foregroundStyle(Color(red: 0.99, green: 0.91, blue: 0.70))
                .shadow(color: Color(red: 0.04, green: 0.03, blue: 0.11).opacity(0.96), radius: 0, x: 2.5, y: 2.5)
        case .isaac:
            // Crisp bone-white Isaac HUD numerals with thick pitch-black cellar ink drop shadow!
            content
                .font(.peakmonPixel(size: size * 0.84))
                .foregroundStyle(Color(red: 0.97, green: 0.95, blue: 0.91))
                .shadow(color: Color(red: 0.05, green: 0.03, blue: 0.03).opacity(0.98), radius: 0, x: 2.5, y: 2.5)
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
        case .isaac:
            content
                .font(.peakmonPixel(size: 11.5))
                .tracking(0.5)
                .textCase(.uppercase)
                .foregroundStyle(Color(red: 0.90, green: 0.82, blue: 0.68))
                .shadow(color: .black.opacity(0.95), radius: 0, x: 1.5, y: 1.5)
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

        case .isaac:
            PeakmonPixelSprite(resolvedRole.isaacPrimarySpriteName, size: boxSize + 3)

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
