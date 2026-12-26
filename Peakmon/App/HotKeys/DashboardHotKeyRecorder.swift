//
//  DashboardHotKeyRecorder.swift
//  Peakmon
//
//  Settings control for global Dashboard and Popover shortcuts,
//  fully themed across Liquid Glass, Minecraft 3D stone key blocks,
//  Terraria gilded arcane rune tiles, Binding of Isaac hand-inked
//  chiseled basalt keystones, and Windows Metro sharp wireframe keys!
//

import AppKit
import Carbon
import PeakmonUI
import SwiftUI

struct DashboardHotKeyRecorder: View {
    @AppStorage(DashboardHotKey.keyCodeStorageKey) private var keyCode = DashboardHotKey.defaultKeyCode
    @AppStorage(DashboardHotKey.modifiersStorageKey) private var modifiers = DashboardHotKey.defaultModifiers

    var body: some View {
        HotKeyRecorderContent(
            keyCode: $keyCode,
            modifiers: $modifiers,
            resetToDefault: {
                DashboardHotKey.resetToDefault()
            },
        )
    }
}

struct PopoverHotKeyRecorder: View {
    @AppStorage(PopoverHotKey.keyCodeStorageKey) private var keyCode = PopoverHotKey.defaultKeyCode
    @AppStorage(PopoverHotKey.modifiersStorageKey) private var modifiers = PopoverHotKey.defaultModifiers

    var body: some View {
        HotKeyRecorderContent(
            keyCode: $keyCode,
            modifiers: $modifiers,
            resetToDefault: {
                PopoverHotKey.resetToDefault()
            },
        )
    }
}

private struct HotKeyRecorderContent: View {
    @Environment(\.peakmonTheme) private var theme
    @Binding var keyCode: Int
    @Binding var modifiers: Int
    let resetToDefault: @MainActor () -> Void

    @State private var isRecording = false
    @State private var eventMonitor: Any?

    var body: some View {
        HStack(spacing: 8) {
            Button {
                toggleRecording()
            } label: {
                shortcutLabel
            }
            .buttonStyle(.plain)
            .help("Record shortcut")

            Button {
                stopRecording()
                resetToDefault()
            } label: {
                resetButtonFace
            }
            .buttonStyle(.plain)
            .help("Reset shortcut")
        }
        .onDisappear {
            stopRecording()
        }
    }

    @ViewBuilder
    private var resetButtonFace: some View {
        switch theme {
        case .liquidGlass:
            Image(systemName: "arrow.counterclockwise")
                .imageScale(.small)
                .foregroundStyle(.secondary)
                .frame(width: 24, height: 24)

        case .minecraft:
            ZStack {
                Rectangle().fill(Color(red: 0.34, green: 0.35, blue: 0.38))
                Rectangle().strokeBorder(Color.black.opacity(0.9), lineWidth: 1.5)
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
            }
            .frame(width: 24, height: 24)

        case .terraria:
            let gold = Color(red: 0.96, green: 0.78, blue: 0.30)
            ZStack {
                VoxelNotchedRectShape(notch: 2)
                    .fill(Color(red: 0.12, green: 0.17, blue: 0.40))
                VoxelNotchedRectShape(notch: 2)
                    .stroke(gold.opacity(0.8), lineWidth: 1.3)
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(gold)
            }
            .frame(width: 24, height: 24)

        case .isaac:
            let ink = Color(red: 0.06, green: 0.04, blue: 0.04)
            let shape = IsaacWobblyRectShape(seed: 71, amplitude: 0.8)
            ZStack {
                shape.fill(Color(red: 0.22, green: 0.17, blue: 0.15))
                shape.stroke(ink, lineWidth: 1.8)
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 10, weight: .black))
                    .foregroundStyle(Color(red: 0.88, green: 0.79, blue: 0.66))
            }
            .frame(width: 24, height: 24)

