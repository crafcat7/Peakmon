//
//  PeakmonTheme.swift
//  PeakmonUI
//
//  High-craft stylized visual theme engine for Peakmon:
//    • liquidGlass — Native macOS translucent glass & continuous curves
//    • minecraft   — Non-repeating staggered mossy deepslate wall + torchlight,
//                    stepped voxel-notched 3D block slabs with stochastic stone grain,
//                    32x32 voxel material headers, and PeakmonPixel.ttf typography
//    • terraria    — Midnight starry pine & glowing cyan mushroom cavern horizon + moon,
//                    chamfered arcane jewel-tone plates with protruding ruby-gold corner
//                    medallions, golden filigree rails, and crest clasps
//    • isaac       — The Binding of Isaac: Repentance 3D stone masonry cornice & staggered
//                    basement floorboards + blue soul fires, organically chipped hand-inked
//                    monolithic basalt slabs, real fibrous deckle-torn aged parchment scraps,
//                    stained graph-ledger chart vellum, and D6 / Brimstone / Tear HUD
//    • metro       — Authentic Windows 8 / Windows Phone 8.1 full-bleed vibrant Live Tiles,
//                    frameless lowercase Panorama Pivot header, ultra-thin white Swiss
//                    numerals, and 2pt rectangular wireframe controls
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

    /// Stylized themes (including authentic Windows 8 / Windows Phone Metro Start Screen)
    /// lock onto a dark world canvas so full-bleed Live Tiles and dungeon worlds shine.
    public var usesDarkWorldCanvas: Bool {
        self != .liquidGlass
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
                Color(hex: "#603CBA") ?? .purple,
                Color(hex: "#009E9C") ?? .teal,
                Color(hex: "#D24726") ?? .orange,
            ]
        }
    }

    public func primaryAccent(for _: ColorScheme) -> Color {
        switch self {
        case .liquidGlass:
            .accentColor
        case .minecraft:
            Color(hex: "#66EE33") ?? .green
        case .terraria:
            Color(hex: "#F5C84C") ?? .yellow
        case .isaac:
            Color(hex: "#E0363C") ?? .red
        case .metro:
            Color(hex: "#0078D7") ?? .blue
        }
    }

    public func slotHex(for slotRawValue: String, colorScheme _: ColorScheme = .dark) -> String? {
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
            case "memory": "#603CBA"
            case "gpu": "#009E9C"
            case "battery": "#60A917"
            case "disk": "#008200"
            case "network": "#B80066"
            case "power": "#C84624"
            case "processes": "#D24726"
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

    public var roleSeed: Int {
        switch self {
        case .cpu: 101
        case .memory: 211
        case .gpu: 307
        case .power: 409
        case .disk: 503
        case .network: 607
        case .battery: 709
        case .processes: 811
        case .banner: 907
        case .generic: 997
        }
    }

    /// Authentic Windows 8 / Windows Phone 8.1 Start Screen full-bleed Live Tile colors!
    public var metroLiveTileColor: Color? {
        switch self {
        case .cpu: Color(hex: "#0078D7")
        case .memory: Color(hex: "#603CBA")
        case .gpu: Color(hex: "#009391")
        case .power: Color(hex: "#C84624")
        case .battery: Color(hex: "#4E8E14")
        case .network: Color(hex: "#B80066")
        case .disk: Color(hex: "#007E00")
        case .processes, .banner, .generic: nil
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

    public var isaacSlateWash: Color {
        switch self {
        case .cpu: Color(red: 0.34, green: 0.28, blue: 0.25).opacity(0.20)
        case .memory: Color(red: 0.28, green: 0.27, blue: 0.31).opacity(0.18)
        case .gpu: Color(red: 0.36, green: 0.23, blue: 0.23).opacity(0.21)
        case .power, .battery: Color(red: 0.30, green: 0.28, blue: 0.24).opacity(0.18)
        case .network: Color(red: 0.24, green: 0.28, blue: 0.26).opacity(0.18)
        case .disk: Color(red: 0.33, green: 0.28, blue: 0.22).opacity(0.20)
        case .banner, .processes, .generic: Color(red: 0.30, green: 0.26, blue: 0.24).opacity(0.18)
        }
    }

    public var texturePhaseOffset: CGSize {
        switch self {
        case .cpu: CGSize(width: 0, height: 0)
        case .memory: CGSize(width: -118, height: -74)
        case .gpu: CGSize(width: -234, height: -152)
        case .power: CGSize(width: -86, height: -262)
        case .network: CGSize(width: -198, height: -58)
        case .disk: CGSize(width: -316, height: -194)
        case .battery: CGSize(width: -144, height: -114)
        case .processes: CGSize(width: -272, height: -88)
        case .banner: CGSize(width: -64, height: -186)
        case .generic: CGSize(width: -46, height: -128)
        }
    }
}

private struct PeakmonThemeEnvironmentKey: EnvironmentKey {
    static let defaultValue: PeakmonTheme = .default
}

private struct PeakmonCardRoleEnvironmentKey: EnvironmentKey {
    static let defaultValue: PeakmonCardRole = .generic
}

private struct PeakmonMetroLiveTileEnvironmentKey: EnvironmentKey {
    static let defaultValue: Bool = false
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

    var peakmonMetroIsLiveTile: Bool {
        get { self[PeakmonMetroLiveTileEnvironmentKey.self] }
        set { self[PeakmonMetroLiveTileEnvironmentKey.self] = newValue }
    }
}

// MARK: - Pixel Art Asset Cache, Embedded Pixel Font & Aspect-Safe Nearest-Neighbor Primitives

@MainActor
public enum PeakmonThemeAssets {
    private static var cache: [String: NSImage] = [:]
    private static var cgCache: [String: CGImage] = [:]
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

    public static func cgImage(_ name: String) -> CGImage? {
        if let cached = cgCache[name] {
            return cached
        }
        guard let nsImg = image(name),
              let cg = nsImg.cgImage(forProposedRect: nil, context: nil, hints: nil)
        else {
            return nil
        }
        cgCache[name] = cg
        return cg
    }

    /// Draws a `CGImage` upright inside a top-left-flipped SwiftUI `Canvas` `CGContext`.
    public static func drawTile(
        _ cgImage: CGImage,
        in cg: CGContext,
        rect: CGRect,
        flipX: Bool = false,
        flipY: Bool = false,
    ) {
        cg.saveGState()
        cg.translateBy(x: rect.midX, y: rect.midY)
        cg.scaleBy(x: flipX ? -1 : 1, y: flipY ? 1 : -1)
        cg.draw(
            cgImage,
            in: CGRect(
                x: -rect.width * 0.5,
                y: -rect.height * 0.5,
                width: rect.width,
                height: rect.height,
            ),
        )
        cg.restoreGState()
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

/// Nearest-neighbor pixel-art sprite view preserving native pixel aspect ratio.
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

/// Single-layer CoreGraphics-backed horizontal pixel strip (1 CALayer instead of N ForEach Image views).
public struct PeakmonTiledPixelStrip: View, Equatable {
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
        let cgImg = PeakmonThemeAssets.cgImage(tileName)
        let tw = tileWidth.isFinite ? max(4, tileWidth) : 36
        let th = tileHeight.isFinite ? max(4, tileHeight) : 36
        let flipped = flipY

        Canvas(rendersAsynchronously: false) { context, size in
            guard let cgImg,
                  size.width.isFinite,
                  size.height.isFinite,
                  size.width > 0,
                  size.height > 0,
                  size.width <= 16_384,
                  size.height <= 16_384
            else { return }
            context.withCGContext { cg in
                cg.interpolationQuality = .none
                cg.clip(to: CGRect(origin: .zero, size: size))
                var x: CGFloat = 0
                while x < size.width {
                    PeakmonThemeAssets.drawTile(
                        cgImg,
                        in: cg,
                        rect: CGRect(x: x, y: 0, width: tw, height: th),
                        flipY: flipped,
                    )
                    x += tw
                }
            }
        }
        .frame(height: height)
    }
}

/// Single-layer CoreGraphics-backed vertical pixel rail (1 CALayer instead of N ForEach Image views).
struct PeakmonTiledVerticalRail: View, Equatable {
    let tileName: String
    let tileWidth: CGFloat
    let tileHeight: CGFloat
    let flipX: Bool

    var body: some View {
        let cgImg = PeakmonThemeAssets.cgImage(tileName)
        let tw = tileWidth.isFinite ? max(4, tileWidth) : 9
        let th = tileHeight.isFinite ? max(4, tileHeight) : 54
        let flipped = flipX

        Canvas(rendersAsynchronously: false) { context, size in
            guard let cgImg,
                  size.width.isFinite,
                  size.height.isFinite,
                  size.width > 0,
                  size.height > 0,
                  size.width <= 16_384,
                  size.height <= 16_384
            else { return }
            context.withCGContext { cg in
                cg.interpolationQuality = .none
                cg.clip(to: CGRect(origin: .zero, size: size))
                var y: CGFloat = 0
                while y < size.height {
                    PeakmonThemeAssets.drawTile(
                        cgImg,
                        in: cg,
                        rect: CGRect(x: 0, y: y, width: tw, height: th),
                        flipX: flipped,
                    )
                    y += th
                }
            }
        }
        .frame(width: tileWidth)
    }
}

/// Single-layer CoreGraphics-backed non-repeating 2D tiler (1 CALayer instead of rows*cols Image views!):
///   • `stochasticFlips`: deterministic Wang-hashed `(flipX, flipY)` per cell
///   • `staggerRows`: prime-step horizontal offset per row so floorboards & bricks never stack seams vertically!
public struct PeakmonTiledPixelCanvas: View, Equatable {
    let tileName: String
    let tileSize: CGFloat
    let phaseOffset: CGSize
    let smoothInterpolation: Bool
    let stochasticFlips: Bool
    let staggerRows: Bool
    let seed: Int

    public init(
        tileName: String,
        tileSize: CGFloat = 128,
        phaseOffset: CGSize = .zero,
        smoothInterpolation: Bool = false,
        stochasticFlips: Bool = false,
        staggerRows: Bool = false,
        seed: Int = 17,
    ) {
        self.tileName = tileName
        self.tileSize = tileSize
        self.phaseOffset = phaseOffset
        self.smoothInterpolation = smoothInterpolation
        self.stochasticFlips = stochasticFlips
        self.staggerRows = staggerRows
        self.seed = seed
    }

    private static func cellHash(row: Int, col: Int, seed: Int) -> Int {
        var x = (row &* 73_856_093) ^ (col &* 19_349_663) ^ (seed &* 83_492_791)
        x = ((x >> 16) ^ x) &* 0x45D9F3B
        x = (x >> 16) ^ x
        return x & 0x7FFF_FFFF
    }

    public var body: some View {
        let cgImg = PeakmonThemeAssets.cgImage(tileName)
        let ts = tileSize.isFinite ? max(8, tileSize) : 128
        let phase = phaseOffset
        let smooth = smoothInterpolation
        let flips = stochasticFlips
        let stagger = staggerRows
        let s = seed

        Canvas(rendersAsynchronously: false) { context, size in
            guard let cgImg,
                  size.width.isFinite,
                  size.height.isFinite,
                  size.width > 0,
                  size.height > 0,
                  size.width <= 16_384,
                  size.height <= 16_384
            else { return }
            let pw = phase.width.isFinite ? phase.width : 0
            let ph = phase.height.isFinite ? phase.height : 0
            let ox = pw.truncatingRemainder(dividingBy: ts)
            let oy = ph.truncatingRemainder(dividingBy: ts)
            let startX = ox > 0 ? ox - ts : ox
            let startY = oy > 0 ? oy - ts : oy
            let cols = max(1, Int(ceil((size.width - startX) / ts)) + 2)
            let rows = max(1, Int(ceil((size.height - startY) / ts)) + 1)
            let tsInt = max(1, Int(ts))

            context.withCGContext { cg in
                cg.interpolationQuality = smooth ? .medium : .none
                cg.clip(to: CGRect(origin: .zero, size: size))
                for r in 0..<rows {
                    let rowShift: CGFloat = stagger
                        ? -CGFloat((r * 173 + abs(s) * 37) % tsInt)
                        : 0
                    let y = startY + CGFloat(r) * ts
                    for c in 0..<cols {
                        let x = startX + rowShift + CGFloat(c) * ts
                        if x + ts <= 0 || x >= size.width { continue }
                        let h = Self.cellHash(row: r, col: c, seed: s)
                        let fx = flips && (h & 1) == 1
                        let fy = flips && (h & 2) == 2
                        PeakmonThemeAssets.drawTile(
                            cgImg,
                            in: cg,
                            rect: CGRect(x: x, y: y, width: ts, height: ts),
                            flipX: fx,
                            flipY: fy,
                        )
                    }
                }
            }
        }
    }
}

/// Single-Canvas Equatable HUD icon meter (quantized to `litCount` so 1Hz sub-unit fluctuations skip redraws!).
public struct PeakmonPixelMeterIcons: View, Equatable {
    let fullSprite: String
    let emptySprite: String
    let count: Int
    let litCount: Int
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
        let clamped = min(max(fraction, 0), 1)
        self.fullSprite = fullSprite
        self.emptySprite = emptySprite
        self.count = count
        self.litCount = Int((clamped * Double(count)).rounded())
        self.iconWidth = iconWidth
        self.iconHeight = iconHeight
        self.spacing = spacing
    }

    public var body: some View {
        let fullCG = PeakmonThemeAssets.cgImage(fullSprite)
        let emptyCG = PeakmonThemeAssets.cgImage(emptySprite)
        let totalW = CGFloat(max(0, count)) * iconWidth + CGFloat(max(0, count - 1)) * spacing
        let iw = iconWidth
        let ih = iconHeight
        let sp = spacing
        let n = count
        let lit = litCount

        Canvas(rendersAsynchronously: false) { context, _ in
            context.withCGContext { cg in
                cg.interpolationQuality = .none
                for idx in 0..<n {
                    guard let cgImg = (idx < lit ? fullCG : emptyCG) else { continue }
                    let x = CGFloat(idx) * (iw + sp)
                    PeakmonThemeAssets.drawTile(cgImg, in: cg, rect: CGRect(x: x, y: 0, width: iw, height: ih))
                }
            }
        }
        .frame(width: totalW, height: iconHeight)
    }
}

// MARK: - Organic Chipped Stone & Torn Parchment Silhouettes (Breaking Rigid Rectangles!)

/// Deterministic organic chipped cellar stone slab silhouette for Binding of Isaac cards:
///   • Asymmetric broken/chiseled multi-facet corner bevels
///   • Hand-inked irregular wavy stone edges (±1.6pt)
///   • Sharp V-shaped fracture chips notched into the stone perimeter!
public struct IsaacChippedSlabShape: InsettableShape {
    public var seed: Int
    public var insetAmount: CGFloat = 0

    public init(seed: Int = 101) {
        self.seed = seed
    }

    public func inset(by amount: CGFloat) -> Self {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    public func path(in outerRect: CGRect) -> Path {
        let rect = outerRect.insetBy(dx: insetAmount, dy: insetAmount)
        let w = rect.width
        let h = rect.height
        guard w > 24, h > 24 else { return Path(rect) }

        let s = ((seed % 10_007) + 10_007) % 10_007
        let compact = min(w, h) < 110
        let amp: CGFloat = compact ? 1.25 : 2.35
        let baseCorner: CGFloat = compact ? 5.2 : 10.2
        let insetPad: CGFloat = compact ? 1.8 : 2.4

        func rand(_ k: Int) -> CGFloat {
            let v = ((s &* 1_103_515_245 &+ k &* 54_321) >> 9) & 0xFF
            return CGFloat(v) / 255.0
        }
        func wob(_ k: Int) -> CGFloat {
            (rand(k) * 2.0 - 1.0) * amp
        }

        let cTL = baseCorner * (0.76 + 0.54 * rand(1))
        let cTR = baseCorner * (0.72 + 0.58 * rand(2))
        let cBR = baseCorner * (0.78 + 0.54 * rand(3))
        let cBL = baseCorner * (0.74 + 0.56 * rand(4))

        let topNotch1 = 0.23 + 0.13 * rand(5)
        let topNotch2 = 0.65 + 0.15 * rand(6)
        let botNotch1 = 0.28 + 0.16 * rand(7)
        let botNotch2 = 0.70 + 0.14 * rand(10)
        let rightNotch = 0.40 + 0.24 * rand(8)
        let leftNotch = 0.36 + 0.26 * rand(9)
        let notchDepth: CGFloat = compact ? 3.4 : 6.2

        var p = Path()
        // TL chiseled 3-facet broken stone corner
        p.move(to: CGPoint(x: rect.minX + insetPad + wob(10), y: rect.minY + cTL))
        p.addLine(to: CGPoint(x: rect.minX + cTL * 0.36, y: rect.minY + cTL * 0.64))
        p.addLine(to: CGPoint(x: rect.minX + cTL * 0.66, y: rect.minY + cTL * 0.28))
        p.addLine(to: CGPoint(x: rect.minX + cTL, y: rect.minY + insetPad + wob(11)))

        // Top wavy hand-inked edge with 2 stone fracture V-gouges
        let topPts: [CGFloat] = [
            0.11, 0.17,
            topNotch1 - 0.017, topNotch1, topNotch1 + 0.019,
            0.44, 0.54,
            topNotch2 - 0.018, topNotch2, topNotch2 + 0.017,
            0.85, 0.91,
        ]
        for (idx, fx) in topPts.enumerated() {
            let x = rect.minX + w * fx
            guard x > rect.minX + cTL + 2, x < rect.maxX - cTR - 2 else { continue }
            let isTip = (idx == 3 || idx == 8)
            let y = rect.minY + insetPad + (isTip ? notchDepth : wob(20 + idx))
            p.addLine(to: CGPoint(x: x, y: y))
        }
        p.addLine(to: CGPoint(x: rect.maxX - cTR, y: rect.minY + insetPad + wob(12)))

        // TR chiseled 3-facet corner
        p.addLine(to: CGPoint(x: rect.maxX - cTR * 0.62, y: rect.minY + cTR * 0.34))
        p.addLine(to: CGPoint(x: rect.maxX - cTR * 0.30, y: rect.minY + cTR * 0.68))
        p.addLine(to: CGPoint(x: rect.maxX - insetPad + wob(13), y: rect.minY + cTR))

        // Right wavy edge with fracture gouge
        let rightPts: [CGFloat] = [0.18, 0.29, rightNotch - 0.028, rightNotch, rightNotch + 0.028, 0.73, 0.85]
        for (idx, fy) in rightPts.enumerated() {
            let y = rect.minY + h * fy
            guard y > rect.minY + cTR + 2, y < rect.maxY - cBR - 2 else { continue }
            let isTip = (idx == 3)
            let x = rect.maxX - insetPad - (isTip ? notchDepth * 0.9 : -wob(40 + idx))
            p.addLine(to: CGPoint(x: x, y: y))
        }
        p.addLine(to: CGPoint(x: rect.maxX - insetPad + wob(14), y: rect.maxY - cBR))

        // BR chiseled 3-facet corner
        p.addLine(to: CGPoint(x: rect.maxX - cBR * 0.34, y: rect.maxY - cBR * 0.64))
        p.addLine(to: CGPoint(x: rect.maxX - cBR * 0.68, y: rect.maxY - cBR * 0.32))
        p.addLine(to: CGPoint(x: rect.maxX - cBR, y: rect.maxY - insetPad + wob(15)))

        // Bottom wavy edge with 2 stone fracture gouges
        let botPts: [CGFloat] = [
            0.89,
            botNotch2 + 0.017, botNotch2, botNotch2 - 0.018,
            0.58, 0.48,
            botNotch1 + 0.018, botNotch1, botNotch1 - 0.017,
            0.18, 0.10,
        ]
        for (idx, fx) in botPts.enumerated() {
            let x = rect.minX + w * fx
            guard x > rect.minX + cBL + 2, x < rect.maxX - cBR - 2 else { continue }
            let isTip = (idx == 2 || idx == 7)
            let y = rect.maxY - insetPad - (isTip ? notchDepth : -wob(60 + idx))
            p.addLine(to: CGPoint(x: x, y: y))
        }
        p.addLine(to: CGPoint(x: rect.minX + cBL, y: rect.maxY - insetPad + wob(16)))

        // BL chiseled 3-facet corner
        p.addLine(to: CGPoint(x: rect.minX + cBL * 0.66, y: rect.maxY - cBL * 0.30))
        p.addLine(to: CGPoint(x: rect.minX + cBL * 0.34, y: rect.maxY - cBL * 0.65))
        p.addLine(to: CGPoint(x: rect.minX + insetPad + wob(17), y: rect.maxY - cBL))

        // Left wavy edge with fracture gouge
        let leftPts: [CGFloat] = [0.84, 0.72, leftNotch + 0.028, leftNotch, leftNotch - 0.028, 0.26, 0.15]
        for (idx, fy) in leftPts.enumerated() {
            let y = rect.minY + h * fy
            guard y > rect.minY + cTL + 2, y < rect.maxY - cBL - 2 else { continue }
            let isTip = (idx == 3)
            let x = rect.minX + insetPad + (isTip ? notchDepth * 0.9 : wob(80 + idx))
            p.addLine(to: CGPoint(x: x, y: y))
        }

        p.closeSubpath()
        return p
    }
}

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
        p.addLine(to: CGPoint(x: rect.minX + topNotchX - 3.5, y: rect.minY + 0.8))
        p.addLine(to: CGPoint(x: rect.minX + topNotchX, y: rect.minY + 3.6))
        p.addLine(to: CGPoint(x: rect.minX + topNotchX + 3.0, y: rect.minY + 1.0))
        p.addLine(to: CGPoint(x: rect.maxX - 2.5, y: rect.minY + 1.8))
        p.addLine(to: CGPoint(x: rect.maxX - 1.0, y: rect.minY + rightTearY - 3.2))
        p.addLine(to: CGPoint(x: rect.maxX - 4.2, y: rect.minY + rightTearY))
        p.addLine(to: CGPoint(x: rect.maxX - 1.2, y: rect.minY + rightTearY + 3.0))
        p.addLine(to: CGPoint(x: rect.maxX - 2.2, y: rect.maxY - 2.2))
        p.addLine(to: CGPoint(x: rect.minX + botNotchX + 3.5, y: rect.maxY - 1.0))
        p.addLine(to: CGPoint(x: rect.minX + botNotchX, y: rect.maxY - 3.8))
        p.addLine(to: CGPoint(x: rect.minX + botNotchX - 3.0, y: rect.maxY - 1.2))
        p.addLine(to: CGPoint(x: rect.minX + 2.0, y: rect.maxY - 1.8))
        p.addLine(to: CGPoint(x: rect.minX + 0.8, y: rect.minY + h * 0.56))
        p.addLine(to: CGPoint(x: rect.minX + 2.6, y: rect.minY + h * 0.42))
        p.closeSubpath()
        return p
    }
}

public struct IsaacParchmentSurface: View, Equatable {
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
            width: -CGFloat((safeSeed * 37) % 210),
            height: -CGFloat((safeSeed * 53) % 210),
        )

        ZStack {
            shape
                .fill(Color.black.opacity(0.55))
                .offset(x: 2.5, y: 3.0)

            ZStack {
                Color(red: 0.86, green: 0.78, blue: 0.64)
                PeakmonTiledPixelCanvas(
                    tileName: "isaac_parchment_tex",
                    tileSize: 220,
                    phaseOffset: phase,
                    smoothInterpolation: true,
                    stochasticFlips: true,
                    seed: safeSeed,
                )
            }
            .clipShape(shape)

            shape
                .stroke(burntSepia.opacity(0.48), lineWidth: 3.2)
                .clipShape(shape)

            shape
                .stroke(ink, lineWidth: 2.2)
        }
        .allowsHitTesting(false)
    }
}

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
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .background {
            IsaacParchmentSurface(seed: seed)
                .equatable()
        }
    }
}

