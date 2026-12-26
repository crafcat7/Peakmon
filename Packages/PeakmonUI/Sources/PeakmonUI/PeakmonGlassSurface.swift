//
//  PeakmonGlassSurface.swift
//  PeakmonUI
//
//  Shared panel surface treatment for the main window and popover.
//

import SwiftUI

private struct PeakmonGlassSurfaceModifier: ViewModifier {
    @Environment(\.peakmonTheme) private var theme
    @Environment(\.peakmonCardRole) private var envRole
    @Environment(\.colorScheme) private var colorScheme

    let tint: Color?
    let cornerRadius: CGFloat
    let tintOpacity: Double
    let showsMaterialHeader: Bool
    let explicitRole: PeakmonCardRole?

    private var resolvedRole: PeakmonCardRole {
        explicitRole ?? envRole
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        switch theme {
        case .liquidGlass:
            let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            if #available(macOS 26.0, *) {
                if let tint {
                    content
                        .glassEffect(.clear.tint(tint.opacity(tintOpacity)), in: shape)
                } else {
                    content
                        .glassEffect(.clear, in: shape)
                }
            } else {
                content
                    .background {
                        shape.fill(.thinMaterial)

                        if let tint {
                            shape.fill(
                                LinearGradient(
                                    colors: [tint.opacity(tintOpacity * 0.55), .clear],
                                    startPoint: .topLeading,
                                    endPoint: .center,
                                ),
                            )
                        }
                    }
            }

        case .minecraft:
            content
                .background {
                    MinecraftPanelChrome(
                        role: resolvedRole,
                        showsHeaderStrip: showsMaterialHeader,
                        isDark: colorScheme == .dark,
                    )
                    .equatable()
                    .allowsHitTesting(false)
                }

        case .terraria:
            content
                .background {
                    TerrariaPanelChrome(
                        role: resolvedRole,
                        isDark: colorScheme == .dark,
                    )
                    .equatable()
                    .allowsHitTesting(false)
                }

        case .isaac:
            content
                .background {
                    IsaacPanelChrome(
                        role: resolvedRole,
                        showsHeaderStrip: showsMaterialHeader,
                    )
                    .equatable()
                    .allowsHitTesting(false)
                }

        case .metro:
            let isLiveTile = showsMaterialHeader && resolvedRole.metroLiveTileColor != nil
            content
                .environment(\.peakmonMetroIsLiveTile, isLiveTile)
                .background {
                    MetroPanelChrome(
                        role: resolvedRole,
                        isLiveTile: isLiveTile,
                        tint: tint,
                    )
                    .equatable()
                    .allowsHitTesting(false)
                }
        }
    }
}

private struct PeakmonSurfaceStrokeModifier: ViewModifier {
    @Environment(\.peakmonTheme) private var theme

    let color: Color
    let cornerRadius: CGFloat
    let lineWidth: CGFloat

    @ViewBuilder
    func body(content: Content) -> some View {
        if theme == .liquidGlass {
            content.overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(color, lineWidth: lineWidth)
                    .allowsHitTesting(false)
            }
        } else {
            content
        }
    }
}

private struct PeakmonSurfaceClipModifier: ViewModifier {
    @Environment(\.peakmonTheme) private var theme
    let cornerRadius: CGFloat

    @ViewBuilder
    func body(content: Content) -> some View {
        if theme == .liquidGlass {
            content
                .contentShape(.rect(cornerRadius: cornerRadius))
                .clipShape(.rect(cornerRadius: cornerRadius, style: .continuous))
        } else {
            content
                .contentShape(Rectangle())
        }
    }
}

public extension View {
    func peakmonGlassSurface(
        tint: Color? = nil,
        cornerRadius: CGFloat = 14,
        tintOpacity: Double = 0.12,
        showsMaterialHeader: Bool = false,
        role: PeakmonCardRole? = nil,
    ) -> some View {
        modifier(PeakmonGlassSurfaceModifier(
            tint: tint,
            cornerRadius: cornerRadius,
            tintOpacity: tintOpacity,
            showsMaterialHeader: showsMaterialHeader,
            explicitRole: role,
        ))
    }

    func peakmonSurfaceStroke(
        _ color: Color,
        cornerRadius: CGFloat = 14,
        lineWidth: CGFloat = 0.5,
    ) -> some View {
        modifier(PeakmonSurfaceStrokeModifier(
            color: color,
            cornerRadius: cornerRadius,
            lineWidth: lineWidth,
        ))
    }

    func peakmonSurfaceClip(cornerRadius: CGFloat = 14) -> some View {
        modifier(PeakmonSurfaceClipModifier(cornerRadius: cornerRadius))
    }
}
