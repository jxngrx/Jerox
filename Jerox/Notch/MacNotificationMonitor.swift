import AppKit
import ApplicationServices

/// Shows the notifications of every app in the notch instead of at the top right.
///
/// macOS has no public way to do this, so Jerox reads the banner through Accessibility (the permission paste-back
/// already uses) and moves the window that draws it off the screen. The notification itself is untouched and stays in
/// Notification Center; opening Notification Center puts the window back.
final class MacNotificationMonitor {
    var onBanner: ((MacBanner, NSImage?) -> Void)?
    var onGone: ((String) -> Void)?

    /// Accessibility calls wait for another process, so they never run on the main thread.
    private let work = DispatchQueue(label: "com.jxngrx.jerox.notifications", qos: .userInteractive)
    private var observer: AXObserver?
    private var pid: pid_t = 0
    private var timer: Timer?

    // Only touched on `work`.
    private var center: AXUIElement?
    private var buttons: [String: (banner: AXUIElement, actions: [String: (AXUIElement, String)])] = [:]
    /// Banners given back to macOS because one of their buttons was used (a reply field opens there).
    private var released: Set<String> = []
    private var home = CGPoint.zero
    private var ticks = 0
    private var isWatching = false

    func start() {
        guard timer == nil else { return }
        connect()
        // Waits for the permission, and follows Notification Center when macOS restarts it.
        let t = Timer(timeInterval: 10, repeats: true) { [weak self] _ in self?.connect() }
        t.tolerance = 3
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        disconnect()
    }

