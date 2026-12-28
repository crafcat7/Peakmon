@testable import PeakmonUI
import PeakmonCore
import SwiftUI
import Testing

@Suite("PeakmonUI")
@MainActor
struct PeakmonUITests {
    @Test func colorHexRoundTripsOpaqueRGB() {
        #expect(Color(hex: "#007AFF")?.hexString == "#007AFF")
    }

    @Test func menuBarPercentFormattingHandlesTwoAndThreeDigitBoundaries() {
        #expect(MenuBarPercentFormatting.string(for: 9) == "9%")
        #expect(MenuBarPercentFormatting.string(for: 10) == "10%")
        #expect(MenuBarPercentFormatting.string(for: 99) == "99%")
        #expect(MenuBarPercentFormatting.string(for: 100) == "100%")
        #expect(MenuBarPercentFormatting.string(for: 999) == "999%")
    }

    @Test func menuBarPercentFormattingRoundsAtDisplayBoundary() {
        #expect(MenuBarPercentFormatting.string(for: 99.49) == "99%")
        #expect(MenuBarPercentFormatting.string(for: 99.5) == "100%")
        #expect(MenuBarPercentFormatting.string(for: 100.49) == "100%")
        #expect(MenuBarPercentFormatting.string(for: 100.5) == "101%")
    }

    @Test func menuBarPercentValueWidthFitsTwoAndThreeDigitValues() {
        let font = Font.system(size: 11, weight: .medium).monospacedDigit()
        let values = [9.0, 10.0, 99.0, 100.0, 999.0]

        for scale in [CGFloat(1), CGFloat(2)] {
            let widths = values.compactMap { value in
                let renderer = ImageRenderer(
                    content: MenuBarPercentValue(
                        text: MenuBarPercentFormatting.string(for: value),
                    )
                    .font(font),
                )
                renderer.scale = scale
                return renderer.nsImage?.size.width
            }
            let naturalRenderer = ImageRenderer(
                content: Text(MenuBarPercentValue.referenceText)
                    .font(font)
                    .fixedSize(horizontal: true, vertical: false),
            )
            naturalRenderer.scale = scale
            let naturalWidth = naturalRenderer.nsImage?.size.width

            #expect(widths.count == values.count)
            guard widths.count == values.count else { return }
            let referenceWidth = widths[3]
            #expect(widths.allSatisfy { abs($0 - referenceWidth) < 0.01 })
            #expect(naturalWidth.map { abs($0 - referenceWidth) < 0.01 } == true)
        }

        // The hidden three-digit reference reserves the full 100% width for
        // every value at both backing scales, so 9 -> 99 -> 100 cannot
        // reflow the status item or truncate the visible text.
        #expect(MenuBarPercentValue.referenceText == "100%")
    }

    @Test func stylizedThemesExposeDistinctPalettesAndGeometry() {
        let slots = ["cpu", "memory", "gpu", "battery", "disk", "network", "power", "processes"]
        #expect(PeakmonTheme.liquidGlass.usesSharpGeometry == false)
        #expect(PeakmonTheme.liquidGlass.resolvedCornerRadius(14) == 14)
        #expect(PeakmonTheme.minecraft.isPixelArt == true)
        #expect(PeakmonTheme.terraria.isPixelArt == true)
        #expect(PeakmonTheme.isaac.isPixelArt == true)
        #expect(PeakmonTheme.metro.isPixelArt == false)
        #expect(PeakmonTheme.metro.usesSharpGeometry == true)

        for stylized in [PeakmonTheme.minecraft, .terraria, .isaac, .metro] {
            #expect(stylized.resolvedCornerRadius(14) == 0)
            for slot in slots {
                let darkHex = stylized.slotHex(for: slot, colorScheme: .dark)
                let lightHex = stylized.slotHex(for: slot, colorScheme: .light)
                #expect(darkHex != nil)
                #expect(lightHex != nil)
                #expect(Color(hex: darkHex ?? "") != nil)
                #expect(Color(hex: lightHex ?? "") != nil)

                if stylized.isPixelArt {
                    #expect(darkHex == lightHex)
                }
            }
        }
        #expect(PeakmonTheme.minecraft.slotHex(for: "cpu") != PeakmonTheme.terraria.slotHex(for: "cpu"))
        #expect(PeakmonTheme.terraria.slotHex(for: "cpu") != PeakmonTheme.isaac.slotHex(for: "cpu"))
        #expect(PeakmonTheme.isaac.slotHex(for: "cpu") != PeakmonTheme.metro.slotHex(for: "cpu"))
        #expect(PeakmonCardRole.cpu.isaacPrimarySpriteName == "isaac_d6")
        #expect(PeakmonCardRole.gpu.isaacPrimarySpriteName == "isaac_brimstone")
    }

