import AppKit
import SwiftUI

enum NotchAnimationStyle: String, CaseIterable, Identifiable {
    case fluid = "Fluid"
    case snappy = "Snappy"
    case bouncy = "Bouncy"
    case minimal = "Minimal"
    var id: String { rawValue }
}

/// Single source of truth for all notch motion curves.
/// Respects Reduce Motion, Low Power Mode, user style preset, and speed multiplier (0.5x–1.5x).
enum MotionTokens {
    static var style: NotchAnimationStyle {
        NotchAnimationStyle(rawValue: UserDefaults.standard.string(forKey: "notchAnimationStyle") ?? "") ?? .fluid
    }

    static var speedMultiplier: Double {
        let raw = UserDefaults.standard.double(forKey: "notchAnimationSpeed")
        guard raw > 0 else { return 1.0 }
        return min(max(raw, 0.5), 1.5)
    }

    static var shouldReduceMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            || ProcessInfo.processInfo.isLowPowerModeEnabled
            || style == .minimal
    }

    static var hoverHint: Animation { spring(response: 0.28, damping: 0.75) }
    static var open: Animation { spring(response: 0.42, damping: 0.80) }
    static var close: Animation { spring(response: 0.34, damping: 0.95) }
    static var compactActivity: Animation { spring(response: 0.38, damping: 0.78) }
    static var switchModule: Animation { spring(response: 0.32, damping: 0.88) }

    private static func spring(response: Double, damping: Double) -> Animation {
        if shouldReduceMotion {
            return .easeOut(duration: 0.14)
        }
        let scale = 1.0 / speedMultiplier
        switch style {
        case .fluid:
            return .spring(response: response * scale, dampingFraction: damping, blendDuration: 0.08)
        case .snappy:
            return .spring(response: response * 0.78 * scale, dampingFraction: min(0.98, damping + 0.08), blendDuration: 0.04)
        case .bouncy:
            return .spring(response: response * 1.04 * scale, dampingFraction: max(0.58, damping - 0.16), blendDuration: 0.10)
        case .minimal:
            return .easeOut(duration: 0.14)
        }
    }
}
