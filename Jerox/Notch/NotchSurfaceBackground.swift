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
            ZStack {
                if (UserDefaults.standard.object(forKey: "notchAmbientGlow") == nil || UserDefaults.standard.bool(forKey: "notchAmbientGlow")) {
                    shape.stroke(
                        LinearGradient(
                            colors: [
                                ambientAccent.opacity(mode == .closed ? 0.48 : 0.62),
                                Color.cyan.opacity(mode == .closed ? 0.24 : 0.36),
                                ambientAccent.opacity(mode == .closed ? 0.48 : 0.62),
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        ),
                        lineWidth: mode == .closed ? 1.2 : 1.5
                    )
                    .allowsHitTesting(false)
                }
                shape.stroke(
                    strokeColor,
                    lineWidth: isDropHighlighted ? 1.6 : 0.8
                )
            }
        )
    }

    private var solidLayer: some View {
        Group {
            if theme == .aurora {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: mode == .closed)) { ctx in
                    let t = ctx.date.timeIntervalSinceReferenceDate * 0.45
                    let x1 = 0.5 + 0.35 * sin(t)
                    let y1 = 0.35 + 0.25 * cos(t * 0.8)
                    let x2 = 0.5 - 0.35 * cos(t * 0.7)
                    let y2 = 0.7 + 0.22 * sin(t * 0.9)
                    shape.fill(Color(red: 0.04, green: 0.045, blue: 0.09).opacity(opacity))
                        .overlay(
                            shape.fill(
                                RadialGradient(
                                    colors: [Color(red: 0.36, green: 0.34, blue: 0.98).opacity(0.45), .clear],
                                    center: UnitPoint(x: x1, y: y1),
                                    startRadius: 10,
                                    endRadius: 280
                                )
                            )
                        )
                        .overlay(
                            shape.fill(
                                RadialGradient(
                                    colors: [Color(red: 0.14, green: 0.78, blue: 0.88).opacity(0.32), .clear],
                                    center: UnitPoint(x: x2, y: y2),
                                    startRadius: 10,
                                    endRadius: 260
                                )
                            )
                        )
                }
            } else {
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
        }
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