    private func disconnect() {
        if let observer { CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes) }
        observer = nil
        pid = 0
        work.sync {
            for window in windows() { move(window, to: home) }
            center = nil
            buttons = [:]
        }
    }

    private func connect() {
        guard NotchPreferences.macNotificationsEnabled, AXIsProcessTrusted(),
              let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.notificationcenterui").first else {
            if observer != nil { disconnect() }
            return
        }
        guard app.processIdentifier != pid else { return }
        if observer != nil { disconnect() }
        var made: AXObserver?
        guard AXObserverCreate(app.processIdentifier, { _, _, _, me in
            guard let me else { return }
            Unmanaged<MacNotificationMonitor>.fromOpaque(me).takeUnretainedValue().windowAppeared()
        }, &made) == .success, let made else { return }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.5)
        guard AXObserverAddNotification(made, element, kAXWindowCreatedNotification as CFString, Unmanaged.passUnretained(self).toOpaque()) == .success else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(made), .commonModes)
        observer = made
        pid = app.processIdentifier
        work.async { self.center = element }
        windowAppeared()
    }

    // MARK: Reading

    private func windowAppeared() {
        work.async {
            self.ticks = 0
            guard !self.isWatching else { return }
            self.isWatching = true
            self.watch()
        }
    }

    /// Runs only while Notification Center has a window: fast at first, to catch the banner before it slides in.
    private func watch() {
        let open = scan()
        ticks += 1
        guard open || ticks < 20 else {
            isWatching = false
            return
        }
        work.asyncAfter(deadline: .now() + (ticks < 25 ? 0.02 : ticks < 150 ? 0.25 : 1)) { [weak self] in self?.watch() }
    }

    /// False when there is no window.
    private func scan() -> Bool {
        let windows = windows()
        var seen: Set<String> = []
        for window in windows {
            var banners: [AXUIElement] = []
            guard collect(window, 0, &banners) else {   // the user opened Notification Center
                move(window, to: home)
                return true
            }
            guard !banners.isEmpty else { continue }
            let read = banners.map { ($0, self.read($0)) }
            seen.formUnion(read.map(\.1.id))
            if released.isDisjoint(with: seen) { hide(window) }
            for (element, banner) in read where buttons[banner.id] == nil {
                buttons[banner.id] = (element, actions(of: element))
                var banner = banner
                banner.actions = buttons[banner.id]!.actions.keys.sorted()
                guard !banner.title.isEmpty || !banner.body.isEmpty else { continue }
                DispatchQueue.main.async { [banner] in self.onBanner?(banner, Self.icon(of: banner.app)) }
            }
        }
        for id in buttons.keys where !seen.contains(id) {
            buttons[id] = nil
            released.remove(id)
            DispatchQueue.main.async { self.onGone?(id) }
        }
        return !windows.isEmpty
    }

    /// Finds the banners; false when this is the opened Notification Center and not a banner on its own.
    private func collect(_ element: AXUIElement, _ depth: Int, _ found: inout [AXUIElement]) -> Bool {
        let subrole = text(element, kAXSubroleAttribute)
        if subrole == "AXNotificationListItems" || subrole == "AXOpaqueProviderGroup" { return false }
        if subrole.hasPrefix("AXNotificationCenter") {
            found.append(element)
            return true
        }
        guard depth < 6 else { return true }
        for child in children(element) where !collect(child, depth + 1, &found) { return false }
        return true
    }

    private func read(_ element: AXUIElement) -> MacBanner {
        var parts: [String: String] = [:]
        for child in children(element) where text(child, kAXRoleAttribute) == kAXStaticTextRole {
            parts[text(child, kAXIdentifierAttribute)] = text(child, kAXValueAttribute)
        }
        let title = parts["title"] ?? "", body = parts["body"] ?? ""
        return MacBanner(id: [text(element, kAXIdentifierAttribute), title, body].joined(separator: "|"),
                         app: MacBanner.app(in: text(element, kAXDescriptionAttribute), title: title),
                         title: title, subtitle: parts["subtitle"] ?? "", body: body, actions: [])
    }

    private func actions(of banner: AXUIElement) -> [String: (AXUIElement, String)] {
        var found: [String: (AXUIElement, String)] = [:]
        var names: CFArray?
        AXUIElementCopyActionNames(banner, &names)
        for action in names as? [String] ?? [] {
            if let title = MacBanner.button(in: action) { found[title] = (banner, action) }
        }
        for child in children(banner) where text(child, kAXRoleAttribute) == kAXButtonRole {
            let title = [text(child, kAXTitleAttribute), text(child, kAXDescriptionAttribute)].first { !$0.isEmpty } ?? ""
            if !title.isEmpty, MacBanner.button(in: "Name:" + title) != nil { found[title] = (child, kAXPressAction) }
        }
        return found
    }

    // MARK: Acting

    /// The same as clicking the banner. When it is gone by now, its app is opened instead.
    func open(_ banner: MacBanner) { perform(banner) { (self.buttons[banner.id]?.banner).map { ($0, kAXPressAction) } } }

    func press(_ action: String, of banner: MacBanner) {
        perform(banner) {
            guard let button = self.buttons[banner.id]?.actions[action] else { return nil }
            // A reply field opens inside the banner, so it has to be on screen.
            self.released.insert(banner.id)
            for window in self.windows() { self.move(window, to: self.home) }
            return button
        }
    }

    private func perform(_ banner: MacBanner, _ find: @escaping () -> (AXUIElement, String)?) {
        work.async {
            if let (element, action) = find(), AXUIElementPerformAction(element, action as CFString) == .success { return }
            DispatchQueue.main.async { Self.url(of: banner.app).map { _ = NSWorkspace.shared.open($0) } }
        }
    }

    // MARK: Apps by name

    private static func running(_ name: String) -> NSRunningApplication? {
        NSWorkspace.shared.runningApplications.first { $0.localizedName == name && $0.bundleURL != nil }
    }

    private static func url(of name: String) -> URL? {
        guard !name.isEmpty, !name.contains("/") else { return nil }
        return running(name)?.bundleURL ?? ["/Applications", "/System/Applications", "/System/Applications/Utilities", NSHomeDirectory() + "/Applications"]
            .map { URL(fileURLWithPath: "\($0)/\(name).app") }.first { FileManager.default.fileExists(atPath: $0.path) }
    }

    private static func icon(of name: String) -> NSImage? { url(of: name).map { NSWorkspace.shared.icon(forFile: $0.path) } }

    // MARK: Accessibility

    private func windows() -> [AXUIElement] { center.flatMap { value($0, kAXWindowsAttribute) as? [AXUIElement] } ?? [] }
    private func children(_ element: AXUIElement) -> [AXUIElement] { value(element, kAXChildrenAttribute) as? [AXUIElement] ?? [] }
    private func text(_ element: AXUIElement, _ name: String) -> String { value(element, name) as? String ?? "" }

    private func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var result: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &result) == .success ? result : nil
    }

    private func position(_ window: AXUIElement) -> CGPoint? {
        guard let raw = value(window, kAXPositionAttribute), CFGetTypeID(raw) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero
        return AXValueGetValue(raw as! AXValue, .cgPoint, &point) ? point : nil
    }

    private static let away: CGFloat = 20_000

    private func hide(_ window: AXUIElement) {
        guard let now = position(window), now.x < Self.away / 2 else { return }
        home = now
        move(window, to: CGPoint(x: Self.away, y: now.y))
    }

    private func move(_ window: AXUIElement, to point: CGPoint) {
        guard position(window) != point else { return }
        var point = point
        if let value = AXValueCreate(.cgPoint, &point) { AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, value) }
    }
}
