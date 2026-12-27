import Foundation
import SwiftUI

/// Shared contract for every Notch module so disabled modules use zero CPU and request no permissions.
protocol NotchModuleDescriptor {
    var id: String { get }
    var displayName: String { get }
    var symbol: String { get }
    var defaultEnabled: Bool { get }
    var requiredPermission: String? { get }
}

enum NotchModuleRegistry {
    static let all: [ModuleItem] = [
        ModuleItem(id: "jerox", displayName: "Jerox Bento", symbol: "lamp.desk.fill", defaultEnabled: true, requiredPermission: nil),
        ModuleItem(id: "media", displayName: "Music & Lyrics", symbol: "play.fill", defaultEnabled: true, requiredPermission: nil),
        ModuleItem(id: "ai", displayName: "AI Sessions", symbol: "bubble.left.and.text.bubble.right.fill", defaultEnabled: true, requiredPermission: nil),
        ModuleItem(id: "calendar", displayName: "Calendar", symbol: "calendar", defaultEnabled: true, requiredPermission: "Calendar"),
        ModuleItem(id: "countdowns", displayName: "Countdowns", symbol: "hourglass", defaultEnabled: true, requiredPermission: nil),
        ModuleItem(id: "finance", displayName: "Finance", symbol: "chart.line.uptrend.xyaxis", defaultEnabled: true, requiredPermission: nil),
        ModuleItem(id: "shelf", displayName: "Files Tray", symbol: "tray.fill", defaultEnabled: true, requiredPermission: nil),
        ModuleItem(id: "clipboard", displayName: "Clipboard", symbol: "doc.on.clipboard.fill", defaultEnabled: true, requiredPermission: nil),
        ModuleItem(id: "typewriter", displayName: "Typewriter", symbol: "keyboard", defaultEnabled: true, requiredPermission: nil),
        ModuleItem(id: "tools", displayName: "Quick Tools", symbol: "sparkles", defaultEnabled: true, requiredPermission: nil),
        ModuleItem(id: "more", displayName: "Notch+ Tools", symbol: "wand.and.stars", defaultEnabled: true, requiredPermission: nil),
        ModuleItem(id: "system", displayName: "System Pulse", symbol: "waveform.path.ecg", defaultEnabled: true, requiredPermission: nil),
    ]

    struct ModuleItem: NotchModuleDescriptor, Identifiable {
        let id: String
        let displayName: String
        let symbol: String
        let defaultEnabled: Bool
        let requiredPermission: String?
    }

    static func isEnabled(_ id: String) -> Bool {
        let key = "notchModuleEnabled.\(id)"
        guard UserDefaults.standard.object(forKey: key) != nil else { return true }
        return UserDefaults.standard.bool(forKey: key)
    }
}
