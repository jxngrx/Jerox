import AppKit

/// Minimal Bartender-lite menu bar hider using a chevron toggle and a wide spacer status item.
final class NotchMenuBarHider {
    static let shared = NotchMenuBarHider()

    private var toggleItem: NSStatusItem?
    private var spacerItem: NSStatusItem?
    private(set) var isHidden = false

    func setEnabled(_ enabled: Bool) {
        if enabled {
            if toggleItem == nil {
                let spacer = NSStatusBar.system.statusItem(withLength: 0)
                spacer.button?.isEnabled = false
                spacerItem = spacer

                let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
                item.button?.image = NSImage(systemSymbolName: "chevron.left", accessibilityDescription: "Toggle menu bar icons")
                item.button?.target = self
                item.button?.action = #selector(toggle)
                toggleItem = item
            }
        } else {
            if let toggleItem { NSStatusBar.system.removeStatusItem(toggleItem) }
            if let spacerItem { NSStatusBar.system.removeStatusItem(spacerItem) }
            self.toggleItem = nil
            self.spacerItem = nil
            isHidden = false
        }
    }

    @objc func toggle() {
        isHidden.toggle()
        spacerItem?.length = isHidden ? 10_000 : 0
        toggleItem?.button?.image = NSImage(
            systemSymbolName: isHidden ? "chevron.right" : "chevron.left",
            accessibilityDescription: "Toggle menu bar icons"
        )
        NotchSharePicker.performHaptic()
    }
}
