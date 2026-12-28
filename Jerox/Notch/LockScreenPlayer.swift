import AppKit
import SwiftUI

/// The fullscreen player on the lock screen. macOS has no public way to draw there, so the window goes into a
/// SkyLight space above the lock screen; when a macOS update removes that, nothing is shown.
/// The lower part of the screen stays free for the password field, and the window never takes the keyboard.
final class LockScreenPlayer {
    static let shared = LockScreenPlayer()
    static var isOn: Bool { UserDefaults.standard.object(forKey: "notchLockScreenPlayer") as? Bool ?? true }
    /// Share of the screen, from the bottom, that belongs to the password field.
    static let passwordShare = 0.26

    private var windows: [NSWindow] = []
    private var isLocked = false
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []

    func start(state: NotchState, media: NotchMediaMonitor) {
        guard observers.isEmpty else { return }
        observe(DistributedNotificationCenter.default(), "com.apple.screenIsLocked") { [weak self] in self?.isLocked = true; self?.show(state, media) }
        observe(DistributedNotificationCenter.default(), "com.apple.screenIsUnlocked") { [weak self] in self?.isLocked = false; self?.hide() }
        // Nothing to draw while the display is off.
        observe(NSWorkspace.shared.notificationCenter, NSWorkspace.screensDidSleepNotification.rawValue) { [weak self] in self?.hide() }
        observe(NSWorkspace.shared.notificationCenter, NSWorkspace.screensDidWakeNotification.rawValue) { [weak self] in
            if self?.isLocked == true { self?.show(state, media) }
        }
    }

    func stop() {
        hide()
        for (center, token) in observers { center.removeObserver(token) }
        observers = []
    }

    private func observe(_ center: NotificationCenter, _ name: String, _ action: @escaping () -> Void) {
        observers.append((center, center.addObserver(forName: .init(name), object: nil, queue: .main) { _ in action() }))
    }

    private func show(_ state: NotchState, _ media: NotchMediaMonitor) {
        hide()
        guard Self.isOn, let space = LockScreenSpace.shared else { return }
        for screen in NSScreen.screens {
            var frame = screen.frame
            let password = (frame.height * Self.passwordShare).rounded()
            frame.origin.y += password
            frame.size.height -= password
            let window = SilentPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.level = .screenSaver
            window.contentView = FirstClickView(rootView: LockScreenPlayerView(state: state, media: media))
            window.setFrame(frame, display: true)
            window.orderFrontRegardless()
            space.add(window)
            windows.append(window)
        }
    }

    private func hide() {
        windows.forEach { $0.close() }
        windows = []
    }

}

/// What is typed on the lock screen belongs to the password field.
final class SilentPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class FirstClickView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Appears once something plays, and stays when it is paused from here.
struct LockScreenPlayerView: View {
    var state: NotchState
    var media: NotchMediaMonitor
    @State private var hasPlayed = false

    var body: some View {
        ZStack {
            if hasPlayed && state.nowPlaying.hasTrack {
                NotchFullscreenPlayerView(state: state, media: media, onLockScreen: true) {}
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeOut(duration: 0.5), value: hasPlayed && state.nowPlaying.hasTrack)
        .onChange(of: state.nowPlaying.isPlaying, initial: true) { _, playing in if playing { hasPlayed = true } }
    }
}

/// A window-server space above the lock screen.
final class LockScreenSpace {
    static let shared = LockScreenSpace()

    private typealias Connection = @convention(c) () -> Int32
    private typealias ThreeNumbers = @convention(c) (Int32, Int32, Int32) -> Int32
    private typealias Show = @convention(c) (Int32, CFArray) -> Int32
    private typealias Add = @convention(c) (Int32, Int32, CFArray, Int32) -> Int32
    private let connection: Int32, space: Int32, addWindows: Add

    private init?() {
        guard let library = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW),
              let connect = dlsym(library, "SLSMainConnectionID"), let create = dlsym(library, "SLSSpaceCreate"),
              let level = dlsym(library, "SLSSpaceSetAbsoluteLevel"), let show = dlsym(library, "SLSShowSpaces"),
              let add = dlsym(library, "SLSSpaceAddWindowsAndRemoveFromSpaces") else { return nil }
        connection = unsafeBitCast(connect, to: Connection.self)()
        space = unsafeBitCast(create, to: ThreeNumbers.self)(connection, 1, 0)
        addWindows = unsafeBitCast(add, to: Add.self)
        guard space != 0 else { return nil }
        _ = unsafeBitCast(level, to: ThreeNumbers.self)(connection, space, 400)   // where notifications are shown over the lock screen
        _ = unsafeBitCast(show, to: Show.self)(connection, [space] as CFArray)
    }

    func add(_ window: NSWindow) { _ = addWindows(connection, space, [window.windowNumber] as CFArray, 7) }
}
