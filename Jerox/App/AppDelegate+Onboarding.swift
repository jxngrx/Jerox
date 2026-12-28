import AppKit
import SwiftUI

extension AppDelegate {
    /// First run: the tour, once "hello" has been written. Closing it counts as seen.
    func showWelcomeIfNeeded() {
        if ProcessInfo.processInfo.environment["JEROX_SKIP_WELCOME"] == "1" { return }
        guard !UserDefaults.standard.bool(forKey: "didShowWelcome") else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + (HelloScreen.isOn ? HelloView.length + 0.3 : 0)) { self.showOnboarding() }
    }

    func showOnboarding() {
        let window = onboardingWindow ?? tourWindow("Welcome to Jerox", OnboardingView(step: UserDefaults.standard.integer(forKey: OnboardingView.stepKey)) { [weak self] in
            DispatchQueue.main.async { self?.onboardingWindow?.close() }
        })
        onboardingWindow = window
        bringToFront(window)
    }

    func tourWindow(_ title: String, _ view: OnboardingView) -> NSWindow {
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: OnboardingView.size), styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        window.title = title
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = .black
        let host = NSHostingView(rootView: view)
        // The notch hangs from the very top edge, under the title bar.
        host.sizingOptions = []
        host.safeAreaRegions = []
        window.contentView = host
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        return window
    }
}
