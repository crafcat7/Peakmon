//
//  CardSettings.swift
//  Peakmon
//
//  Centralised access to every card's persisted preferences
//  (visibility, tint, order) plus active PeakmonTheme propagation.
//

import PeakmonUI
import SwiftUI

@MainActor
struct CardSettings {
    let usesThemePalette: Bool
    let visibility: (CardTintSlot) -> Bool
    let tint: (CardTintSlot) -> Color
    let visibilityBinding: (CardTintSlot) -> Binding<Bool>
    let tintBinding: (CardTintSlot) -> Binding<Color>
    let resetTint: (CardTintSlot) -> Void
    let order: () -> [CardTintSlot]
    let orderBinding: () -> Binding<[CardTintSlot]>

    func visibilityMap() -> [CardTintSlot: Bool] {
        Dictionary(uniqueKeysWithValues: CardTintSlot.allCases.map { ($0, visibility($0)) })
    }

    func tintMap() -> [CardTintSlot: Color] {
        Dictionary(uniqueKeysWithValues: CardTintSlot.allCases.map { ($0, tint($0)) })
    }
}

private struct CardSettingsKey: @preconcurrency EnvironmentKey {
    @MainActor
    static let defaultValue: CardSettings = .placeholder
}

extension EnvironmentValues {
    var cardSettings: CardSettings {
        get { self[CardSettingsKey.self] }
        set { self[CardSettingsKey.self] = newValue }
    }
}

extension CardSettings {
    @MainActor
    static let placeholder = CardSettings(
        usesThemePalette: false,
        visibility: { $0.visibilityDefault },
        tint: { $0.defaultColor },
        visibilityBinding: { _ in .constant(true) },
        tintBinding: { slot in .constant(slot.defaultColor) },
        resetTint: { _ in },
        order: { CardOrderStorage.defaultOrder },
        orderBinding: { .constant(CardOrderStorage.defaultOrder) },
    )
}

// MARK: - Scope container

struct CardSettingsScope<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(PeakmonTheme.storageKey) private var themeRawValue = PeakmonTheme.default.rawValue
    @AppStorage(PeakmonTheme.useThemePaletteKey) private var useThemePalette = true

    @CardVisibilityStorage(.cpu) private var showCPU
    @CardVisibilityStorage(.memory) private var showMemory
    @CardVisibilityStorage(.battery) private var showBattery
    @CardVisibilityStorage(.disk) private var showDisk
    @CardVisibilityStorage(.network) private var showNetwork
    @CardVisibilityStorage(.processes) private var showProcesses
    @CardVisibilityStorage(.gpu) private var showGPU
    @CardVisibilityStorage(.power) private var showPower

    @CardTintStorage(.cpu) private var cpuTint
    @CardTintStorage(.memory) private var memoryTint
    @CardTintStorage(.battery) private var batteryTint
    @CardTintStorage(.disk) private var diskTint
    @CardTintStorage(.network) private var networkTint
    @CardTintStorage(.processes) private var processesTint
    @CardTintStorage(.gpu) private var gpuTint
    @CardTintStorage(.power) private var powerTint

    @CardOrderStorage private var cardOrder: [CardTintSlot]

    @ViewBuilder let content: () -> Content

    init(
        @ViewBuilder content: @escaping () -> Content,
    ) {
        self.content = content
    }

    private var activeTheme: PeakmonTheme {
        PeakmonTheme(rawValue: themeRawValue) ?? .default
    }

    var body: some View {
        // Keep the dark canvas local to the content so Liquid Glass always
        // inherits the host's current appearance when switching back.
        let effectiveScheme: ColorScheme = activeTheme.usesDarkWorldCanvas ? .dark : colorScheme
        content()
            .environment(\.peakmonTheme, activeTheme)
            .environment(\.colorScheme, effectiveScheme)
            .environment(\.cardSettings, makeSettings(theme: activeTheme, effectiveScheme: effectiveScheme))
    }

    private func storedTint(for slot: CardTintSlot) -> Color {
        switch slot {
        case .cpu: cpuTint
        case .memory: memoryTint
        case .battery: batteryTint
        case .disk: diskTint
        case .network: networkTint
        case .processes: processesTint
        case .gpu: gpuTint
        case .power: powerTint
        }
    }

    private func makeSettings(theme: PeakmonTheme, effectiveScheme: ColorScheme) -> CardSettings {
        let scheme = effectiveScheme
        let applyPalette = useThemePalette && theme != .liquidGlass
        return CardSettings(
            usesThemePalette: applyPalette,
            visibility: { slot in
                return switch slot {
                case .cpu: showCPU
                case .memory: showMemory
                case .battery: showBattery
                case .disk: showDisk
                case .network: showNetwork
                case .processes: showProcesses
                case .gpu: showGPU
                case .power: showPower
                }
            },
            tint: { slot in
                let fallback = storedTint(for: slot)
                guard applyPalette else { return fallback }
                return theme.slotColor(for: slot.rawValue, fallback: fallback, colorScheme: scheme)
            },
            visibilityBinding: { slot in
                return switch slot {
                case .cpu: $showCPU
                case .memory: $showMemory
                case .battery: $showBattery
                case .disk: $showDisk
                case .network: $showNetwork
                case .processes: $showProcesses
                case .gpu: $showGPU
                case .power: $showPower
                }
            },
            tintBinding: { slot in
                switch slot {
                case .cpu: $cpuTint
                case .memory: $memoryTint
                case .battery: $batteryTint
                case .disk: $diskTint
                case .network: $networkTint
                case .processes: $processesTint
                case .gpu: $gpuTint
                case .power: $powerTint
                }
            },
            resetTint: { slot in
                switch slot {
                case .cpu: _cpuTint.reset()
                case .memory: _memoryTint.reset()
                case .battery: _batteryTint.reset()
                case .disk: _diskTint.reset()
                case .network: _networkTint.reset()
                case .processes: _processesTint.reset()
                case .gpu: _gpuTint.reset()
                case .power: _powerTint.reset()
                }
            },
            order: { cardOrder },
            orderBinding: { $cardOrder },
        )
    }
}