        case .metro:
            ZStack {
                Rectangle().fill(Color(red: 0.12, green: 0.12, blue: 0.13))
                Rectangle().strokeBorder(Color.white.opacity(0.68), lineWidth: 1.3)
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white)
            }
            .frame(width: 24, height: 24)
        }
    }

    @ViewBuilder
    private var shortcutLabel: some View {
        if isRecording {
            HStack(spacing: 6) {
                Image(systemName: "keyboard")
                    .font(.system(size: 11, weight: .semibold))
                Text("Press shortcut")
                    .font(theme.isPixelArt ? .peakmonPixel(size: 10) : .system(size: 12, weight: .medium))
            }
            .foregroundStyle(theme == .liquidGlass ? Color.blue : Color.white)
            .frame(minWidth: 132, minHeight: 28)
            .padding(.horizontal, 8)
            .background {
                trayBackground(active: true)
            }
        } else {
            HStack(spacing: 4) {
                ForEach(Array(shortcutParts.enumerated()), id: \.offset) { index, part in
                    ShortcutKeycap(
                        text: part,
                        isPrimary: index == shortcutParts.count - 1,
                        seed: index * 17 + part.count,
                    )
                }
            }
            .frame(minWidth: 132, minHeight: 28)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background {
                trayBackground(active: false)
            }
        }
    }

    @ViewBuilder
    private func trayBackground(active: Bool) -> some View {
        switch theme {
        case .liquidGlass:
            RoundedRectangle(cornerRadius: 8)
                .fill(active ? Color.blue.opacity(0.10) : Color.gray.opacity(0.10))
                .overlay {
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(active ? Color.blue.opacity(0.35) : Color.gray.opacity(0.20), lineWidth: active ? 0.8 : 0.5)
                }

        case .minecraft:
            ZStack {
                Rectangle().fill(Color(red: 0.09, green: 0.09, blue: 0.11))
                Rectangle().strokeBorder(active ? Color(red: 0.38, green: 0.94, blue: 0.24) : Color.black.opacity(0.9), lineWidth: 1.8)
            }

        case .terraria:
            let gold = Color(red: 0.96, green: 0.78, blue: 0.30)
            ZStack {
                VoxelNotchedRectShape(notch: 2.5)
                    .fill(Color(red: 0.06, green: 0.09, blue: 0.22))
                VoxelNotchedRectShape(notch: 2.5)
                    .stroke(active ? gold : gold.opacity(0.50), lineWidth: 1.4)
            }

        case .isaac:
            let ink = Color(red: 0.05, green: 0.03, blue: 0.03)
            let shape = IsaacWobblyRectShape(seed: 83, amplitude: 0.9)
            ZStack {
                shape.fill(active ? Color(red: 0.42, green: 0.11, blue: 0.13) : Color(red: 0.12, green: 0.09, blue: 0.09))
                shape.stroke(ink, lineWidth: 2.0)
            }

        case .metro:
            ZStack {
                Rectangle().fill(Color(red: 0.09, green: 0.09, blue: 0.10))
                Rectangle().strokeBorder(active ? (Color(hex: "#0078D7") ?? .blue) : Color.white.opacity(0.45), lineWidth: 1.3)
            }
        }
    }

    private var shortcutParts: [String] {
        var parts: [String] = []
        if modifiers & Int(controlKey) != 0 { parts.append("⌃") }
        if modifiers & Int(optionKey) != 0 { parts.append("⌥") }
        if modifiers & Int(shiftKey) != 0 { parts.append("⇧") }
        if modifiers & Int(cmdKey) != 0 { parts.append("⌘") }
        parts.append(DashboardHotKey.displayString(keyCode: keyCode, modifiers: 0))
        return parts
    }

    private func toggleRecording() {
        if isRecording {
            stopRecording()
        } else {
            startRecording()
        }
    }

    private func startRecording() {
        stopRecording()
        isRecording = true
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if Int(event.keyCode) == Int(kVK_Escape) {
                stopRecording()
                return nil
            }

            let nextModifiers = DashboardHotKey.carbonModifiers(from: event.modifierFlags)
            guard DashboardHotKey.isValid(
                keyCode: Int(event.keyCode),
                carbonModifiers: nextModifiers,
            ) else {
                return nil
            }

            keyCode = Int(event.keyCode)
            modifiers = nextModifiers
            stopRecording()
            return nil
        }
    }

    private func stopRecording() {
        if let eventMonitor {
            NSEvent.removeMonitor(eventMonitor)
        }
        eventMonitor = nil
        isRecording = false
    }
}

