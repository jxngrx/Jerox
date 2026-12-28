import AppKit
import Foundation
import UniformTypeIdentifiers

/// Exports and imports all Jerox Notch, Nook, Trackpad & Theme preferences as a single JSON file.
enum NotchBackup {
    private static let allowedPrefixes = ["notch", "nook", "jerox", "trackpad", "theme"]

    @MainActor
    static func exportSettings() {
        let defaults = UserDefaults.standard.dictionaryRepresentation()
        var payload: [String: Any] = [:]
        for (key, value) in defaults where allowedPrefixes.contains(where: { key.hasPrefix($0) }) {
            if JSONSerialization.isValidJSONObject([key: value]) {
                payload[key] = value
            }
        }
        guard let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]) else {
            AppDelegate.shared?.showToast("Could not encode settings", isError: true)
            return
        }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "jerox-settings-backup.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try data.write(to: url, options: .atomic)
            AppDelegate.shared?.showToast("Exported \(payload.count) settings", isError: false)
        } catch {
            AppDelegate.shared?.showToast("Export failed: \(error.localizedDescription)", isError: true)
        }
    }

    @MainActor
    static func importSettings() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try Data(contentsOf: url)
            guard let dict = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                AppDelegate.shared?.showToast("Invalid backup file", isError: true)
                return
            }
            var count = 0
            for (key, value) in dict where allowedPrefixes.contains(where: { key.hasPrefix($0) }) {
                UserDefaults.standard.set(value, forKey: key)
                count += 1
            }
            AppDelegate.shared?.notch.refreshGeometryAndTheme()
            AppDelegate.shared?.showToast("Imported \(count) settings", isError: false)
        } catch {
            AppDelegate.shared?.showToast("Import failed: \(error.localizedDescription)", isError: true)
        }
    }
}
