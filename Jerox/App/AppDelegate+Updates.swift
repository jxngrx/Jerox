import AppKit
import Sparkle
import SwiftUI

extension AppDelegate {
    private static let lastSeenVersionKey = "lastSeenAppVersion"

    var currentAppVersionString: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "0.1"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    @objc func checkForUpdatesAction(_ sender: Any?) {
        updaterController.checkForUpdates(sender)
    }

    func showWhatsNewIfNeeded() {
        guard UserDefaults.standard.bool(forKey: "didShowWelcome") else {
            UserDefaults.standard.set(currentAppVersionString, forKey: Self.lastSeenVersionKey)
            return
        }
        let current = currentAppVersionString
        let lastSeen = UserDefaults.standard.string(forKey: Self.lastSeenVersionKey)
        if lastSeen == nil {
            UserDefaults.standard.set(current, forKey: Self.lastSeenVersionKey)
            return
        }
        guard lastSeen != current else { return }
        UserDefaults.standard.set(current, forKey: Self.lastSeenVersionKey)
        showWhatsNew()
    }

    func showWhatsNew() {
        let ver = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1"
        let window = whatsNewWindow ?? {
            let view = OnboardingView(
                onDone: { [weak self] in
                    DispatchQueue.main.async { self?.whatsNewWindow?.close() }
                },
                isUpdateMode: true,
                version: ver
            )
            let win = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 720, height: 560),
                styleMask: [.titled, .closable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            win.title = "What's New in Jerox"
            win.titleVisibility = .hidden
            win.titlebarAppearsTransparent = true
            win.isMovableByWindowBackground = true
            win.appearance = NSAppearance(named: .darkAqua)
            win.backgroundColor = NSColor(red: 0.032, green: 0.036, blue: 0.058, alpha: 1)
            win.isReleasedWhenClosed = false
            win.delegate = self
            win.contentView = NSHostingView(rootView: view)
            win.center()
            whatsNewWindow = win
            return win
        }()
        NSApp.setActivationPolicy(.regular)
        applyAppIcon()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }
}
