//
//  PeakmonStylizedControls.swift
//  PeakmonUI
//
//  Game-authentic and Metro-authentic interactive controls replacing
//  native macOS switches, checkboxes, pop-up pickers, segmented controls,
//  bordered buttons, and section dividers across all non-Liquid-Glass themes:
//    • isaac:     hand-inked wobbly stone lever slots + torn fibrous parchment
//                 sliders/dropdowns + blood-ichor lamps + scratched chisel rules
//    • minecraft: 3D sunken darkstone lever slots + raised chiseled voxel stone
//                 buttons + glowing emerald/redstone lamps
//    • terraria:  gilded royal sapphire plates + faceted ruby/mana crystal clasps
//                 + antique gold filigree rules
//    • metro:     authentic Windows 8 / Windows Phone 2pt rectangular wireframe
//                 switches with On/Off labels + 0pt sharp Modern UI combo boxes
//

import AppKit
import SwiftUI

// MARK: - Hand-Inked Wobbly / Stepped Voxel Control Shapes

/// Subtle hand-inked irregular rectangle for Isaac controls & chart frames (never a dead-straight CGRect!).
public struct IsaacWobblyRectShape: InsettableShape {
    public var seed: Int
    public var amplitude: CGFloat
    public var insetAmount: CGFloat = 0

    public init(seed: Int = 11, amplitude: CGFloat = 1.2) {
        self.seed = seed
        self.amplitude = amplitude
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
        guard w > 10, h > 8 else { return Path(rect) }

        let s = ((seed % 9_973) + 9_973) % 9_973
        func jit(_ idx: Int) -> CGFloat {
            let hval = ((s &* 1_103_515_245 &+ idx &* 12_345) >> 8) & 0xFF
            return (CGFloat(hval) / 127.5 - 1.0) * amplitude
        }

        let chipTL = min(4.5, min(w, h) * 0.16)
        let chipBR = min(4.0, min(w, h) * 0.15)
        let topSegs = max(3, min(8, Int(w / 48)))
        let sideSegs = max(2, min(5, Int(h / 44)))

        var p = Path()
        p.move(to: CGPoint(x: rect.minX + chipTL, y: rect.minY + 0.8 + jit(1)))
        for i in 1..<topSegs {
            let fx = CGFloat(i) / CGFloat(topSegs)
            p.addLine(to: CGPoint(x: rect.minX + w * fx, y: rect.minY + 0.8 + jit(10 + i)))
        }
        p.addLine(to: CGPoint(x: rect.maxX - 1.5, y: rect.minY + 1.2 + jit(2)))
        for i in 1..<sideSegs {
            let fy = CGFloat(i) / CGFloat(sideSegs)
            p.addLine(to: CGPoint(x: rect.maxX - 0.8 + jit(30 + i), y: rect.minY + h * fy))
        }
        p.addLine(to: CGPoint(x: rect.maxX - 0.8, y: rect.maxY - chipBR))
        p.addLine(to: CGPoint(x: rect.maxX - chipBR, y: rect.maxY - 0.8 + jit(3)))
        for i in 1..<topSegs {
            let fx = 1.0 - CGFloat(i) / CGFloat(topSegs)
            p.addLine(to: CGPoint(x: rect.minX + w * fx, y: rect.maxY - 0.8 + jit(50 + i)))
        }
        p.addLine(to: CGPoint(x: rect.minX + 1.4, y: rect.maxY - 1.2 + jit(4)))
        for i in 1..<sideSegs {
            let fy = 1.0 - CGFloat(i) / CGFloat(sideSegs)
            p.addLine(to: CGPoint(x: rect.minX + 0.8 + jit(70 + i), y: rect.minY + h * fy))
        }
        p.addLine(to: CGPoint(x: rect.minX + 0.8, y: rect.minY + chipTL))
        p.closeSubpath()
        return p
    }
}

/// Stepped pixel-corner notch shape for authentic Minecraft & Terraria GUI plaques and frames.
public struct VoxelNotchedRectShape: InsettableShape {
    public var notch: CGFloat
    public var insetAmount: CGFloat = 0

    public init(notch: CGFloat = 3.5) {
        self.notch = notch
    }

