//
//  PeakmonTheme.swift
//  PeakmonUI
//
//  High-craft stylized visual theme engine for Peakmon:
//    • liquidGlass — Native macOS translucent glass & continuous curves
//    • minecraft   — Seamless voxel mossy deepslate dungeon wall + torchlight,
//                    carved stone-grain block slabs, 32x32 voxel material headers,
//                    4-corner iron rivets, and PeakmonPixel.ttf bitmap typography
//    • terraria    — Midnight starry pine & glowing cyan mushroom cavern horizon + moon,
//                    hammered arcane jewel-tone plates, sculpted golden filigree rails,
//                    faceted crimson-ruby corner medallions, and Valkyrie wing nav
//    • isaac       — The Binding of Isaac: Repentance 3D stone masonry cornice & nailed
//                    basement floorboards + blue soul fires, pitted cellar stone slabs
//                    with 3D shadowed iron tacks, real fibrous deckle-torn aged parchment
//                    scraps, blood splatters, chalk doodles, and D6 / Brimstone / Tear HUD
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
            case "cpu": "#58C848"
            case "memory": "#68A2E8"
            case "gpu": "#D6282E"
            case "battery": "#62DC4E"
            case "disk": "#58A6EC"
            case "network": "#54CC58"
            case "power": "#8F74C8"
            case "processes": "#E4B23C"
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

