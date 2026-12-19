import AppKit
import CoreGraphics
import Foundation
import SwiftUI

enum JeroxInk {
    // Black & Graymatter Obsidian System
    static let void = Color(red: 0.028, green: 0.032, blue: 0.044)       // #07080B
    static let canvas = Color(red: 0.044, green: 0.048, blue: 0.062)     // #0B0C10
    static let sidebar = Color(red: 0.056, green: 0.062, blue: 0.082)    // #0E1015
    static let card = Color(red: 0.082, green: 0.090, blue: 0.118)       // #15171E
    static let field = Color(red: 0.058, green: 0.064, blue: 0.086)      // #0F1016
    static let accent = Color(red: 0.12, green: 0.56, blue: 1.0)         // Electric Blue
    static let cyan = Color(red: 0.18, green: 0.80, blue: 0.98)
    static let violet = Color(red: 0.66, green: 0.38, blue: 1.0)
    static let emerald = Color(red: 0.16, green: 0.82, blue: 0.56)
    static let amber = Color(red: 1.0, green: 0.64, blue: 0.16)
    static let coral = Color(red: 1.0, green: 0.38, blue: 0.42)
    static let magenta = Color(red: 0.95, green: 0.36, blue: 0.72)
    static let graphite = Color(red: 0.10, green: 0.11, blue: 0.14)
    static let silver = LinearGradient(
        colors: [Color(red: 0.93, green: 0.94, blue: 0.96), Color(red: 0.62, green: 0.65, blue: 0.71)],
        startPoint: .top, endPoint: .bottom
    )
    static let danger = Color(red: 1.0, green: 0.32, blue: 0.35)
    static let ink = Color(red: 0.95, green: 0.96, blue: 0.98)
}

/// The Jerox mark, from the bundled app icon.
struct JeroxLogo: View {
    var size: CGFloat

    var body: some View {
        if let image = NSImage(named: "jerox-icon") {
            Image(nsImage: image).resizable().interpolation(.high).frame(width: size, height: size)
        }
    }
}


struct IconButtonStyle: ButtonStyle {
    var destructive = false
    @State private var hover = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(hover ? (destructive ? JeroxInk.danger : JeroxInk.accent) : Color.secondary)
            .background(
                Color.primary.opacity(configuration.isPressed ? 0.12 : hover ? 0.06 : 0),
                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
            )
            .onHover { hover = $0 }
    }
}

struct ToastView: View {
    var message: String
    var isError = true

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: isError ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                .foregroundStyle(isError ? JeroxInk.danger : JeroxInk.accent)
            Text(message).font(.system(size: 13, weight: .medium))
        }
        .padding(.horizontal, 16)
        .frame(height: 40)
        .jeroxPanel(radius: 20)
        .fixedSize()
    }
}

extension View {
    /// Shared chrome for every floating Jerox panel — Liquid Glass on macOS 26+.
    @ViewBuilder
    func jeroxPanel(radius: CGFloat = 12) -> some View {
        if #available(macOS 26, *) {
            self
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [Color.white.opacity(0.24), Color.white.opacity(0.06)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 0.8
                        )
                )
        } else {
            self
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(Color.primary.opacity(0.12), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
    }
}

func applyTheme(_ name: String) {
    switch name {
    case "light": NSApp.appearance = NSAppearance(named: .aqua)
    case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
    default: NSApp.appearance = nil
    }
}
