import AppKit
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
        JeroxUpdater.shared.checkForUpdates(sender)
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
        let window = whatsNewWindow ?? tourWindow("What's New in Jerox", OnboardingView(steps: TourStep.whatsNew, version: ver) { [weak self] in
            DispatchQueue.main.async { self?.whatsNewWindow?.close() }
        })
        whatsNewWindow = window
        bringToFront(window)
    }
}