private struct ShortcutKeycap: View {
    @Environment(\.peakmonTheme) private var theme
    let text: String
    let isPrimary: Bool
    let seed: Int

    private var usesPixelFont: Bool {
        theme.isPixelArt && text.allSatisfy(\.isASCII)
    }

    var body: some View {
        switch theme {
        case .liquidGlass:
            Text(text)
                .font(.system(size: isPrimary ? 13 : 12, weight: .semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.82)
                .frame(minWidth: isPrimary ? 28 : 20, minHeight: 22)
                .padding(.horizontal, isPrimary ? 3 : 0)
                .background(.background, in: .rect(cornerRadius: 5))
                .overlay {
                    RoundedRectangle(cornerRadius: 5)
                        .stroke(Color.gray.opacity(0.24), lineWidth: 0.5)
                }

        case .minecraft:
            Text(text)
                .font(usesPixelFont ? .peakmonPixel(size: 10.5) : .system(size: 11.5, weight: .bold))
                .foregroundStyle(isPrimary ? Color(red: 1.0, green: 0.88, blue: 0.36) : .white)
                .frame(minWidth: isPrimary ? 26 : 20, minHeight: 21)
                .padding(.horizontal, isPrimary ? 3 : 1)
                .background {
                    ZStack {
                        Rectangle().fill(Color(red: 0.36, green: 0.37, blue: 0.40))
                        VStack(spacing: 0) {
                            Rectangle().fill(Color.white.opacity(0.35)).frame(height: 1.5)
                            Spacer(minLength: 0)
                            Rectangle().fill(Color.black.opacity(0.55)).frame(height: 2)
                        }
                        Rectangle().strokeBorder(Color.black.opacity(0.92), lineWidth: 1.5)
                    }
                }

        case .terraria:
            let gold = Color(red: 0.96, green: 0.78, blue: 0.30)
            Text(text)
                .font(usesPixelFont ? .peakmonPixel(size: 10.5) : .system(size: 11.5, weight: .bold))
                .foregroundStyle(isPrimary ? gold : Color(red: 0.94, green: 0.94, blue: 1.0))
                .frame(minWidth: isPrimary ? 26 : 20, minHeight: 21)
                .padding(.horizontal, isPrimary ? 3 : 1)
                .background {
                    ZStack {
                        Rectangle().fill(Color(red: 0.14, green: 0.20, blue: 0.45))
                        Rectangle().strokeBorder(isPrimary ? gold : gold.opacity(0.55), lineWidth: 1.2)
                    }
                }

        case .isaac:
            let ink = Color(red: 0.05, green: 0.03, blue: 0.03)
            Text(text)
                .font(usesPixelFont ? .peakmonPixel(size: 10.5) : .system(size: 11.5, weight: .black))
                .foregroundStyle(isPrimary ? Color(red: 0.14, green: 0.08, blue: 0.06) : Color(red: 0.90, green: 0.83, blue: 0.72))
                .frame(minWidth: isPrimary ? 27 : 20, minHeight: 21)
                .padding(.horizontal, isPrimary ? 4 : 1)
                .background {
                    if isPrimary {
                        IsaacParchmentSurface(seed: seed + 13)
                    } else {
                        let shape = IsaacWobblyRectShape(seed: seed, amplitude: 0.7)
                        ZStack {
                            shape.fill(Color(red: 0.24, green: 0.19, blue: 0.17))
                            shape.stroke(ink, lineWidth: 1.7)
                        }
                    }
                }

        case .metro:
            Text(text)
                .font(.system(size: 12, weight: isPrimary ? .semibold : .regular))
                .foregroundStyle(.white)
                .frame(minWidth: isPrimary ? 26 : 20, minHeight: 21)
                .padding(.horizontal, isPrimary ? 3 : 1)
                .background(isPrimary ? (Color(hex: "#0078D7") ?? .blue) : Color(red: 0.15, green: 0.15, blue: 0.17))
                .overlay {
                    Rectangle().strokeBorder(Color.white.opacity(0.75), lineWidth: 1.2)
                }
        }
    }
}