    public func inset(by amount: CGFloat) -> Self {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    public func path(in outerRect: CGRect) -> Path {
        let rect = outerRect.insetBy(dx: insetAmount, dy: insetAmount)
        let n = min(notch, min(rect.width, rect.height) * 0.22)
        guard n >= 1.5 else { return Path(rect) }

        var p = Path()
        // Top edge (after TL notch)
        p.move(to: CGPoint(x: rect.minX + n, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - n, y: rect.minY))
        // TR pixel step
        p.addLine(to: CGPoint(x: rect.maxX - n, y: rect.minY + n))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + n))
        // Right edge
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - n))
        // BR pixel step
        p.addLine(to: CGPoint(x: rect.maxX - n, y: rect.maxY - n))
        p.addLine(to: CGPoint(x: rect.maxX - n, y: rect.maxY))
        // Bottom edge
        p.addLine(to: CGPoint(x: rect.minX + n, y: rect.maxY))
        // BL pixel step
        p.addLine(to: CGPoint(x: rect.minX + n, y: rect.maxY - n))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - n))
        // Left edge
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + n))
        // TL pixel step
        p.addLine(to: CGPoint(x: rect.minX + n, y: rect.minY + n))
        p.closeSubpath()
        return p
    }
}

// MARK: - 1. Stylized Switch ToggleStyle (.peakmonSwitch())

public struct PeakmonSwitchToggleStyle: ToggleStyle {
    let theme: PeakmonTheme

    public init(theme: PeakmonTheme) {
        self.theme = theme
    }

