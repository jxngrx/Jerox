import AppKit
import SwiftUI

/// Renders the Notch shell in either crisp Solid mode or native macOS 26 Liquid Glass mode.
struct NotchSurfaceBackground: View {
    let shape: NotchShape
    let mode: NotchMode
    let style: NotchSurfaceStyle
    let theme: NotchThemePreset
    let opacity: Double
    let ambientAccent: Color
    let isDropHighlighted: Bool

    var body: some View {
        ZStack {
            if mode == .closed {
                shape.fill(Color.black)
            } else if style == .liquidGlass {
                liquidGlassLayer
            } else {
                solidLayer
            }

            if mode == .open {
                shape.fill(
                    RadialGradient(
                        colors: [
                            ambientAccent.opacity(style == .liquidGlass ? 0.22 : 0.14),
                            .clear
                        ],
                        center: .bottomLeading,
                        startRadius: 10,
                        endRadius: 340
                    )
                )
            }

            if isDropHighlighted {
                shape.fill(
                    LinearGradient(
                        colors: [Color.cyan.opacity(0.24), Color.blue.opacity(0.10)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
        }
        .overlay(
            shape.stroke(
                strokeColor,
                lineWidth: isDropHighlighted ? 1.6 : 0.8
            )
        )
        .shadow(
            color: .black.opacity(mode == .open ? (style == .liquidGlass ? 0.45 : 0.62) : 0.24),
            radius: mode == .open ? 24 : 8,
            y: 8
        )
    }

    private var solidLayer: some View {
        shape.fill(
            LinearGradient(
                colors: [
                    theme.baseColor.opacity(opacity),
                    theme.surfaceGradientEnd.opacity(opacity)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
    }

    @ViewBuilder
    private var liquidGlassLayer: some View {
        // Use material + tint/sheen instead of .glassEffect(in: customShape),
        // which can crash inside borderless animated NSPanels on macOS 26.
        shape
            .fill(.ultraThinMaterial)
            .overlay(shape.fill(theme.baseColor.opacity(max(0.42, min(0.72, opacity * 0.65)))))
            .overlay(
                shape.fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.16), .clear, Color.white.opacity(0.06)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            )
    }

    private var strokeColor: Color {
        if isDropHighlighted { return Color.cyan.opacity(0.95) }
        if mode != .open { return Color.white.opacity(0.05) }
        return style == .liquidGlass ? Color.white.opacity(0.24) : Color.white.opacity(0.11)
    }
}
