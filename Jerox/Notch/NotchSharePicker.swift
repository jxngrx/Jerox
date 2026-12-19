import AppKit
import Foundation

enum NotchSharePicker {
    static func show(for urls: [URL], relativeTo anchorView: NSView? = nil) {
        guard !urls.isEmpty else { return }
        let picker = NSSharingServicePicker(items: urls)
        if let view = anchorView ?? NSApp.keyWindow?.contentView {
            let bounds = NSRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
            picker.show(relativeTo: bounds, of: view, preferredEdge: .minY)
        } else if let window = NSApp.windows.first(where: { $0.isVisible }), let view = window.contentView {
            let bounds = NSRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
            picker.show(relativeTo: bounds, of: view, preferredEdge: .minY)
        }
    }

    static func revealInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    static func performHaptic() {
        guard NotchPreferences.hapticsEnabled else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }
}