// MARK: - Semantic Card Role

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

    /// Solid carved Minecraft block tones matching the target art (warm earth, slate navy, carved stone, mossy stone, dark oak, spruce).
    public func minecraftBodyColor(isDark _: Bool = true) -> Color {
        switch self {
        case .cpu: Color(red: 0.405, green: 0.286, blue: 0.192)
        case .memory: Color(red: 0.188, green: 0.228, blue: 0.292)
        case .gpu: Color(red: 0.345, green: 0.356, blue: 0.376)
        case .power, .battery: Color(red: 0.302, green: 0.326, blue: 0.310)
        case .network: Color(red: 0.292, green: 0.198, blue: 0.122)
        case .disk: Color(red: 0.322, green: 0.272, blue: 0.214)
        case .banner: Color(red: 0.365, green: 0.372, blue: 0.388)
        case .processes, .generic: Color(red: 0.245, green: 0.256, blue: 0.282)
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
            (Color(red: 0.182, green: 0.355, blue: 0.575), Color(red: 0.125, green: 0.252, blue: 0.435))
        case .memory:
            (Color(red: 0.285, green: 0.238, blue: 0.515), Color(red: 0.205, green: 0.168, blue: 0.392))
        case .gpu:
            (Color(red: 0.192, green: 0.245, blue: 0.505), Color(red: 0.135, green: 0.172, blue: 0.385))
        case .power, .battery:
            (Color(red: 0.195, green: 0.278, blue: 0.348), Color(red: 0.138, green: 0.202, blue: 0.258))
        case .network:
            (Color(red: 0.335, green: 0.218, blue: 0.348), Color(red: 0.242, green: 0.152, blue: 0.258))
        case .disk:
            (Color(red: 0.152, green: 0.308, blue: 0.452), Color(red: 0.108, green: 0.222, blue: 0.342))
        case .banner:
            (Color(red: 0.162, green: 0.218, blue: 0.458), Color(red: 0.118, green: 0.158, blue: 0.355))
        case .processes, .generic:
            (Color(red: 0.155, green: 0.198, blue: 0.415), Color(red: 0.112, green: 0.145, blue: 0.315))
        }
    }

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

    /// Subtle Basement / Cathedral / Sheol tint wash over `isaac_slab_tex` pitted stone.
    public var isaacSlateWash: Color {
        switch self {
        case .cpu: Color(red: 0.34, green: 0.28, blue: 0.25).opacity(0.24)
        case .memory: Color(red: 0.28, green: 0.27, blue: 0.30).opacity(0.22)
        case .gpu: Color(red: 0.35, green: 0.24, blue: 0.24).opacity(0.25)
        case .power, .battery: Color(red: 0.30, green: 0.28, blue: 0.25).opacity(0.22)
        case .network: Color(red: 0.25, green: 0.28, blue: 0.27).opacity(0.22)
        case .disk: Color(red: 0.33, green: 0.28, blue: 0.23).opacity(0.24)
        case .banner, .processes, .generic: Color(red: 0.31, green: 0.27, blue: 0.24).opacity(0.22)
        }
    }

    /// Deterministic texture phase offset so adjacent cards never show identical stone cracks.
    fileprivate var texturePhaseOffset: CGSize {
        switch self {
        case .cpu: CGSize(width: 0, height: 0)
        case .memory: CGSize(width: -58, height: -34)
        case .gpu: CGSize(width: -104, height: -72)
        case .power: CGSize(width: -36, height: -112)
        case .network: CGSize(width: -88, height: -18)
        case .disk: CGSize(width: -126, height: -94)
        case .battery: CGSize(width: -44, height: -64)
        case .processes: CGSize(width: -72, height: -48)
        case .banner: CGSize(width: -24, height: -86)
        case .generic: CGSize(width: -16, height: -28)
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

// MARK: - Pixel Art Asset Cache, Embedded Pixel Font & Aspect-Safe Nearest-Neighbor Primitives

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

/// Nearest-neighbor pixel-art sprite view that strictly preserves native pixel aspect ratio
/// whenever sized by a single bounding `size:` (eliminating squashed/stretched icons!).
public struct PeakmonPixelSprite: View {
    let name: String
    let explicitWidth: CGFloat?
    let explicitHeight: CGFloat?
    let boundingSize: CGFloat?
    var flipX: Bool = false
    var flipY: Bool = false

    public init(_ name: String, width: CGFloat, height: CGFloat, flipX: Bool = false, flipY: Bool = false) {
        self.name = name
        self.explicitWidth = width
        self.explicitHeight = height
        self.boundingSize = nil
        self.flipX = flipX
        self.flipY = flipY
    }

    public init(_ name: String, size: CGFloat = 18, flipX: Bool = false, flipY: Bool = false) {
        self.name = name
        self.explicitWidth = nil
        self.explicitHeight = nil
        self.boundingSize = size
        self.flipX = flipX
        self.flipY = flipY
    }

    public var body: some View {
        if let img = PeakmonThemeAssets.image(name) {
            let resolved = resolvedDimensions(for: img)
            Image(nsImage: img)
                .interpolation(.none)
                .resizable()
                .frame(width: resolved.width, height: resolved.height)
                .scaleEffect(x: flipX ? -1 : 1, y: flipY ? -1 : 1)
        }
    }

    private func resolvedDimensions(for img: NSImage) -> CGSize {
        if let w = explicitWidth, let h = explicitHeight {
            return CGSize(width: w, height: h)
        }
        let target = boundingSize ?? 18
        let rep = img.representations.first
        let iw = CGFloat(rep?.pixelsWide ?? Int(max(1, img.size.width)))
        let ih = CGFloat(rep?.pixelsHigh ?? Int(max(1, img.size.height)))
        guard iw > 0, ih > 0 else {
            return CGSize(width: target, height: target)
        }
        let scale = target / max(iw, ih)
        let w = max(1, (iw * scale * 2).rounded() / 2)
        let h = max(1, (ih * scale * 2).rounded() / 2)
        return CGSize(width: w, height: h)
    }
}

/// Horizontally repeating nearest-neighbor strip supporting both square and non-square tiles.
public struct PeakmonTiledPixelStrip: View {
    let tileName: String
    let tileWidth: CGFloat
    let tileHeight: CGFloat
    let height: CGFloat
    let flipY: Bool

    public init(
        tileName: String,
        tileSize: CGFloat = 36,
        height: CGFloat = 36,
        flipY: Bool = false,
    ) {
        self.tileName = tileName
        self.tileWidth = tileSize
        self.tileHeight = tileSize
        self.height = height
        self.flipY = flipY
    }

    public init(
        tileName: String,
        tileWidth: CGFloat,
        tileHeight: CGFloat,
        height: CGFloat? = nil,
        flipY: Bool = false,
    ) {
        self.tileName = tileName
        self.tileWidth = tileWidth
        self.tileHeight = tileHeight
        self.height = height ?? tileHeight
        self.flipY = flipY
    }

    public var body: some View {
        if let img = PeakmonThemeAssets.image(tileName) {
            GeometryReader { proxy in
                let count = max(1, Int(ceil(proxy.size.width / max(4, tileWidth))) + 1)
                HStack(spacing: 0) {
                    ForEach(0..<count, id: \.self) { _ in
                        Image(nsImage: img)
                            .interpolation(.none)
                            .resizable()
                            .frame(width: tileWidth, height: tileHeight)
                            .scaleEffect(x: 1, y: flipY ? -1 : 1)
                    }
                }
                .frame(width: proxy.size.width, height: height, alignment: .topLeading)
                .clipped()
            }
            .frame(height: height)
        }
    }
}

/// Vertically repeating nearest-neighbor rail (for sculpted Terraria filigree side borders).
struct PeakmonTiledVerticalRail: View {
    let tileName: String
    let tileWidth: CGFloat
    let tileHeight: CGFloat
    let flipX: Bool

    var body: some View {
        if let img = PeakmonThemeAssets.image(tileName) {
            GeometryReader { proxy in
                let count = max(1, Int(ceil(proxy.size.height / max(4, tileHeight))) + 1)
                VStack(spacing: 0) {
                    ForEach(0..<count, id: \.self) { _ in
                        Image(nsImage: img)
                            .interpolation(.none)
                            .resizable()
                            .frame(width: tileWidth, height: tileHeight)
                            .scaleEffect(x: flipX ? -1 : 1, y: 1)
                    }
                }
                .frame(width: tileWidth, height: proxy.size.height, alignment: .topLeading)
                .clipped()
            }
            .frame(width: tileWidth)
        }
    }
}

/// Seamless 2D tiler with optional phase offset so adjacent cards sample distinct texture regions.
public struct PeakmonTiledPixelCanvas: View {
    let tileName: String
    let tileSize: CGFloat
    let phaseOffset: CGSize
    let smoothInterpolation: Bool

    public init(
        tileName: String,
        tileSize: CGFloat = 128,
        phaseOffset: CGSize = .zero,
        smoothInterpolation: Bool = false,
    ) {
        self.tileName = tileName
        self.tileSize = tileSize
        self.phaseOffset = phaseOffset
        self.smoothInterpolation = smoothInterpolation
    }

    public var body: some View {
        if let img = PeakmonThemeAssets.image(tileName) {
            GeometryReader { proxy in
                let ox = phaseOffset.width.truncatingRemainder(dividingBy: tileSize)
                let oy = phaseOffset.height.truncatingRemainder(dividingBy: tileSize)
                let startX = ox > 0 ? ox - tileSize : ox
                let startY = oy > 0 ? oy - tileSize : oy
                let cols = max(1, Int(ceil((proxy.size.width - startX) / tileSize)) + 1)
                let rows = max(1, Int(ceil((proxy.size.height - startY) / tileSize)) + 1)

                VStack(alignment: .leading, spacing: 0) {
                    ForEach(0..<rows, id: \.self) { _ in
                        HStack(spacing: 0) {
                            ForEach(0..<cols, id: \.self) { _ in
                                Image(nsImage: img)
                                    .interpolation(smoothInterpolation ? .medium : .none)
                                    .resizable()
                                    .frame(width: tileSize, height: tileSize)
                            }
                        }
                    }
                }
                .offset(x: startX, y: startY)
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

// MARK: - Authentic Deckle-Torn Fibrous Aged-Parchment Shape & Surface (Binding of Isaac)

/// Deterministic organic deckle-torn paper polygon with torn notches and hand-cut irregular edges.
public struct IsaacTornParchmentShape: Shape {
    public var seed: Int

    public init(seed: Int = 7) {
        self.seed = seed
    }

    public func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        guard w > 8, h > 8 else { return Path(rect) }

        let s = ((seed % 10_007) + 10_007) % 10_007
        let topNotchX = w * (0.34 + CGFloat(s % 5) * 0.08)
        let botNotchX = w * (0.62 - CGFloat((s / 3) % 4) * 0.09)
        let rightTearY = h * (0.44 + CGFloat((s / 7) % 3) * 0.11)

        var p = Path()
        p.move(to: CGPoint(x: rect.minX + 1.5, y: rect.minY + 2.0))
        // Top torn edge with slight wave + V-tear notch
        p.addLine(to: CGPoint(x: rect.minX + topNotchX - 3.5, y: rect.minY + 0.8))
        p.addLine(to: CGPoint(x: rect.minX + topNotchX, y: rect.minY + 3.6))
        p.addLine(to: CGPoint(x: rect.minX + topNotchX + 3.0, y: rect.minY + 1.0))
        p.addLine(to: CGPoint(x: rect.maxX - 2.5, y: rect.minY + 1.8))
        // Right deckle edge with ragged tear
        p.addLine(to: CGPoint(x: rect.maxX - 1.0, y: rect.minY + rightTearY - 3.2))
        p.addLine(to: CGPoint(x: rect.maxX - 4.2, y: rect.minY + rightTearY))
        p.addLine(to: CGPoint(x: rect.maxX - 1.2, y: rect.minY + rightTearY + 3.0))
        p.addLine(to: CGPoint(x: rect.maxX - 2.2, y: rect.maxY - 2.2))
        // Bottom torn edge
        p.addLine(to: CGPoint(x: rect.minX + botNotchX + 3.5, y: rect.maxY - 1.0))
        p.addLine(to: CGPoint(x: rect.minX + botNotchX, y: rect.maxY - 3.8))
        p.addLine(to: CGPoint(x: rect.minX + botNotchX - 3.0, y: rect.maxY - 1.2))
        p.addLine(to: CGPoint(x: rect.minX + 2.0, y: rect.maxY - 1.8))
        // Left hand-cut edge
        p.addLine(to: CGPoint(x: rect.minX + 0.8, y: rect.minY + h * 0.56))
        p.addLine(to: CGPoint(x: rect.minX + 2.6, y: rect.minY + h * 0.42))
        p.closeSubpath()
        return p
    }
}

/// Real crumpled fibrous aged-parchment scrap backed by `isaac_parchment_tex.png`,
/// burnt sepia inner rim, thick hand-drawn black ink outline, and cellar drop shadow!
public struct IsaacParchmentSurface: View {
    public let seed: Int

    public init(seed: Int = 7) {
        self.seed = seed
    }

    public var body: some View {
        let safeSeed = ((seed % 10_007) + 10_007) % 10_007
        let shape = IsaacTornParchmentShape(seed: safeSeed)
        let ink = Color(red: 0.07, green: 0.04, blue: 0.04)
        let burntSepia = Color(red: 0.50, green: 0.37, blue: 0.23)
        let phase = CGSize(
            width: -CGFloat((safeSeed * 37) % 140),
            height: -CGFloat((safeSeed * 53) % 140),
        )

        ZStack {
            // Hard diagonal shadow onto cellar stone slab
            shape
                .fill(Color.black.opacity(0.55))
                .offset(x: 2.5, y: 3.0)

            // Real fibrous crumpled tea-stained parchment texture
            ZStack {
                Color(red: 0.86, green: 0.78, blue: 0.64)
                PeakmonTiledPixelCanvas(
                    tileName: "isaac_parchment_tex",
                    tileSize: 150,
                    phaseOffset: phase,
                    smoothInterpolation: true,
                )
            }
            .clipShape(shape)

            // Burnt sepia aged edge & top paper highlight
            shape
                .stroke(burntSepia.opacity(0.48), lineWidth: 3.2)
                .clipShape(shape)

            // Thick hand-inked outer contour
            shape
                .stroke(ink, lineWidth: 2.2)
        }
        .allowsHitTesting(false)
    }
}

/// Signature Binding of Isaac torn aged-parchment title scrap (`[CPU]`, `[MEMORY]`, `[PROCESSES]`, …)
public struct IsaacParchmentTag: View {
    let title: String
    let systemImage: String
    let tint: Color

    public init(title: String, systemImage: String, tint: Color) {
        self.title = title
        self.systemImage = systemImage
        self.tint = tint
    }

    private var seed: Int {
        title.unicodeScalars.reduce(13) { (($0 * 31) + Int($1.value)) % 10_007 }
    }

    public var body: some View {
        HStack(spacing: 6) {
            ZStack {
                Rectangle()
                    .fill(Color(red: 0.20, green: 0.15, blue: 0.13))
                Rectangle()
                    .strokeBorder(Color(red: 0.06, green: 0.04, blue: 0.04), lineWidth: 1.5)
                Image(systemName: systemImage)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(tint)
            }
            .frame(width: 16, height: 16)

            Text(LocalizedStringKey(title))
                .font(.peakmonPixel(size: 11))
                .tracking(0.5)
                .textCase(.uppercase)
                .foregroundStyle(Color(red: 0.13, green: 0.08, blue: 0.06))
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .background {
            IsaacParchmentSurface(seed: seed)
        }
    }
}

// MARK: - Reusable Stylized Chart / Hover Tooltip Surface Chrome

public struct PeakmonChartTooltipSurface<Content: View>: View {
    @Environment(\.peakmonTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        switch theme {
        case .liquidGlass:
            content
                .padding(.horizontal, 11)
                .padding(.vertical, 9)
                .background(.regularMaterial, in: .rect(cornerRadius: 9))
                .overlay {
                    RoundedRectangle(cornerRadius: 9)
                        .stroke(Color.gray.opacity(0.24), lineWidth: 0.5)
                }

        case .minecraft:
            // Authentic Minecraft Enchanted Obsidian-Violet Item Tooltip!
            content
                .environment(\.colorScheme, .dark)
                .padding(.horizontal, 11)
                .padding(.vertical, 9)
                .background {
                    ZStack {
                        Rectangle()
                            .fill(Color(red: 0.07, green: 0.02, blue: 0.09).opacity(0.95))
                        Rectangle()
                            .strokeBorder(Color(red: 0.03, green: 0.01, blue: 0.04), lineWidth: 2)
                        Rectangle()
                            .inset(by: 2)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.42, green: 0.16, blue: 0.92),
                                        Color(red: 0.24, green: 0.08, blue: 0.62),
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom,
                                ),
                                lineWidth: 1.5,
                            )
                    }
                    .shadow(color: .black.opacity(0.65), radius: 0, x: 3, y: 3)
                }

        case .terraria:
            // Authentic Terraria Royal Gilded Sapphire Tooltip!
            content
                .environment(\.colorScheme, .dark)
                .padding(.horizontal, 11)
                .padding(.vertical, 9)
                .background {
                    ZStack {
                        Rectangle()
                            .fill(Color(red: 0.08, green: 0.12, blue: 0.29).opacity(0.96))
                        Rectangle()
                            .strokeBorder(Color(red: 0.04, green: 0.03, blue: 0.10), lineWidth: 2)
                        Rectangle()
                            .inset(by: 2)
                            .strokeBorder(Color(red: 0.96, green: 0.78, blue: 0.30), lineWidth: 1.5)
                    }
                    .shadow(color: .black.opacity(0.65), radius: 0, x: 3, y: 3)
                }

        case .isaac:
            // Crumpled Aged Parchment Scrap Tooltip with Dark Ink Typography!
            content
                .environment(\.colorScheme, .light)
                .padding(.horizontal, 13)
                .padding(.vertical, 10)
                .background {
                    IsaacParchmentSurface(seed: 42)
                }

        case .metro:
            let isDark = colorScheme == .dark
            content
                .padding(.horizontal, 11)
                .padding(.vertical, 9)
                .background(isDark ? Color(red: 0.12, green: 0.12, blue: 0.13) : Color.white)
                .overlay {
                    Rectangle()
                        .strokeBorder(Color(hex: "#0078D7") ?? .blue, lineWidth: 1.5)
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
                Color(red: 0.09, green: 0.09, blue: 0.11)
                PeakmonTiledPixelCanvas(tileName: "mc_wall_tile", tileSize: 160)

                GeometryReader { proxy in
                    let w = proxy.size.width
                    let h = proxy.size.height
                    ZStack {
                        RadialGradient(
                            colors: [
                                Color(red: 1.0, green: 0.64, blue: 0.18).opacity(0.26),
                                Color(red: 0.95, green: 0.42, blue: 0.08).opacity(0.09),
                                .clear,
                            ],
                            center: UnitPoint(x: max(0.14, 0.5 - 240.0 / max(w, 600)), y: 0.04),
                            startRadius: 4,
                            endRadius: 230,
                        )
                        RadialGradient(
                            colors: [
                                Color(red: 1.0, green: 0.64, blue: 0.18).opacity(0.26),
                                Color(red: 0.95, green: 0.42, blue: 0.08).opacity(0.09),
                                .clear,
                            ],
                            center: UnitPoint(x: min(0.86, 0.5 + 240.0 / max(w, 600)), y: 0.04),
                            startRadius: 4,
                            endRadius: 230,
                        )
                        RadialGradient(
                            colors: [.clear, Color.black.opacity(0.44)],
                            center: .center,
                            startRadius: min(w, h) * 0.30,
                            endRadius: max(w, h) * 0.78,
                        )
                    }
                }
            }
            .ignoresSafeArea()

        case .terraria:
            GeometryReader { proxy in
                let w = proxy.size.width
                let h = proxy.size.height
                let skyH = min(180, max(42, (h * 0.44).rounded()))
                let skyTileW = (skyH * (274.0 / 180.0)).rounded()
                let shadowH = min(22, max(6, skyH * 0.12))

                ZStack(alignment: .top) {
                    Color(red: 0.05, green: 0.05, blue: 0.13)

                    // Deep Twilight Cavern Bricks & Cyan Crystal Veins
                    PeakmonTiledPixelCanvas(tileName: "tr_wall_tile", tileSize: 192)

                    // Top Midnight Starry Sky + Pine Silhouettes + Glowing Cyan Mushrooms + Mossy Horizon!
                    VStack(spacing: 0) {
                        ZStack(alignment: .topTrailing) {
                            PeakmonTiledPixelStrip(
                                tileName: "tr_sky_biome",
                                tileWidth: skyTileW,
                                tileHeight: skyH,
                                height: skyH,
                            )

                            // Glowing Pixel Crescent Moon on wide main-window canvases (clear of narrow popover status text)
                            if w >= 640, h >= 220 {
                                PeakmonPixelSprite("tr_moon", size: 34)
                                    .padding(.top, 18)
                                    .padding(.trailing, 96)
                            }
                        }
                        LinearGradient(
                            colors: [Color.black.opacity(0.58), .clear],
                            startPoint: .top,
                            endPoint: .bottom,
                        )
                        .frame(height: shadowH)
                        Spacer(minLength: 0)
                    }

                    // Ambient Bioluminescent Cyan Mushroom & Dungeon Torch Glow Pools
                    if w >= 320, h >= 220 {
                        ZStack {
                            RadialGradient(
                                colors: [Color(red: 0.18, green: 0.88, blue: 1.0).opacity(0.18), .clear],
                                center: UnitPoint(x: 0.04, y: 0.42),
                                startRadius: 8,
                                endRadius: 240,
                            )
                            RadialGradient(
                                colors: [Color(red: 1.0, green: 0.65, blue: 0.20).opacity(0.16), .clear],
                                center: UnitPoint(x: 0.97, y: 0.56),
                                startRadius: 8,
                                endRadius: 210,
                            )
                            PeakmonPixelSprite("mc_torch", size: 28)
                                .position(x: 11, y: h * 0.56)
                            PeakmonPixelSprite("mc_torch", size: 28, flipX: true)
                                .position(x: max(20, w - 11), y: h * 0.56)
                        }
                    }
                }
            }
            .ignoresSafeArea()

        case .isaac:
            GeometryReader { proxy in
                let w = proxy.size.width
                let h = proxy.size.height
                let wallH = min(84, max(30, (h * 0.34).rounded()))
                let wallTileH = max(34, (wallH * (92.0 / 84.0)).rounded())
                let wallTileW = (wallTileH * (256.0 / 92.0)).rounded()
                let shadowH = min(22, max(6, wallH * 0.24))

                ZStack(alignment: .top) {
                    Color(red: 0.13, green: 0.09, blue: 0.07)

                    // Seamless Hand-Inked Weathered Basement Wooden Floorboards & Iron Nails
                    PeakmonTiledPixelCanvas(
                        tileName: "isaac_wall_tile",
                        tileSize: 192,
                        smoothInterpolation: true,
                    )

                    // Upper 3D Basement Stone Masonry Wall + Overhanging Cornice Molding + Deep Cast Shadow!
                    VStack(spacing: 0) {
                        PeakmonTiledPixelStrip(
                            tileName: "isaac_wall_top",
                            tileWidth: wallTileW,
                            tileHeight: wallTileH,
                            height: wallH,
                        )
                        LinearGradient(
                            colors: [Color.black.opacity(0.72), Color.black.opacity(0.28), .clear],
                            startPoint: .top,
                            endPoint: .bottom,
                        )
                        .frame(height: shadowH)
                        Spacer(minLength: 0)
                    }

                    // Eerie Blue Soul Fire illumination along left & right cellar walls + heavy Basement shadow vignette!
                    if w >= 320, h >= 220 {
                        ZStack {
                            RadialGradient(
                                colors: [
                                    Color(red: 0.22, green: 0.74, blue: 1.0).opacity(0.32),
                                    Color(red: 0.14, green: 0.44, blue: 0.88).opacity(0.12),
                                    .clear,
                                ],
                                center: UnitPoint(x: 0.015, y: 0.32),
                                startRadius: 4,
                                endRadius: 175,
                            )
                            RadialGradient(
                                colors: [
                                    Color(red: 0.22, green: 0.74, blue: 1.0).opacity(0.32),
                                    Color(red: 0.14, green: 0.44, blue: 0.88).opacity(0.12),
                                    .clear,
                                ],
                                center: UnitPoint(x: 0.985, y: 0.32),
                                startRadius: 4,
                                endRadius: 175,
                            )
                            RadialGradient(
                                colors: [
                                    Color(red: 0.22, green: 0.74, blue: 1.0).opacity(0.26),
                                    .clear,
                                ],
                                center: UnitPoint(x: 0.015, y: 0.80),
                                startRadius: 4,
                                endRadius: 155,
                            )
                            RadialGradient(
                                colors: [
                                    Color(red: 0.22, green: 0.74, blue: 1.0).opacity(0.26),
                                    .clear,
                                ],
                                center: UnitPoint(x: 0.985, y: 0.80),
                                startRadius: 4,
                                endRadius: 155,
                            )

                            PeakmonPixelSprite("isaac_blue_fire", width: 26, height: 30)
                                .position(x: 13, y: h * 0.32)
                            PeakmonPixelSprite("isaac_blue_fire", width: 26, height: 30, flipX: true)
                                .position(x: max(20, w - 13), y: h * 0.32)
                            PeakmonPixelSprite("isaac_blue_fire", width: 26, height: 30)
                                .position(x: 13, y: h * 0.80)
                            PeakmonPixelSprite("isaac_blue_fire", width: 26, height: 30, flipX: true)
                                .position(x: max(20, w - 13), y: h * 0.80)

                            if w >= 640 {
                                PeakmonPixelSprite("isaac_cobweb", size: 52, flipX: true)
                                    .opacity(0.85)
                                    .position(x: 118, y: 42)
                                PeakmonPixelSprite("isaac_cobweb", size: 52)
                                    .opacity(0.85)
                                    .position(x: max(140, w - 118), y: 42)
                            }

                            RadialGradient(
                                colors: [.clear, Color.black.opacity(0.50)],
                                center: .center,
                                startRadius: min(w, h) * 0.30,
                                endRadius: max(w, h) * 0.78,
                            )
                        }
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
        let rimStone = Color(red: 0.44, green: 0.45, blue: 0.47)
        let highlight = Color.white.opacity(0.34)
        let shadow = Color.black.opacity(0.60)

        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            let headerH: CGFloat = h < 100 ? 22 : (h < 175 ? 30 : 38)
            let capSize: CGFloat = min(w, h) < 100 ? 10 : 13

            ZStack(alignment: .top) {
                // 3D Chiseled Stone Outer Frame
                Rectangle()
                    .fill(rimStone)

                // Solid Carved Block Slab + Authentic Voxel Stone Speckle/Crack Grain!
                ZStack {
                    Rectangle()
                        .fill(bodyColor)
                    PeakmonTiledPixelCanvas(
                        tileName: "mc_slab_grain",
                        tileSize: 128,
                        phaseOffset: role.texturePhaseOffset,
                    )
                    // Inner slab 3D bevel (subtle top/left catchlight, bottom/right recess)
                    Canvas { context, size in
                        guard size.width > 8, size.height > 8 else { return }
                        context.fill(Path(CGRect(x: 0, y: 0, width: size.width, height: 1.5)), with: .color(Color.white.opacity(0.14)))
                        context.fill(Path(CGRect(x: 0, y: 0, width: 1.5, height: size.height)), with: .color(Color.white.opacity(0.12)))
                        context.fill(Path(CGRect(x: 0, y: size.height - 2, width: size.width, height: 2)), with: .color(Color.black.opacity(0.36)))
                        context.fill(Path(CGRect(x: size.width - 2, y: 0, width: 2, height: size.height)), with: .color(Color.black.opacity(0.36)))
                    }
                }
                .padding(4.5)

                // Lush 32x32 Voxel Block Material Header Strip + Cast Shadow onto Slab!
                if showsHeaderStrip, h >= 64 {
                    VStack(spacing: 0) {
                        PeakmonTiledPixelStrip(
                            tileName: role.minecraftHeaderTile,
                            tileSize: headerH,
                            height: headerH,
                        )
                        Rectangle()
                            .fill(Color.black.opacity(0.75))
                            .frame(height: 2)
                        LinearGradient(
                            colors: [Color.black.opacity(0.38), .clear],
                            startPoint: .top,
                            endPoint: .bottom,
                        )
                        .frame(height: h < 120 ? 3 : 5)
                    }
                    .padding(4.5)
                }
            }
            .overlay(alignment: .topTrailing) {
                if showsHeaderStrip, (role == .memory || role == .disk), w >= 380, h >= 180 {
                    PeakmonPixelSprite("mc_tile_chiseled", size: 32)
                        .overlay {
                            Rectangle().strokeBorder(Color.black.opacity(0.78), lineWidth: 1.5)
                        }
                        .padding(.top, 7.5)
                        .padding(.trailing, 16)
                }
            }
            .overlay {
                Canvas { context, _ in
                    guard w > 10, h > 10 else { return }
                    let p: CGFloat = 2.5
                    context.fill(Path(CGRect(x: 2, y: 2, width: w - 4, height: p)), with: .color(highlight))
                    context.fill(Path(CGRect(x: 2, y: 2, width: p, height: h - 4)), with: .color(highlight))
                    context.fill(Path(CGRect(x: 2, y: h - 2 - p, width: w - 4, height: p)), with: .color(shadow))
                    context.fill(Path(CGRect(x: w - 2 - p, y: 2, width: p, height: h - 4)), with: .color(shadow))
                }
                Rectangle()
                    .strokeBorder(borderOuter, lineWidth: 2)
            }
            .overlay(alignment: .topLeading) {
                PeakmonPixelSprite("mc_corner_cap", size: capSize)
            }
            .overlay(alignment: .topTrailing) {
                PeakmonPixelSprite("mc_corner_cap", size: capSize, flipX: true)
            }
            .overlay(alignment: .bottomLeading) {
                PeakmonPixelSprite("mc_corner_cap", size: capSize, flipY: true)
            }
            .overlay(alignment: .bottomTrailing) {
                PeakmonPixelSprite("mc_corner_cap", size: capSize, flipX: true, flipY: true)
            }
        }
        .shadow(color: .black.opacity(0.45), radius: 0, x: 0, y: 3)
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

        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            let cornerSize: CGFloat = min(w, h) < 100 ? 15 : (h < 180 ? 19 : 27)
            let hRailInset = min(20, max(12, cornerSize * 0.75))

            ZStack {
                // Jewel-Tone Royal Plate + Hammered Arcane Grain!
                ZStack {
                    LinearGradient(
                        colors: [grad.top, grad.bottom],
                        startPoint: .top,
                        endPoint: .bottom,
                    )
                    PeakmonTiledPixelCanvas(
                        tileName: "tr_panel_tex",
                        tileSize: 144,
                        phaseOffset: role.texturePhaseOffset,
                    )
                }
                .padding(3)

                // Subtle gilded header divider rule on full-size cards (preserving lush jewel body tone!)
                if role != .banner, h >= 115 {
                    VStack(spacing: 0) {
                        Color.clear.frame(height: 41)
                        Rectangle()
                            .fill(brightGold.opacity(0.24))
                            .frame(height: 1)
                            .padding(.horizontal, 12)
                        Spacer(minLength: 0)
                    }
                }

                // Base Gilded Frame + Sculpted Golden Filigree Scrollwork Rails!
                Rectangle()
                    .strokeBorder(outerInk, lineWidth: 2.5)
                Rectangle()
                    .inset(by: 2.5)
                    .strokeBorder(brightGold, lineWidth: 2.0)
                Rectangle()
                    .inset(by: 4.5)
                    .strokeBorder(antiqueGold.opacity(0.85), lineWidth: 1.0)

                // Top & Bottom Golden Filigree Scrollwork Rails
                if w >= 100, h >= 60 {
                    VStack(spacing: 0) {
                        PeakmonTiledPixelStrip(
                            tileName: "tr_rail_h",
                            tileWidth: 54,
                            tileHeight: 9,
                            height: 9,
                        )
                        .opacity(0.88)
                        .padding(.horizontal, hRailInset)
                        .padding(.top, 1.5)

                        Spacer(minLength: 0)

                        PeakmonTiledPixelStrip(
                            tileName: "tr_rail_h",
                            tileWidth: 54,
                            tileHeight: 9,
                            height: 9,
                            flipY: true,
                        )
                        .opacity(0.88)
                        .padding(.horizontal, hRailInset)
                        .padding(.bottom, 1.5)
                    }
                }

                // Left & Right Golden Filigree Scrollwork Rails
                if w >= 110, h >= 110 {
                    HStack(spacing: 0) {
                        PeakmonTiledVerticalRail(
                            tileName: "tr_rail_v",
                            tileWidth: 9,
                            tileHeight: 54,
                            flipX: false,
                        )
                        .opacity(0.84)
                        .padding(.vertical, 20)
                        .padding(.leading, 1.5)

                        Spacer(minLength: 0)

                        PeakmonTiledVerticalRail(
                            tileName: "tr_rail_v",
                            tileWidth: 9,
                            tileHeight: 54,
                            flipX: true,
                        )
                        .opacity(0.84)
                        .padding(.vertical, 20)
                        .padding(.trailing, 1.5)
                    }
                }
            }
            // 4 Faceted Crimson-Ruby & Golden Scrollwork Corner Medallions!
            .overlay(alignment: .topLeading) {
                PeakmonPixelSprite("tr_corner_tl", size: cornerSize, flipX: false, flipY: false)
            }
            .overlay(alignment: .topTrailing) {
                PeakmonPixelSprite("tr_corner_tl", size: cornerSize, flipX: true, flipY: false)
            }
            .overlay(alignment: .bottomLeading) {
                PeakmonPixelSprite("tr_corner_tl", size: cornerSize, flipX: false, flipY: true)
            }
            .overlay(alignment: .bottomTrailing) {
                PeakmonPixelSprite("tr_corner_tl", size: cornerSize, flipX: true, flipY: true)
            }
        }
        .shadow(color: Color(red: 0.02, green: 0.02, blue: 0.08).opacity(0.55), radius: 0, x: 0, y: 3)
        .allowsHitTesting(false)
    }
}

/// Authentic Binding of Isaac: Repentance Hand-Inked Pitted Stone Slab Card:
///   • Real seamless pitted cracked cellar stone texture (`isaac_slab_tex.png`) with role wash
///   • Thick hand-drawn black ink contour (`#0C0807`) with organic stone-chip cracks
///   • 4 hammered Iron Tack Pins (`isaac_pin`) casting diagonal 3D cellar shadows
///   • Visceral dried blood splatters (`isaac_blood_drip`) & hand-sketched Basement chalk doodles!
struct IsaacPanelChrome: View {
    let role: PeakmonCardRole
    let showsHeaderStrip: Bool

    var body: some View {
        let ink = Color(red: 0.06, green: 0.04, blue: 0.04)
        let topBevel = Color(red: 0.88, green: 0.80, blue: 0.72).opacity(0.18)
        let bottomShadow = Color.black.opacity(0.52)

        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            let isCompact = min(w, h) < 100
            let pinSize: CGFloat = isCompact ? 11 : 15
            let pinPad: CGFloat = isCompact ? 3.5 : 5
            let showsCardDoodles = w >= 240 && w < 620 && h >= 180

            ZStack {
                // Real Pitted Cracked Basement Stone Slab Texture + Subtle Role Wash!
                ZStack {
                    Color(red: 0.27, green: 0.24, blue: 0.22)
                    PeakmonTiledPixelCanvas(
                        tileName: "isaac_slab_tex",
                        tileSize: 256,
                        phaseOffset: role.texturePhaseOffset,
                        smoothInterpolation: true,
                    )
                    Rectangle()
                        .fill(role.isaacSlateWash)
                    // Soft stone-edge vignette giving each slab 3D pillowed stone volume
                    RadialGradient(
                        colors: [.clear, Color.black.opacity(0.26)],
                        center: .center,
                        startRadius: 60,
                        endRadius: 320,
                    )
                }
                .padding(2.5)

                // Subtle hand-scratched divider line below header (no hollow black box!)
                if showsHeaderStrip, role != .banner, h >= 120 {
                    VStack(spacing: 0) {
                        Color.clear.frame(height: 44)
                        Rectangle()
                            .fill(Color.black.opacity(0.32))
                            .frame(height: 1.5)
                            .padding(.horizontal, 14)
                        Rectangle()
                            .fill(Color.white.opacity(0.06))
                            .frame(height: 1)
                            .padding(.horizontal, 14)
                        Spacer(minLength: 0)
                    }
                }

                // Hand-inked 3pt border bevels & organic stone-chip cracks notched into edges
                Canvas { context, _ in
                    guard w > 16, h > 16 else { return }
                    context.fill(Path(CGRect(x: 3, y: 3, width: w - 6, height: 2.2)), with: .color(topBevel))
                    context.fill(Path(CGRect(x: 3, y: 3, width: 2.2, height: h - 6)), with: .color(topBevel))
                    context.fill(Path(CGRect(x: 3, y: h - 5.5, width: w - 6, height: 2.8)), with: .color(bottomShadow))
                    context.fill(Path(CGRect(x: w - 5.5, y: 3, width: 2.8, height: h - 6)), with: .color(bottomShadow))

                    for frac in [0.27, 0.66] {
                        let cx = w * frac
                        context.fill(Path(CGRect(x: cx, y: 0, width: 5, height: 4.5)), with: .color(ink))
                        context.fill(Path(CGRect(x: cx + 1.5, y: 4.5, width: 2, height: 5)), with: .color(ink.opacity(0.75)))
                        let bx = w * (1.0 - frac * 0.84)
                        context.fill(Path(CGRect(x: bx, y: h - 4.5, width: 5, height: 4.5)), with: .color(ink))
                    }
                    context.fill(Path(CGRect(x: 0, y: h * 0.52, width: 4.5, height: 4)), with: .color(ink))
                    context.fill(Path(CGRect(x: w - 4.5, y: h * 0.44, width: 4.5, height: 4)), with: .color(ink))
                }

                Rectangle()
                    .strokeBorder(ink, lineWidth: isCompact ? 2.2 : 3)
            }
            // Visceral Dried Blood Splatters along stone slab edges (CPU, GPU, Power)
            .overlay(alignment: .topTrailing) {
                if (role == .cpu || role == .power || role == .gpu), w >= 220, h >= 150 {
                    PeakmonPixelSprite("isaac_blood_drip", width: 44, height: 18)
                        .padding(.top, 3)
                        .padding(.trailing, role == .gpu ? 68 : 52)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if (role == .gpu || role == .cpu), w >= 220, h >= 170 {
                    PeakmonPixelSprite("isaac_blood_drip", width: 40, height: 16, flipX: true, flipY: true)
                        .padding(.bottom, 3)
                        .padding(.trailing, 46)
                }
            }
            // Hand-sketched Basement Chalk Doodles & Critters on 2-column Dashboard cards!
            .overlay(alignment: .topTrailing) {
                if showsCardDoodles {
                    if role == .disk {
                        PeakmonPixelSprite("isaac_cobweb", size: 46)
                            .padding(3)
                    } else if role == .memory {
                        PeakmonPixelSprite("isaac_doodle_face", size: 38)
                            .opacity(0.88)
                            .padding(.top, 52)
                            .padding(.trailing, 18)
                    } else if role == .gpu {
                        PeakmonPixelSprite("isaac_fly", size: 22)
                            .padding(.top, 54)
                            .padding(.trailing, 26)
                    }
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if showsCardDoodles {
                    if role == .gpu {
                        PeakmonPixelSprite("isaac_doodle_pentagram", size: 44)
                            .opacity(0.88)
                            .padding(.bottom, 34)
                            .padding(.trailing, 16)
                    } else if role == .disk {
                        PeakmonPixelSprite("isaac_doodle_eye", size: 38)
                            .opacity(0.88)
                            .padding(.bottom, 58)
                            .padding(.trailing, 18)
                    } else if role == .power {
                        PeakmonPixelSprite("isaac_doodle_bone", size: 26)
                            .opacity(0.85)
                            .rotationEffect(.degrees(-22))
                            .padding(.bottom, 18)
                            .padding(.trailing, 58)
                    } else if role == .network {
                        PeakmonPixelSprite("isaac_doodle_face", size: 34)
                            .opacity(0.85)
                            .padding(.bottom, 16)
                            .padding(.trailing, 16)
                    }
                }
            }
            // 4 Hammered Iron Tack Nail Pins with 3D Diagonal Cast Shadows!
            .overlay(alignment: .topLeading) {
                isaacShadowedPin(size: pinSize).padding(pinPad)
            }
            .overlay(alignment: .topTrailing) {
                isaacShadowedPin(size: pinSize).padding(pinPad)
            }
            .overlay(alignment: .bottomLeading) {
                isaacShadowedPin(size: pinSize).padding(pinPad)
            }
            .overlay(alignment: .bottomTrailing) {
                isaacShadowedPin(size: pinSize).padding(pinPad)
            }
        }
        .shadow(color: .black.opacity(0.55), radius: 0, x: 0, y: 3.5)
        .allowsHitTesting(false)
    }

    private func isaacShadowedPin(size: CGFloat) -> some View {
        ZStack {
            Circle()
                .fill(Color.black.opacity(0.55))
                .frame(width: size * 0.8, height: size * 0.8)
                .offset(x: 2, y: 2.5)
            PeakmonPixelSprite("isaac_pin", size: size)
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
                .frame(width: boxSize + 2, height: boxSize + 2)

        case .terraria:
            let gold = Color(red: 0.94, green: 0.75, blue: 0.30)
            if let sprite = resolvedRole.terrariaSpriteName,
               PeakmonThemeAssets.image(sprite) != nil
            {
                PeakmonPixelSprite(sprite, size: boxSize + 2)
                    .frame(width: boxSize + 2, height: boxSize + 2)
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
                .frame(width: boxSize + 3, height: boxSize + 3)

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