// MARK: - Reusable Stylized Chart / Hover Tooltip Surface Chrome

public struct PeakmonChartTooltipSurface<Content: View>: View {
    @Environment(\.peakmonTheme) private var theme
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
            content
                .environment(\.colorScheme, .dark)
                .padding(.horizontal, 11)
                .padding(.vertical, 9)
                .background {
                    let shape = VoxelNotchedRectShape(notch: 3)
                    ZStack {
                        shape.fill(Color(red: 0.07, green: 0.02, blue: 0.09).opacity(0.96))
                        shape.stroke(Color(red: 0.03, green: 0.01, blue: 0.04), lineWidth: 2)
                        shape
                            .inset(by: 2)
                            .stroke(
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
            content
                .environment(\.colorScheme, .dark)
                .padding(.horizontal, 11)
                .padding(.vertical, 9)
                .background {
                    let shape = VoxelNotchedRectShape(notch: 3)
                    ZStack {
                        shape.fill(Color(red: 0.08, green: 0.12, blue: 0.29).opacity(0.96))
                        shape.stroke(Color(red: 0.04, green: 0.03, blue: 0.10), lineWidth: 2)
                        shape
                            .inset(by: 2)
                            .stroke(Color(red: 0.96, green: 0.78, blue: 0.30), lineWidth: 1.5)
                    }
                    .shadow(color: .black.opacity(0.65), radius: 0, x: 3, y: 3)
                }

        case .isaac:
            content
                .environment(\.colorScheme, .light)
                .padding(.horizontal, 13)
                .padding(.vertical, 10)
                .background {
                    IsaacParchmentSurface(seed: 42)
                }

        case .metro:
            content
                .environment(\.colorScheme, .dark)
                .padding(.horizontal, 11)
                .padding(.vertical, 9)
                .background(Color(red: 0.10, green: 0.10, blue: 0.11))
                .overlay {
                    Rectangle()
                        .strokeBorder(Color.white.opacity(0.85), lineWidth: 1.5)
                }
        }
    }
}

// MARK: - Window & Popover Canvas Backdrops (Non-Repeating Staggered Tiling!)

public struct PeakmonThemeBackdropView: View {
    @Environment(\.peakmonTheme) private var theme

