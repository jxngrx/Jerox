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
        ModuleItem(id: "jerox", displayName: "Jerox", symbol: "lamp.desk.fill", defaultEnabled: true, requiredPermission: nil),
        ModuleItem(id: "media", displayName: "Media", symbol: "play.fill", defaultEnabled: true, requiredPermission: nil),
        ModuleItem(id: "ai", displayName: "AI sessions", symbol: "bubble.left.and.text.bubble.right.fill", defaultEnabled: true, requiredPermission: nil),
        ModuleItem(id: "calendar", displayName: "Calendar", symbol: "calendar", defaultEnabled: false, requiredPermission: "Calendar"),
        ModuleItem(id: "countdowns", displayName: "Countdowns", symbol: "hourglass", defaultEnabled: false, requiredPermission: nil),
        ModuleItem(id: "finance", displayName: "Finance", symbol: "chart.line.uptrend.xyaxis", defaultEnabled: true, requiredPermission: nil),
        ModuleItem(id: "shelf", displayName: "Tray", symbol: "tray.fill", defaultEnabled: true, requiredPermission: nil),
        ModuleItem(id: "clipboard", displayName: "Clipboard", symbol: "doc.on.clipboard.fill", defaultEnabled: true, requiredPermission: nil),
        ModuleItem(id: "typewriter", displayName: "Typewriter", symbol: "keyboard", defaultEnabled: false, requiredPermission: nil),
        ModuleItem(id: "tools", displayName: "Tools", symbol: "sparkles", defaultEnabled: false, requiredPermission: nil),
        ModuleItem(id: "more", displayName: "Utilities", symbol: "wand.and.stars", defaultEnabled: false, requiredPermission: nil),
        ModuleItem(id: "system", displayName: "System", symbol: "waveform.path.ecg", defaultEnabled: false, requiredPermission: nil),
    ]

    struct ModuleItem: NotchModuleDescriptor, Identifiable {
        let id: String
        let displayName: String
        let symbol: String
        let defaultEnabled: Bool
        let requiredPermission: String?
    }

    static func isEnabled(_ id: String) -> Bool {
        UserDefaults.standard.object(forKey: key(id)) as? Bool ?? all.first { $0.id == id }?.defaultEnabled ?? true
    }

    static func setEnabled(_ id: String, _ on: Bool) {
        UserDefaults.standard.set(on, forKey: key(id))
    }

    private static func key(_ id: String) -> String { "notchModuleEnabled.\(id)" }
}

extension NotchTab {
    var module: String {
        switch self {
        case .nook: "jerox"
        case .home: "media"
        default: String(describing: self)
        }
    }

    /// The tabs in the dock: the ones switched on in Settings, plus an open one reached from a menu.
    static func shown(active: NotchTab? = nil) -> [NotchTab] {
        allCases.filter { tab in
            tab == .nook || tab == active
                || (NotchModuleRegistry.isEnabled(tab.module) && (tab != .finance || PackStore.shared.isInstalled("finance")))
        }
    }
}