    public func makeBody(configuration: Configuration) -> some View {
        Button {
            withAnimation(.easeOut(duration: 0.14)) {
                configuration.isOn.toggle()
            }
        } label: {
            switchGraphic(isOn: configuration.isOn)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(Text(configuration.isOn ? "On" : "Off"))
    }

    @ViewBuilder
    private func switchGraphic(isOn: Bool) -> some View {
        switch theme {
        case .liquidGlass:
            // Fallback capsule if ever invoked directly
            Capsule()
                .fill(isOn ? Color.accentColor : Color.secondary.opacity(0.28))
                .frame(width: 38, height: 22)
                .overlay(alignment: isOn ? .trailing : .leading) {
                    Circle()
                        .fill(.white)
                        .frame(width: 18, height: 18)
                        .padding(2)
                }

        case .minecraft:
            // Authentic 3D Sunken Redstone Lever / Voxel Stone Switch
            let outer = Color(red: 0.04, green: 0.04, blue: 0.05)
            let trough = isOn
                ? Color(red: 0.13, green: 0.32, blue: 0.11)
                : Color(red: 0.10, green: 0.10, blue: 0.12)
            let lamp = isOn
                ? Color(red: 0.38, green: 0.95, blue: 0.24)
                : Color(red: 0.34, green: 0.34, blue: 0.37)

            ZStack {
                Rectangle().fill(trough)
                // Sunken 3D slot bevel
                VStack(spacing: 0) {
                    Rectangle().fill(Color.black.opacity(0.75)).frame(height: 2)
                    Spacer(minLength: 0)
                    Rectangle().fill(Color.white.opacity(0.22)).frame(height: 1.5)
                }
                HStack {
                    if isOn {
                        Text("ON")
                            .font(.peakmonPixel(size: 8))
                            .foregroundStyle(Color(red: 0.62, green: 1.0, blue: 0.48))
                            .padding(.leading, 5)
                        Spacer(minLength: 0)
                    } else {
                        Spacer(minLength: 0)
                        Text("OFF")
                            .font(.peakmonPixel(size: 7.5))
                            .foregroundStyle(Color.white.opacity(0.45))
                            .padding(.trailing, 4)
                    }
                }
                // Raised 3D Chiseled Voxel Slider Block
                HStack {
                    if isOn { Spacer(minLength: 0) }
                    ZStack {
                        Rectangle().fill(Color(red: 0.48, green: 0.49, blue: 0.52))
                        Rectangle().strokeBorder(outer, lineWidth: 1.5)
                        VStack(spacing: 0) {
                            Rectangle().fill(Color.white.opacity(0.45)).frame(height: 1.5)
                            Spacer(minLength: 0)
                            Rectangle().fill(Color.black.opacity(0.50)).frame(height: 2)
                        }
                        .padding(1.5)
                        Rectangle()
                            .fill(lamp)
                            .frame(width: 4, height: 10)
                            .overlay {
                                Rectangle().stroke(Color.black.opacity(0.75), lineWidth: 1)
                            }
                    }
                    .frame(width: 21, height: 18)
                    if !isOn { Spacer(minLength: 0) }
                }
                .padding(2)

                Rectangle().strokeBorder(outer, lineWidth: 2)
            }
            .frame(width: 50, height: 22)

        case .terraria:
            // Gilded Royal Sapphire & Ruby/Mana Crystal Switch
            let ink = Color(red: 0.04, green: 0.03, blue: 0.11)
            let gold = Color(red: 0.96, green: 0.78, blue: 0.30)
            let trough = isOn
                ? Color(red: 0.14, green: 0.28, blue: 0.56)
                : Color(red: 0.07, green: 0.09, blue: 0.20)
            let gem = isOn
                ? Color(red: 0.30, green: 0.86, blue: 1.0)
                : Color(red: 0.35, green: 0.36, blue: 0.50)

            ZStack {
                VoxelNotchedRectShape(notch: 2.5)
                    .fill(trough)
                VoxelNotchedRectShape(notch: 2.5)
                    .stroke(ink, lineWidth: 2.2)
                VoxelNotchedRectShape(notch: 2.5)
                    .inset(by: 1.5)
                    .stroke(gold.opacity(isOn ? 0.95 : 0.55), lineWidth: 1.2)

                HStack {
                    if isOn { Spacer(minLength: 0) }
                    ZStack {
                        Rectangle()
                            .fill(
                                LinearGradient(
                                    colors: [
                                        isOn ? Color(red: 0.94, green: 0.24, blue: 0.34) : Color(red: 0.22, green: 0.25, blue: 0.44),
                                        isOn ? Color(red: 0.62, green: 0.10, blue: 0.20) : Color(red: 0.14, green: 0.16, blue: 0.30),
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom,
                                ),
                            )
                        Rectangle().strokeBorder(gold, lineWidth: 1.5)
                        Rectangle()
                            .fill(gem)
                            .frame(width: 5.5, height: 5.5)
                            .rotationEffect(.degrees(45))
                    }
                    .frame(width: 20, height: 16)
                    if !isOn { Spacer(minLength: 0) }
                }
                .padding(.horizontal, 3)
            }
            .frame(width: 48, height: 22)

        case .isaac:
            // Hand-Inked Chipped Stone Trough + Torn Parchment / Brimstone Blood Lever!
            let ink = Color(red: 0.06, green: 0.04, blue: 0.04)
            let shape = IsaacWobblyRectShape(seed: isOn ? 31 : 17, amplitude: 0.9)
            let trough = isOn
                ? Color(red: 0.56, green: 0.11, blue: 0.13)
                : Color(red: 0.12, green: 0.09, blue: 0.09)

            ZStack {
                shape.fill(Color.black.opacity(0.45)).offset(x: 1.5, y: 2)
                shape.fill(trough)
                // Glossy blood highlight inside active trough
                if isOn {
                    Rectangle()
                        .fill(Color(red: 0.92, green: 0.22, blue: 0.25).opacity(0.45))
                        .frame(height: 3)
                        .padding(.horizontal, 5)
                        .offset(y: -5)
                }

                HStack {
                    if isOn { Spacer(minLength: 0) }
                    ZStack {
                        IsaacParchmentSurface(seed: isOn ? 91 : 43)
                        Circle()
                            .fill(isOn ? Color(red: 0.86, green: 0.14, blue: 0.18) : Color(red: 0.26, green: 0.20, blue: 0.18))
                            .frame(width: 7, height: 7)
                            .overlay {
                                Circle().stroke(ink, lineWidth: 1.4)
                            }
                    }
                    .frame(width: 21, height: 17)
                    if !isOn { Spacer(minLength: 0) }
                }
                .padding(.horizontal, 3)

                shape.stroke(ink, lineWidth: 2.2)
            }
            .frame(width: 50, height: 23)

        case .metro:
            // Authentic Windows 8 / Windows Phone Rectangular Wireframe Switch + On/Off label!
            HStack(spacing: 8) {
                ZStack {
                    Rectangle()
                        .strokeBorder(Color.white.opacity(0.88), lineWidth: 1.8)

                    if isOn {
                        HStack(spacing: 0) {
                            Rectangle()
                                .fill(Color(hex: "#0078D7") ?? .blue)
                                .padding(.leading, 3.5)
                                .padding(.vertical, 3.5)
                            Rectangle()
                                .fill(Color.white)
                                .frame(width: 11)
                        }
                    } else {
                        HStack(spacing: 0) {
                            Rectangle()
                                .fill(Color.white.opacity(0.85))
                                .frame(width: 11)
                            Spacer(minLength: 0)
                        }
                    }
                }
                .frame(width: 44, height: 19)

                Text(isOn ? "On" : "Off")
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(Color.white.opacity(0.90))
                    .frame(minWidth: 22, alignment: .leading)
            }
        }
    }
}

private struct PeakmonSwitchModifier: ViewModifier {
    @Environment(\.peakmonTheme) private var theme

    @ViewBuilder
    func body(content: Content) -> some View {
        if theme == .liquidGlass {
            content
                .toggleStyle(.switch)
                .controlSize(.small)
        } else {
            content
                .toggleStyle(PeakmonSwitchToggleStyle(theme: theme))
        }
    }
}

// MARK: - 2. Stylized Checkbox ToggleStyle (.peakmonCheckbox())

public struct PeakmonCheckboxToggleStyle: ToggleStyle {
    let theme: PeakmonTheme

    public init(theme: PeakmonTheme) {
        self.theme = theme
    }

    public func makeBody(configuration: Configuration) -> some View {
        Button {
            withAnimation(.easeOut(duration: 0.12)) {
                configuration.isOn.toggle()
            }
        } label: {
            HStack(spacing: 8) {
                boxGraphic(isOn: configuration.isOn)
                configuration.label
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func boxGraphic(isOn: Bool) -> some View {
        switch theme {
        case .liquidGlass:
            RoundedRectangle(cornerRadius: 4)
                .fill(isOn ? Color.accentColor : Color.secondary.opacity(0.18))
                .frame(width: 15, height: 15)
                .overlay {
                    if isOn {
                        Image(systemName: "checkmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white)
                    }
                }

        case .minecraft:
            ZStack {
                Rectangle().fill(Color(red: 0.11, green: 0.11, blue: 0.13))
                Rectangle().strokeBorder(Color.black.opacity(0.9), lineWidth: 1.5)
                if isOn {
                    Rectangle()
                        .fill(Color(red: 0.38, green: 0.94, blue: 0.24))
                        .padding(3)
                }
            }
            .frame(width: 15, height: 15)

        case .terraria:
            let gold = Color(red: 0.96, green: 0.78, blue: 0.30)
            ZStack {
                Rectangle().fill(Color(red: 0.08, green: 0.11, blue: 0.26))
                Rectangle().strokeBorder(gold.opacity(isOn ? 0.95 : 0.55), lineWidth: 1.5)
                if isOn {
                    Rectangle()
                        .fill(Color(red: 0.34, green: 0.86, blue: 1.0))
                        .frame(width: 6.5, height: 6.5)
                        .rotationEffect(.degrees(45))
                }
            }
            .frame(width: 15, height: 15)

        case .isaac:
            let ink = Color(red: 0.06, green: 0.04, blue: 0.04)
            let shape = IsaacWobblyRectShape(seed: 23, amplitude: 0.7)
            ZStack {
                shape.fill(isOn ? Color(red: 0.82, green: 0.73, blue: 0.58) : Color(red: 0.14, green: 0.11, blue: 0.10))
                shape.stroke(ink, lineWidth: 1.8)
                if isOn {
                    Image(systemName: "xmark")
                        .font(.system(size: 9.5, weight: .black))
                        .foregroundStyle(Color(red: 0.68, green: 0.10, blue: 0.13))
                }
            }
            .frame(width: 16, height: 16)

        case .metro:
            ZStack {
                Rectangle()
                    .fill(isOn ? (Color(hex: "#0078D7") ?? .blue) : Color.clear)
                Rectangle()
                    .strokeBorder(Color.white.opacity(0.85), lineWidth: 1.5)
                if isOn {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(.white)
                }
            }
            .frame(width: 15, height: 15)
        }
    }
}

private struct PeakmonCheckboxModifier: ViewModifier {
    @Environment(\.peakmonTheme) private var theme

    @ViewBuilder
    func body(content: Content) -> some View {
        if theme == .liquidGlass {
            content
                .toggleStyle(.checkbox)
                .controlSize(.small)
        } else {
            content
                .toggleStyle(PeakmonCheckboxToggleStyle(theme: theme))
        }
    }
}

// MARK: - 3. Stylized Dropdown Menu Picker (PeakmonDropdownPicker)

public struct PeakmonPickerOption<Value: Hashable>: Identifiable {
    public let value: Value
    public let label: String
    public var id: Value { value }

    public init(_ label: String, value: Value) {
        self.label = label
        self.value = value
    }
}

@MainActor
private final class PeakmonPopupAnchorBox {
    weak var view: NSView?
}

private struct PeakmonPopupAnchorRepresentable: NSViewRepresentable {
    let box: PeakmonPopupAnchorBox

    func makeNSView(context _: Context) -> NSView {
        let view = NSView()
        box.view = view
        return view
    }

    func updateNSView(_ nsView: NSView, context _: Context) {
        box.view = nsView
    }
}

@MainActor
private final class PeakmonPopupActionTarget: NSObject {
    let action: () -> Void

    init(action: @escaping () -> Void) {
        self.action = action
    }

    @objc func invoke(_: NSMenuItem) {
        action()
    }
}

public struct PeakmonDropdownPicker<Value: Hashable>: View {
    @Environment(\.peakmonTheme) private var theme

    let title: String
    @Binding var selection: Value
    let options: [PeakmonPickerOption<Value>]

    @State private var anchorBox = PeakmonPopupAnchorBox()
    @State private var activeMenuTargets: [PeakmonPopupActionTarget] = []

    public init(
        _ title: String = "",
        selection: Binding<Value>,
        options: [PeakmonPickerOption<Value>],
    ) {
        self.title = title
        _selection = selection
        self.options = options
    }

    private var currentLabel: String {
        options.first(where: { $0.value == selection })?.label ?? ""
    }

    public var body: some View {
        if theme == .liquidGlass {
            Picker(title, selection: $selection) {
                ForEach(options) { opt in
                    Text(LocalizedStringKey(opt.label)).tag(opt.value)
                }
            }
            .labelsHidden()
            .fixedSize()
        } else {
            Button {
                presentPopupMenu()
            } label: {
                dropdownFace
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .background {
                PeakmonPopupAnchorRepresentable(box: anchorBox)
            }
            .fixedSize()
            .accessibilityLabel(Text(LocalizedStringKey(title)))
            .accessibilityValue(Text(LocalizedStringKey(currentLabel)))
        }
    }

    private func presentPopupMenu() {
        let menu = NSMenu(title: title)
        var targets: [PeakmonPopupActionTarget] = []
        var selectedItem: NSMenuItem?

        for opt in options {
            let localizedTitle = Bundle.main.localizedString(forKey: opt.label, value: opt.label, table: nil)
            let target = PeakmonPopupActionTarget {
                selection = opt.value
            }
            targets.append(target)
            let item = NSMenuItem(title: localizedTitle, action: #selector(PeakmonPopupActionTarget.invoke(_:)), keyEquivalent: "")
            item.target = target
            if opt.value == selection {
                item.state = .on
                selectedItem = item
            }
            menu.addItem(item)
        }

        activeMenuTargets = targets
        if let view = anchorBox.view {
            menu.minimumWidth = max(112, view.bounds.width)
            menu.popUp(positioning: selectedItem, at: NSPoint(x: 0, y: view.bounds.height + 4), in: view)
        } else {
            menu.popUp(positioning: selectedItem, at: NSEvent.mouseLocation, in: nil)
        }
    }

    @ViewBuilder
    private var dropdownFace: some View {
        switch theme {
        case .liquidGlass:
            EmptyView()

        case .minecraft:
            let outer = Color(red: 0.04, green: 0.04, blue: 0.05)
            HStack(spacing: 10) {
                Text(LocalizedStringKey(currentLabel))
                    .font(.peakmonPixel(size: 10.5))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.92), radius: 0, x: 1.5, y: 1.5)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text("▾")
                    .font(.peakmonPixel(size: 9))
                    .foregroundStyle(Color(red: 1.0, green: 0.88, blue: 0.36))
            }
            .frame(minWidth: 88)
            .padding(.horizontal, 10)
            .padding(.vertical, 5.5)
            .background {
                ZStack {
                    Rectangle().fill(Color(red: 0.38, green: 0.39, blue: 0.42))
                    VStack(spacing: 0) {
                        Rectangle().fill(Color.white.opacity(0.38)).frame(height: 1.5)
                        Spacer(minLength: 0)
                        Rectangle().fill(Color.black.opacity(0.50)).frame(height: 2)
                    }
                    .padding(1.5)
                    Rectangle().strokeBorder(outer, lineWidth: 2)
                }
            }

        case .terraria:
            let gold = Color(red: 0.96, green: 0.78, blue: 0.30)
            let ink = Color(red: 0.04, green: 0.03, blue: 0.11)
            HStack(spacing: 10) {
                Text(LocalizedStringKey(currentLabel))
                    .font(.peakmonPixel(size: 10.5))
                    .foregroundStyle(Color(red: 0.99, green: 0.93, blue: 0.76))
                    .shadow(color: .black.opacity(0.9), radius: 0, x: 1, y: 1)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(gold)
            }
            .frame(minWidth: 88)
            .padding(.horizontal, 10)
            .padding(.vertical, 5.5)
            .background {
                ZStack {
                    VoxelNotchedRectShape(notch: 2.5)
                        .fill(Color(red: 0.12, green: 0.18, blue: 0.42))
                    VoxelNotchedRectShape(notch: 2.5)
                        .stroke(ink, lineWidth: 2)
                    VoxelNotchedRectShape(notch: 2.5)
                        .inset(by: 1.5)
                        .stroke(gold.opacity(0.88), lineWidth: 1.2)
                }
            }

        case .isaac:
            // Authentic Deckle-Torn Fibrous Aged-Parchment Scrap Dropdown!
            let inkText = Color(red: 0.13, green: 0.08, blue: 0.06)
            HStack(spacing: 10) {
                Text(LocalizedStringKey(currentLabel))
                    .font(.peakmonPixel(size: 10.5))
                    .foregroundStyle(inkText)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Image(systemName: "arrowtriangle.down.fill")
                    .font(.system(size: 7.5, weight: .black))
                    .foregroundStyle(Color(red: 0.48, green: 0.12, blue: 0.12))
            }
            .frame(minWidth: 88)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background {
                IsaacParchmentSurface(seed: currentLabel.count * 19 + 7)
            }

        case .metro:
            // Authentic Windows 8 / Windows Phone 1.5pt White-Wireframe Combo Box!
            HStack(spacing: 12) {
                Text(LocalizedStringKey(currentLabel))
                    .font(.system(size: 12.5, weight: .regular))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .regular))
                    .foregroundStyle(Color.white.opacity(0.82))
            }
            .frame(minWidth: 108)
            .padding(.horizontal, 10)
            .padding(.vertical, 5.5)
            .background(Color(red: 0.09, green: 0.09, blue: 0.10))
            .overlay {
                Rectangle().strokeBorder(Color.white.opacity(0.82), lineWidth: 1.5)
            }
        }
    }
}

// MARK: - 4. Stylized Segmented Switcher (PeakmonSegmentedPicker)

public struct PeakmonSegmentedPicker<Value: Hashable>: View {
    @Environment(\.peakmonTheme) private var theme

    @Binding var selection: Value
    let options: [PeakmonPickerOption<Value>]

    public init(
        selection: Binding<Value>,
        options: [PeakmonPickerOption<Value>],
    ) {
        _selection = selection
        self.options = options
    }

    public var body: some View {
        if theme == .liquidGlass {
            Picker("", selection: $selection) {
                ForEach(options) { opt in
                    Text(LocalizedStringKey(opt.label)).tag(opt.value)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
        } else {
            HStack(spacing: theme == .metro ? 0 : 3) {
                ForEach(options) { opt in
                    let active = opt.value == selection
                    Button {
                        withAnimation(.easeOut(duration: 0.14)) {
                            selection = opt.value
                        }
                    } label: {
                        segmentFace(label: opt.label, active: active)
                    }
                    .buttonStyle(.plain)
                }
            }
            .fixedSize()
        }
    }

    @ViewBuilder
    private func segmentFace(label: String, active: Bool) -> some View {
        switch theme {
        case .liquidGlass:
            EmptyView()

        case .minecraft:
            Text(LocalizedStringKey(label))
                .font(.peakmonPixel(size: 10))
                .foregroundStyle(active ? Color(red: 1.0, green: 0.88, blue: 0.36) : Color.white.opacity(0.75))
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(active ? Color(red: 0.32, green: 0.22, blue: 0.13) : Color(red: 0.14, green: 0.14, blue: 0.16))
                .overlay {
                    Rectangle().strokeBorder(
                        active ? Color(red: 0.38, green: 0.88, blue: 0.24) : Color.black.opacity(0.85),
                        lineWidth: active ? 1.8 : 1.4,
                    )
                }

        case .terraria:
            let gold = Color(red: 0.96, green: 0.78, blue: 0.30)
            Text(LocalizedStringKey(label))
                .font(.peakmonPixel(size: 10))
                .foregroundStyle(active ? .white : Color.white.opacity(0.72))
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(active ? Color(red: 0.18, green: 0.42, blue: 0.76) : Color(red: 0.09, green: 0.12, blue: 0.28))
                .overlay {
                    Rectangle().strokeBorder(active ? gold : gold.opacity(0.35), lineWidth: 1.4)
                }

        case .isaac:
            let ink = Color(red: 0.06, green: 0.04, blue: 0.04)
            Text(LocalizedStringKey(label))
                .font(.peakmonPixel(size: 10))
                .foregroundStyle(active ? Color(red: 0.13, green: 0.08, blue: 0.06) : Color(red: 0.84, green: 0.78, blue: 0.70))
                .padding(.horizontal, 10)
                .padding(.vertical, 4.5)
                .background {
                    if active {
                        IsaacParchmentSurface(seed: label.count * 29 + 5)
                    } else {
                        ZStack {
                            IsaacWobblyRectShape(seed: 19, amplitude: 0.7).fill(Color(red: 0.15, green: 0.11, blue: 0.10))
                            IsaacWobblyRectShape(seed: 19, amplitude: 0.7).stroke(ink, lineWidth: 1.6)
                        }
                    }
                }

        case .metro:
            Text(LocalizedStringKey(label))
                .font(.system(size: 11.5, weight: active ? .semibold : .regular))
                .foregroundStyle(.white)
                .padding(.horizontal, 11)
                .padding(.vertical, 4.5)
                .background(active ? (Color(hex: "#0078D7") ?? .blue) : Color(red: 0.12, green: 0.12, blue: 0.13))
                .overlay {
                    Rectangle().strokeBorder(Color.white.opacity(0.72), lineWidth: 1.2)
                }
        }
    }
}

// MARK: - 5. Stylized Action ButtonStyle (.peakmonActionButton())

public struct PeakmonActionButtonStyle: ButtonStyle {
    let theme: PeakmonTheme

    public init(theme: PeakmonTheme) {
        self.theme = theme
    }

    public func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        Group {
            switch theme {
            case .liquidGlass:
                configuration.label
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.quaternary, in: .rect(cornerRadius: 7))

            case .minecraft:
                configuration.label
                    .font(.peakmonPixel(size: 10))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.9), radius: 0, x: 1, y: 1)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background {
                        ZStack {
                            Rectangle().fill(pressed ? Color(red: 0.30, green: 0.31, blue: 0.34) : Color(red: 0.40, green: 0.41, blue: 0.44))
                            VStack(spacing: 0) {
                                Rectangle().fill(Color.white.opacity(pressed ? 0.15 : 0.36)).frame(height: 1.5)
                                Spacer(minLength: 0)
                                Rectangle().fill(Color.black.opacity(0.50)).frame(height: 2)
                            }
                            .padding(1.5)
                            Rectangle().strokeBorder(Color.black.opacity(0.92), lineWidth: 2)
                        }
                    }

            case .terraria:
                let gold = Color(red: 0.96, green: 0.78, blue: 0.30)
                configuration.label
                    .font(.peakmonPixel(size: 10))
                    .foregroundStyle(Color(red: 0.99, green: 0.92, blue: 0.74))
                    .shadow(color: .black.opacity(0.9), radius: 0, x: 1, y: 1)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background {
                        ZStack {
                            VoxelNotchedRectShape(notch: 2.5)
                                .fill(pressed ? Color(red: 0.10, green: 0.14, blue: 0.32) : Color(red: 0.15, green: 0.21, blue: 0.46))
                            VoxelNotchedRectShape(notch: 2.5)
                                .stroke(Color(red: 0.04, green: 0.03, blue: 0.11), lineWidth: 2)
                            VoxelNotchedRectShape(notch: 2.5)
                                .inset(by: 1.5)
                                .stroke(gold.opacity(0.85), lineWidth: 1.2)
                        }
                    }

            case .isaac:
                let ink = Color(red: 0.06, green: 0.04, blue: 0.04)
                let shape = IsaacWobblyRectShape(seed: 37, amplitude: 0.9)
                configuration.label
                    .font(.peakmonPixel(size: 10))
                    .foregroundStyle(Color(red: 0.92, green: 0.85, blue: 0.73))
                    .shadow(color: .black.opacity(0.92), radius: 0, x: 1, y: 1)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background {
                        ZStack {
                            shape.fill(Color.black.opacity(0.45)).offset(x: 1.5, y: 2)
                            shape.fill(pressed ? Color(red: 0.16, green: 0.12, blue: 0.11) : Color(red: 0.23, green: 0.18, blue: 0.16))
                            shape.stroke(ink, lineWidth: 2.0)
                        }
                    }

            case .metro:
                configuration.label
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(pressed ? Color.white.opacity(0.18) : Color(red: 0.16, green: 0.16, blue: 0.18))
                    .overlay {
                        Rectangle().strokeBorder(Color.white.opacity(0.75), lineWidth: 1.5)
                    }
            }
        }
        .scaleEffect(pressed ? 0.985 : 1.0)
    }
}

private struct PeakmonActionButtonModifier: ViewModifier {
    @Environment(\.peakmonTheme) private var theme

    @ViewBuilder
    func body(content: Content) -> some View {
        if theme == .liquidGlass {
            content
                .buttonStyle(.bordered)
                .controlSize(.small)
        } else {
            content
                .buttonStyle(PeakmonActionButtonStyle(theme: theme))
        }
    }
}

// MARK: - 6. Stylized Section Divider (PeakmonDivider)

public struct PeakmonDivider: View {
    @Environment(\.peakmonTheme) private var theme

    public init() {}

    public var body: some View {
        switch theme {
        case .liquidGlass:
            Divider().opacity(0.55)

        case .minecraft:
            VStack(spacing: 0) {
                Rectangle().fill(Color.black.opacity(0.55)).frame(height: 1.5)
                Rectangle().fill(Color.white.opacity(0.14)).frame(height: 1)
            }

        case .terraria:
            let gold = Color(red: 0.96, green: 0.78, blue: 0.30)
            HStack(spacing: 6) {
                Rectangle().fill(gold.opacity(0.28)).frame(height: 1)
                Rectangle()
                    .fill(gold.opacity(0.70))
                    .frame(width: 4.5, height: 4.5)
                    .rotationEffect(.degrees(45))
                Rectangle().fill(gold.opacity(0.28)).frame(height: 1)
            }

        case .isaac:
            VStack(spacing: 0) {
                Rectangle().fill(Color.black.opacity(0.46)).frame(height: 1.5)
                Rectangle().fill(Color(red: 0.90, green: 0.80, blue: 0.68).opacity(0.08)).frame(height: 1)
            }

        case .metro:
            Rectangle()
                .fill(Color.white.opacity(0.14))
                .frame(height: 1)
        }
    }
}

public extension View {
    func peakmonSwitch() -> some View {
        modifier(PeakmonSwitchModifier())
    }

    func peakmonCheckbox() -> some View {
        modifier(PeakmonCheckboxModifier())
    }

    func peakmonActionButton() -> some View {
        modifier(PeakmonActionButtonModifier())
    }
}