    public var explicitTheme: PeakmonTheme?

    public init(theme: PeakmonTheme? = nil) {
        self.explicitTheme = theme
    }

    private var activeTheme: PeakmonTheme {
        explicitTheme ?? theme
    }

    public var body: some View {
        PeakmonThemeBackdropStaticCanvas(activeTheme: activeTheme)
            .equatable()
    }
}

private struct PeakmonThemeBackdropStaticCanvas: View, Equatable {
    let activeTheme: PeakmonTheme

    var body: some View {
        Group {
            switch activeTheme {
            case .liquidGlass:
                Color.clear

        case .minecraft:
            ZStack {
                Color(red: 0.08, green: 0.08, blue: 0.10)
                PeakmonTiledPixelCanvas(
                    tileName: "mc_wall_tile",
                    tileSize: 224,
                    staggerRows: true,
                    seed: 31,
                )

                GeometryReader { proxy in
                    let w = proxy.size.width
                    let h = proxy.size.height
                    ZStack {
                        RadialGradient(
                            colors: [
                                Color(red: 1.0, green: 0.64, blue: 0.18).opacity(0.24),
                                Color(red: 0.95, green: 0.42, blue: 0.08).opacity(0.08),
                                .clear,
                            ],
                            center: UnitPoint(x: max(0.14, 0.5 - 240.0 / max(w, 600)), y: 0.04),
                            startRadius: 4,
                            endRadius: 230,
                        )
                        RadialGradient(
                            colors: [
                                Color(red: 1.0, green: 0.64, blue: 0.18).opacity(0.24),
                                Color(red: 0.95, green: 0.42, blue: 0.08).opacity(0.08),
                                .clear,
                            ],
                            center: UnitPoint(x: min(0.86, 0.5 + 240.0 / max(w, 600)), y: 0.04),
                            startRadius: 4,
                            endRadius: 230,
                        )
                        RadialGradient(
                            colors: [.clear, Color.black.opacity(0.46)],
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

                    PeakmonTiledPixelCanvas(
                        tileName: "tr_wall_tile",
                        tileSize: 224,
                        staggerRows: true,
                        seed: 53,
                    )

                    VStack(spacing: 0) {
                        ZStack(alignment: .topTrailing) {
                            PeakmonTiledPixelStrip(
                                tileName: "tr_sky_biome",
                                tileWidth: skyTileW,
                                tileHeight: skyH,
                                height: skyH,
                            )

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
                    Color(red: 0.12, green: 0.09, blue: 0.07)

                    // Large 360pt 8-plank staggered floorboards + per-row prime horizontal shift (ZERO vertical seam columns!)
                    PeakmonTiledPixelCanvas(
                        tileName: "isaac_wall_tile",
                        tileSize: 360,
                        smoothInterpolation: true,
                        staggerRows: true,
                        seed: 79,
                    )

                    VStack(spacing: 0) {
                        PeakmonTiledPixelStrip(
                            tileName: "isaac_wall_top",
                            tileWidth: wallTileW,
                            tileHeight: wallTileH,
                            height: wallH,
                        )
                        LinearGradient(
                            colors: [Color.black.opacity(0.74), Color.black.opacity(0.30), .clear],
                            startPoint: .top,
                            endPoint: .bottom,
                        )
                        .frame(height: shadowH)
                        Spacer(minLength: 0)
                    }

                    if w >= 320, h >= 220 {
                        ZStack {
                            RadialGradient(
                                colors: [
                                    Color(red: 0.22, green: 0.74, blue: 1.0).opacity(0.30),
                                    Color(red: 0.14, green: 0.44, blue: 0.88).opacity(0.11),
                                    .clear,
                                ],
                                center: UnitPoint(x: 0.015, y: 0.32),
                                startRadius: 4,
                                endRadius: 175,
                            )
                            RadialGradient(
                                colors: [
                                    Color(red: 0.22, green: 0.74, blue: 1.0).opacity(0.30),
                                    Color(red: 0.14, green: 0.44, blue: 0.88).opacity(0.11),
                                    .clear,
                                ],
                                center: UnitPoint(x: 0.985, y: 0.32),
                                startRadius: 4,
                                endRadius: 175,
                            )
                            RadialGradient(
                                colors: [
                                    Color(red: 0.22, green: 0.74, blue: 1.0).opacity(0.24),
                                    .clear,
                                ],
                                center: UnitPoint(x: 0.015, y: 0.80),
                                startRadius: 4,
                                endRadius: 155,
                            )
                            RadialGradient(
                                colors: [
                                    Color(red: 0.22, green: 0.74, blue: 1.0).opacity(0.24),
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
                                colors: [.clear, Color.black.opacity(0.52)],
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
                // Authentic Windows 8 / Windows Phone 8.1 Matte Charcoal Start Screen Canvas (#121214)!
                Color(red: 0.070, green: 0.070, blue: 0.078)
                    .ignoresSafeArea()
            }
        }
        .ignoresSafeArea()
    }
}

// MARK: - Sculpted Non-Rectangular Stylized Panel Chrome Renderers (Equatable + Single-Layer Canvas Tilers!)

struct MinecraftPanelChrome: View, Equatable {
    let role: PeakmonCardRole
    let showsHeaderStrip: Bool
    let isDark: Bool

    var body: some View {
        let bodyColor = role.minecraftBodyColor(isDark: true)
        let borderOuter = Color(red: 0.04, green: 0.04, blue: 0.05)
        let rimStone = Color(red: 0.45, green: 0.46, blue: 0.48)

        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            let isMini = min(w, h) < 100
            let notch: CGFloat = isMini ? 3.5 : 6.5
            let outerShape = VoxelNotchedRectShape(notch: notch)
            let innerShape = VoxelNotchedRectShape(notch: max(2.0, notch - 1.5))
            let headerH: CGFloat = h < 100 ? 22 : (h < 175 ? 30 : 38)
            let capSize: CGFloat = isMini ? 9.5 : 12.5
            let capInset: CGFloat = isMini ? 3.0 : 5.5

            ZStack(alignment: .top) {
                // Stepped Voxel Corner-Cut 3D Chiseled Stone Outer Frame!
                outerShape
                    .fill(rimStone)

                // Solid Carved Block Slab + Non-Repeating Stochastic Voxel Grain!
                ZStack {
                    Rectangle()
                        .fill(bodyColor)
                    PeakmonTiledPixelCanvas(
                        tileName: "mc_slab_grain",
                        tileSize: 320,
                        phaseOffset: role.texturePhaseOffset,
                        staggerRows: true,
                        seed: role.roleSeed,
                    )
                    // Lush 32x32 Voxel Block Material Header Strip + Cast Shadow onto Slab!
                    if showsHeaderStrip, h >= 64 {
                        VStack(spacing: 0) {
                            PeakmonTiledPixelStrip(
                                tileName: role.minecraftHeaderTile,
                                tileSize: headerH,
                                height: headerH,
                            )
                            Rectangle()
                                .fill(Color.black.opacity(0.76))
                                .frame(height: 2)
                            LinearGradient(
                                colors: [Color.black.opacity(0.40), .clear],
                                startPoint: .top,
                                endPoint: .bottom,
                            )
                            .frame(height: h < 120 ? 3 : 5)
                            Spacer(minLength: 0)
                        }
                    }
                }
                .padding(4.5)
                .clipShape(innerShape)
                .overlay {
                    innerShape
                        .stroke(Color.black.opacity(0.45), lineWidth: 1.5)
                        .padding(4.5)
                }
            }
            .overlay(alignment: .topTrailing) {
                if showsHeaderStrip, (role == .memory || role == .disk), w >= 380, h >= 180 {
                    PeakmonPixelSprite("mc_tile_chiseled", size: 31)
                        .overlay {
                            Rectangle().strokeBorder(Color.black.opacity(0.80), lineWidth: 1.5)
                        }
                        .padding(.top, 8)
                        .padding(.trailing, 17)
                }
            }
            // Stepped 3D Top-Left Highlight & Bottom-Right Voxel Shadow + Pixel-Stepped Outer Contour!
            .overlay {
                outerShape
                    .inset(by: 2)
                    .stroke(
                        LinearGradient(
                            colors: [Color.white.opacity(0.40), Color.black.opacity(0.58)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing,
                        ),
                        lineWidth: 2.2,
                    )
                outerShape
                    .stroke(borderOuter, lineWidth: 2.2)
            }
            // 4 Voxel Iron Rivets nestled cleanly inside the stepped voxel corners
            .overlay(alignment: .topLeading) {
                PeakmonPixelSprite("mc_corner_cap", size: capSize)
                    .padding(capInset)
            }
            .overlay(alignment: .topTrailing) {
                PeakmonPixelSprite("mc_corner_cap", size: capSize, flipX: true)
                    .padding(capInset)
            }
            .overlay(alignment: .bottomLeading) {
                PeakmonPixelSprite("mc_corner_cap", size: capSize, flipY: true)
                    .padding(capInset)
            }
            .overlay(alignment: .bottomTrailing) {
                PeakmonPixelSprite("mc_corner_cap", size: capSize, flipX: true, flipY: true)
                    .padding(capInset)
            }
        }
        .shadow(color: .black.opacity(0.48), radius: 0, x: 0, y: 3)
        .allowsHitTesting(false)
    }
}

struct TerrariaPanelChrome: View, Equatable {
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
            let isMini = min(w, h) < 100
            let cornerSize: CGFloat = isMini ? 15 : (h < 180 ? 19.5 : 28)
            // Inset main chamfered royal plate by 2.5pt so the 4 ruby medallions & center crest clasps
            // protrude organically beyond the recessed golden rails (non-rectangular RPG silhouette!)
            let plateInset: CGFloat = isMini ? 1.0 : 2.5
            let plateShape = VoxelNotchedRectShape(notch: isMini ? 3.5 : 6.5)
            let hRailInset = min(22, max(12, cornerSize * 0.78))

            ZStack {
                // Chamfered Jewel-Tone Royal Plate + Stochastic Hammered Arcane Grain!
                ZStack {
                    LinearGradient(
                        colors: [grad.top, grad.bottom],
                        startPoint: .top,
                        endPoint: .bottom,
                    )
                    PeakmonTiledPixelCanvas(
                        tileName: "tr_panel_tex",
                        tileSize: 360,
                        phaseOffset: role.texturePhaseOffset,
                        staggerRows: true,
                        seed: role.roleSeed,
                    )
                    .opacity(0.62)
                }
                .clipShape(plateShape)
                .padding(plateInset + 2)

                if role != .banner, h >= 115 {
                    VStack(spacing: 0) {
                        Color.clear.frame(height: 41)
                        PeakmonDivider()
                            .padding(.horizontal, 14)
                        Spacer(minLength: 0)
                    }
                }

                // Chamfered Double Gilded Frame
                plateShape
                    .stroke(outerInk, lineWidth: 2.6)
                    .padding(plateInset)
                plateShape
                    .inset(by: 2.0)
                    .stroke(brightGold, lineWidth: 2.0)
                    .padding(plateInset)
                plateShape
                    .inset(by: 3.8)
                    .stroke(antiqueGold.opacity(0.88), lineWidth: 1.0)
                    .padding(plateInset)

                // Top & Bottom Golden Filigree Scrollwork Rails
                if w >= 100, h >= 60 {
                    VStack(spacing: 0) {
                        PeakmonTiledPixelStrip(
                            tileName: "tr_rail_h",
                            tileWidth: 54,
                            tileHeight: 9,
                            height: 9,
                        )
                        .opacity(0.90)
                        .padding(.horizontal, hRailInset)
                        .padding(.top, plateInset + 1.0)

                        Spacer(minLength: 0)

                        PeakmonTiledPixelStrip(
                            tileName: "tr_rail_h",
                            tileWidth: 54,
                            tileHeight: 9,
                            height: 9,
                            flipY: true,
                        )
                        .opacity(0.90)
                        .padding(.horizontal, hRailInset)
                        .padding(.bottom, plateInset + 1.0)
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
                        .opacity(0.86)
                        .padding(.vertical, 21)
                        .padding(.leading, plateInset + 1.0)

                        Spacer(minLength: 0)

                        PeakmonTiledVerticalRail(
                            tileName: "tr_rail_v",
                            tileWidth: 9,
                            tileHeight: 54,
                            flipX: true,
                        )
                        .opacity(0.86)
                        .padding(.vertical, 21)
                        .padding(.trailing, plateInset + 1.0)
                    }
                }
            }
            // Protruding Center-Top & Center-Bottom Ruby/Gold Crest Clasps on Hero Cards!
            .overlay(alignment: .top) {
                if w >= 240, h >= 170 {
                    PeakmonPixelSprite("tr_bar_crest", width: 24, height: 8.5)
                        .offset(y: -1)
                }
            }
            .overlay(alignment: .bottom) {
                if w >= 240, h >= 170 {
                    PeakmonPixelSprite("tr_bar_crest", width: 24, height: 8.5, flipY: true)
                        .offset(y: 1)
                }
            }
            // 4 Protruding Faceted Crimson-Ruby & Golden Scrollwork Corner Medallions!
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

/// Organically Chipped Hand-Inked Monolithic Basalt Stone Slab Card (Binding of Isaac):
///   • Non-rectangular `IsaacChippedSlabShape` with broken chiseled corners, wavy hand-inked
///     stone perimeter, and V-shaped fracture notches + inward branching hairline cracks!
///   • Non-repeating 540pt stochastic Fourier basalt stone slab texture (`isaac_slab_tex.png`)
///   • 4 hammered Iron Tack Pins (`isaac_pin`), blood splatters & hand-sketched chalk doodles!
struct IsaacPanelChrome: View, Equatable {
    let role: PeakmonCardRole
    let showsHeaderStrip: Bool

    var body: some View {
        let ink = Color(red: 0.05, green: 0.03, blue: 0.03)
        let chalkRim = Color(red: 0.90, green: 0.82, blue: 0.72)

        GeometryReader { proxy in
            let w = proxy.size.width.isFinite ? min(max(proxy.size.width, 0), 16_384) : 0
            let h = proxy.size.height.isFinite ? min(max(proxy.size.height, 0), 16_384) : 0
            let isCompact = min(w, h) < 100
            let slabSeed = role.roleSeed &+ Int(w.rounded()) &* 7 &+ Int(h.rounded()) &* 13
            let slabShape = IsaacChippedSlabShape(seed: slabSeed)
            let pinSize: CGFloat = isCompact ? 11 : 15
            let pinPad: CGFloat = isCompact ? 5.5 : 8.5
            let showsCardDoodles = w >= 240 && w < 620 && h >= 180

            ZStack {
                // Hard cellar cast shadow matching the organic chipped slab silhouette!
                slabShape
                    .fill(Color.black.opacity(0.56))
                    .offset(x: 2.0, y: 3.5)

                // Monolithic Non-Repeating Basalt Stone Slab clipped to Chipped Silhouette!
                ZStack {
                    Color(red: 0.24, green: 0.21, blue: 0.19)
                    PeakmonTiledPixelCanvas(
                        tileName: "isaac_slab_tex",
                        tileSize: 540,
                        phaseOffset: role.texturePhaseOffset,
                        smoothInterpolation: true,
                        staggerRows: true,
                        seed: slabSeed,
                    )
                    Rectangle()
                        .fill(role.isaacSlateWash)
                    // Subtle asymmetric stone lighting & corner soot depth
                    LinearGradient(
                        colors: [
                            chalkRim.opacity(0.08),
                            .clear,
                            Color.black.opacity(0.24),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing,
                    )
                    RadialGradient(
                        colors: [.clear, Color.black.opacity(0.28)],
                        center: .center,
                        startRadius: min(w, h) * 0.28,
                        endRadius: max(w, h) * 0.72,
                    )
                }
                .clipShape(slabShape)

                // 3D Chiseled Stone Bevel following the organic chipped perimeter!
                slabShape
                    .inset(by: 2.4)
                    .stroke(
                        LinearGradient(
                            colors: [chalkRim.opacity(0.24), Color.black.opacity(0.52)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing,
                        ),
                        lineWidth: isCompact ? 1.8 : 2.8,
                    )
                    .clipShape(slabShape)

                // Inward-branching hairline stone fissures creeping from chipped edges!
                if !isCompact {
                    Canvas { context, size in
                        let s = ((slabSeed % 9_973) + 9_973) % 9_973
                        let topX = size.width * (0.28 + CGFloat(s % 5) * 0.04)
                        var crack1 = Path()
                        crack1.move(to: CGPoint(x: topX, y: 2))
                        crack1.addLine(to: CGPoint(x: topX - 4, y: 11))
                        crack1.addLine(to: CGPoint(x: topX + 2, y: 19))
                        context.stroke(crack1, with: .color(ink.opacity(0.68)), lineWidth: 1.3)

                        let botX = size.width * (0.64 - CGFloat((s / 7) % 5) * 0.05)
                        var crack2 = Path()
                        crack2.move(to: CGPoint(x: botX, y: size.height - 2))
                        crack2.addLine(to: CGPoint(x: botX + 5, y: size.height - 11))
                        crack2.addLine(to: CGPoint(x: botX + 1, y: size.height - 18))
                        context.stroke(crack2, with: .color(ink.opacity(0.65)), lineWidth: 1.2)
                    }
                    .clipShape(slabShape)
                }

                // Hand-scratched chisel groove below header
                if showsHeaderStrip, role != .banner, h >= 120 {
                    VStack(spacing: 0) {
                        Color.clear.frame(height: 44)
                        Rectangle()
                            .fill(Color.black.opacity(0.38))
                            .frame(height: 1.5)
                            .padding(.horizontal, 15)
                        Rectangle()
                            .fill(chalkRim.opacity(0.08))
                            .frame(height: 1)
                            .padding(.horizontal, 15)
                        Spacer(minLength: 0)
                    }
                }

                // Chunky Hand-Inked Black Outer Contour tracing every stone chip & wobble!
                slabShape
                    .stroke(ink, lineWidth: isCompact ? 2.3 : 3.2)
            }
            // Visceral Dried Blood Splatters along chipped stone edges
            .overlay(alignment: .topTrailing) {
                if (role == .cpu || role == .power || role == .gpu), w >= 220, h >= 150 {
                    PeakmonPixelSprite("isaac_blood_drip", width: 44, height: 18)
                        .padding(.top, 3.5)
                        .padding(.trailing, role == .gpu ? 68 : 52)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if (role == .gpu || role == .cpu), w >= 220, h >= 170 {
                    PeakmonPixelSprite("isaac_blood_drip", width: 40, height: 16, flipX: true, flipY: true)
                        .padding(.bottom, 3.5)
                        .padding(.trailing, 46)
                }
            }
            // Hand-sketched Basement Chalk Doodles & Critters on 2-column Dashboard cards!
            .overlay(alignment: .topTrailing) {
                if showsCardDoodles {
                    if role == .disk {
                        PeakmonPixelSprite("isaac_cobweb", size: 44)
                            .padding(5)
                    } else if role == .memory {
                        PeakmonPixelSprite("isaac_doodle_face", size: 36)
                            .opacity(0.84)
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
                        PeakmonPixelSprite("isaac_doodle_pentagram", size: 42)
                            .opacity(0.84)
                            .padding(.bottom, 34)
                            .padding(.trailing, 16)
                    } else if role == .disk {
                        PeakmonPixelSprite("isaac_doodle_eye", size: 36)
                            .opacity(0.84)
                            .padding(.bottom, 58)
                            .padding(.trailing, 18)
                    } else if role == .power {
                        PeakmonPixelSprite("isaac_doodle_bone", size: 25)
                            .opacity(0.82)
                            .rotationEffect(.degrees(-22))
                            .padding(.bottom, 18)
                            .padding(.trailing, 58)
                    } else if role == .network {
                        PeakmonPixelSprite("isaac_doodle_face", size: 32)
                            .opacity(0.80)
                            .padding(.bottom, 14)
                            .padding(.trailing, 18)
                    }
                }
            }
            // 4 Hammered Iron Tack Nail Pins seated cleanly inside the chiseled corners!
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
        .allowsHitTesting(false)
    }

    private func isaacShadowedPin(size: CGFloat) -> some View {
        ZStack {
            Circle()
                .fill(Color.black.opacity(0.58))
                .frame(width: size * 0.8, height: size * 0.8)
                .offset(x: 2, y: 2.5)
            PeakmonPixelSprite("isaac_pin", size: size)
        }
    }
}

/// Authentic Windows 8 / Windows Phone 8.1 Modern UI Live Tile Chrome:
///   • When `isLiveTile == true` and `role.metroLiveTileColor != nil` (Dashboard, Popover, Specimen metric tiles):
///     renders a 100% FULL-BLEED SOLID VIBRANT LIVE TILE (#0078D7 Cobalt, #603CBA Purple, #009391 Teal,
///     #C84624 Orange, #B80066 Magenta, #007E00 Emerald) with crisp 0pt edges & subtle inner rim!
///   • On multi-control container surfaces (Settings sections, Processes table, History panels):
///     renders a sharp #1C1C20 Modern UI Slate Tile with 1.5pt wireframe border and top accent strip!
struct MetroPanelChrome: View, Equatable {
    let role: PeakmonCardRole
    let isLiveTile: Bool
    let tint: Color?

    var body: some View {
        if isLiveTile, let tileColor = role.metroLiveTileColor {
            ZStack {
                Rectangle()
                    .fill(tileColor)
                // Authentic subtle Windows 8 Start Tile top-left ambient sheen (flat, crisp, non-glossy)
                LinearGradient(
                    colors: [Color.white.opacity(0.06), .clear, Color.black.opacity(0.08)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing,
                )
                Rectangle()
                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 1.0)
            }
            .allowsHitTesting(false)
        } else {
            let accent = tint ?? role.metroLiveTileColor ?? (Color(hex: "#0078D7") ?? .blue)
            ZStack(alignment: .top) {
                Rectangle()
                    .fill(Color(red: 0.112, green: 0.112, blue: 0.124))
                Rectangle()
                    .fill(accent)
                    .frame(height: 3)
                Rectangle()
                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 1.2)
            }
            .allowsHitTesting(false)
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
            // Oversized ultra-light crisp white Swiss numerals straight from Windows Phone / Windows 8 Live Tiles!
            content
                .font(.system(size: size * 1.12, weight: .thin, design: .default).monospacedDigit())
                .foregroundStyle(Color.white)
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
                .font(.system(size: 13.5, weight: .semibold, design: .default))
                .tracking(0.15)
                .textCase(.lowercase)
                .foregroundStyle(Color.white)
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
    @Environment(\.peakmonMetroIsLiveTile) private var metroIsLiveTile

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
            if metroIsLiveTile, resolvedRole.metroLiveTileColor != nil {
                // On full-bleed vivid Live Tiles, render crisp frameless monochrome white Windows 8 glyph!
                Image(systemName: systemImage)
                    .font(.system(size: glyphSize + 3, weight: .regular))
                    .foregroundStyle(Color.white.opacity(0.92))
                    .frame(width: boxSize + 2, height: boxSize + 2)
            } else {
                ZStack {
                    Rectangle()
                        .fill(resolvedRole.metroLiveTileColor ?? tint)
                    Image(systemName: systemImage)
                        .font(.system(size: glyphSize, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .frame(width: boxSize + 2, height: boxSize + 2)
            }
        }
    }
}
