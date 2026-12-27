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

    // Adaptive native tokens matching jerox_macos_ui_prototype.html (Dark + Light)
    static let windowBG = adaptive(dark: (0.055, 0.055, 0.063), light: (0.961, 0.961, 0.969))
    static let sidebarBG = adaptive(dark: (0.082, 0.082, 0.090), light: (0.922, 0.922, 0.929))
    static let surface = adaptive(dark: (0.110, 0.110, 0.122), light: (1.0, 1.0, 1.0))
    static let controlBG = adaptive(dark: (0.149, 0.149, 0.165), light: (0.898, 0.898, 0.918))
    static let border = Color(nsColor: NSColor(name: nil) { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 1, alpha: 0.085)
            : NSColor(white: 0, alpha: 0.09)
    })
    static let borderStrong = Color(nsColor: NSColor(name: nil) { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 1, alpha: 0.14)
            : NSColor(white: 0, alpha: 0.16)
    })
    static let textPrimary = adaptive(dark: (0.961, 0.961, 0.969), light: (0.114, 0.114, 0.122))
    static let textSecondary = adaptive(dark: (0.631, 0.631, 0.659), light: (0.361, 0.361, 0.384))

    private static func adaptive(dark: (CGFloat, CGFloat, CGFloat), light: (CGFloat, CGFloat, CGFloat)) -> Color {
        Color(nsColor: NSColor(name: nil) { app in
            let isDark = app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let c = isDark ? dark : light
            return NSColor(red: c.0, green: c.1, blue: c.2, alpha: 1)
        })
    }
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
        self
            .background(JeroxInk.sidebarBG, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(JeroxInk.border, lineWidth: 1)
            )
    }
}

func resolvedColorScheme(_ name: String) -> ColorScheme? {
    switch name {
    case "light": .light
    case "dark": .dark
    default: nil
    }
}

func applyTheme(_ name: String) {
    switch name {
    case "light": NSApp.appearance = NSAppearance(named: .aqua)
    case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
    default: NSApp.appearance = nil
    }
}