    @Test func cardRoleInferenceMapsTitlesAndSymbolsDeterministically() {
        #expect(PeakmonCardRole.infer(title: "CPU") == .cpu)
        #expect(PeakmonCardRole.infer(title: "Memory") == .memory)
        #expect(PeakmonCardRole.infer(systemImage: "cpu.fill") == .gpu)
        #expect(PeakmonCardRole.infer(systemImage: "bolt.fill") == .power)
        #expect(PeakmonCardRole.infer(systemImage: "internaldrive") == .disk)
        #expect(PeakmonCardRole.infer(systemImage: "network") == .network)
        #expect(PeakmonCardRole.infer(systemImage: "battery.100percent") == .battery)
        #expect(PeakmonCardRole.infer(title: "Top Processes") == .processes)
        #expect(PeakmonCardRole.infer(systemImage: "list.bullet.rectangle") == .processes)
        #expect(PeakmonCardRole.cpu.minecraftHeaderTile == "mc_tile_grass")
        #expect(PeakmonCardRole.memory.minecraftHeaderTile == "mc_tile_deepslate")
    }

    @Test func metroLiveTileColorsDistinguishMetricTilesFromContainerSurfaces() {
        for metricRole in [PeakmonCardRole.cpu, .memory, .gpu, .power, .battery, .network, .disk] {
            #expect(metricRole.metroLiveTileColor != nil)
        }
        for containerRole in [PeakmonCardRole.processes, .banner, .generic] {
            #expect(containerRole.metroLiveTileColor == nil)
        }
    }

    @Test func pixelMeterIconsQuantizeFractionsForEquatableCaching() {
        let m1 = PeakmonPixelMeterIcons(fullSprite: "a", emptySprite: "b", count: 5, fraction: 0.38)
        let m2 = PeakmonPixelMeterIcons(fullSprite: "a", emptySprite: "b", count: 5, fraction: 0.44)
        let m3 = PeakmonPixelMeterIcons(fullSprite: "a", emptySprite: "b", count: 5, fraction: 0.62)
        #expect(m1 == m2)
        #expect(m1 != m3)
    }

    @Test func sparklineSeriesEquatableTracksSamplePayloads() {
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        let s1 = SparklineSeries(
            id: "cpu",
            samples: [MetricSample(kind: .cpuTotal, unit: .percent, value: 42.0, timestamp: t0)],
            color: .blue,
        )
        let s2 = SparklineSeries(
            id: "cpu",
            samples: [MetricSample(kind: .cpuTotal, unit: .percent, value: 42.0, timestamp: t0)],
            color: .blue,
        )
        let s3 = SparklineSeries(
            id: "cpu",
            samples: [MetricSample(kind: .cpuTotal, unit: .percent, value: 43.0, timestamp: t0)],
            color: .blue,
        )
        #expect(s1 == s2)
        #expect(s1 != s3)
    }

    @Test func sculptedPanelShapesProduceBoundedPathsAcrossSizes() {
        let standardRect = CGRect(x: 0, y: 0, width: 320, height: 240)
        let tinyRect = CGRect(x: 0, y: 0, width: 12, height: 12)

        let chipped = IsaacChippedSlabShape(seed: 101).path(in: standardRect)
        let chippedTiny = IsaacChippedSlabShape(seed: 101).path(in: tinyRect)
        let voxel = VoxelNotchedRectShape(notch: 6).path(in: standardRect)

        #expect(!chipped.isEmpty)
        #expect(!chippedTiny.isEmpty)
        #expect(!voxel.isEmpty)
        #expect(chipped.boundingRect.width <= standardRect.width + 4)
        #expect(chipped.boundingRect.height <= standardRect.height + 4)
    }
}
