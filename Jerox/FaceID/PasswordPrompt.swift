import AppKit
import Security

/// A place where macOS itself waits for the Mac password.
enum PasswordPrompt: Equatable {
    case lockScreen
    /// A password window, a Touch ID window, or the lock of an Apple app such as Passwords.
    case window(pid_t)
    /// `sudo` in the front tab of Terminal.
    case sudo(pid_t)

    static var isLocked: Bool { (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false }

    private static let passwordWindow = "com.apple.SecurityAgent", touchWindow = "com.apple.LocalAuthentication.UIAgent"
    private static let remoteField = "com.apple.LocalAuthenticationRemoteService", terminal = "com.apple.Terminal"
    /// Their password fields belong to websites.
    private static let browsers = ["com.apple.Safari", "com.apple.SafariTechnologyPreview"]

    // MARK: Finding it

    /// What waits for the password right now. Slow (other apps have to answer), so not for the main thread.
    static func find(windows: Bool, sudo: Bool) -> PasswordPrompt? {
        guard !isLocked else { return nil }
        if windows {
            if let pid = running(passwordWindow), field(pid) != nil, isApple(pid, passwordWindow) { return .window(pid) }
            if let pid = running(touchWindow), let window = (get(app(pid), kAXWindowsAttribute) as? [AXUIElement])?.first,
               field(pid) != nil || passwordButton(window) != nil, isApple(pid, touchWindow) { return .window(pid) }
        }
        guard let front = NSWorkspace.shared.frontmostApplication, let id = front.bundleIdentifier else { return nil }
        let pid = front.processIdentifier
        if windows, id.hasPrefix("com.apple."), !browsers.contains(id), let field = field(pid), isMacPassword(field), isApple(pid, id) { return .window(pid) }
        if sudo, id == terminal, isApple(pid, terminal), case let waiting = waitingSudo(), !waiting.isEmpty,
           let tab = frontTab(), let match = waiting.first(where: { $0.tty == tab }) { return .sudo(match.pid) }
        return nil
    }

    /// Apple's own code, not an app that only uses the name.
    private static func isApple(_ pid: pid_t, _ id: String) -> Bool {
        var code: SecCode?, rule: SecRequirement?
        guard SecCodeCopyGuestWithAttributes(nil, [kSecGuestAttributePid: pid] as CFDictionary, [], &code) == errSecSuccess, let code,
              SecRequirementCreateWithString("anchor apple and identifier \"\(id)\"" as CFString, [], &rule) == errSecSuccess else { return false }
        return SecCodeCheckValidity(code, [], rule) == errSecSuccess
    }

    private static func running(_ id: String) -> pid_t? { NSRunningApplication.runningApplications(withBundleIdentifier: id).first?.processIdentifier }

    private static func app(_ pid: pid_t) -> AXUIElement {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.5)
        return app
    }

    private static func get(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success ? value : nil
    }

    private static func element(_ of: AXUIElement, _ key: String) -> AXUIElement? { get(of, key).map { $0 as! AXUIElement } }

    /// The focused field, if it hides what is typed.
    private static func field(_ pid: pid_t) -> AXUIElement? {
        element(app(pid), kAXFocusedUIElementAttribute).flatMap { get($0, kAXSubroleAttribute) as? String == kAXSecureTextFieldSubrole ? $0 : nil }
    }

    /// "Use Password…" in a Touch ID window: its default button while there is no field yet.
    private static func passwordButton(_ window: AXUIElement) -> AXUIElement? {
        guard let button = element(window, kAXDefaultButtonAttribute) else { return nil }
        return element(window, kAXCancelButtonAttribute).map { CFEqual($0, button) } == true ? nil : button
    }

    /// Apple apps also have fields for other passwords: Wi-Fi, mail accounts, an entry in Passwords. The Mac password is asked
    /// for with a sentence that names the user, in a window or sheet with that one field and no web page.
    private static func isMacPassword(_ field: AXUIElement) -> Bool {
        var top = field
        while let parent = element(top, kAXParentAttribute) {
            let role = get(parent, kAXRoleAttribute) as? String
            if role == "AXWebArea" { return false }
            if role == kAXApplicationRole { break }
            top = parent
            if role == kAXSheetRole || role == kAXWindowRole { break }
        }
        var fields = 0, isNamed = false, left = 150
        func walk(_ element: AXUIElement) {
            left -= 1
            guard left > 0 else { return }
            switch get(element, kAXRoleAttribute) as? String {
            case kAXTextFieldRole: fields += 1
            case kAXTextAreaRole, "AXWebArea": fields += 2
            case kAXStaticTextRole:
                let text = get(element, kAXValueAttribute) as? String ?? ""
                if text.contains(NSUserName()), text.count > NSUserName().count + 10 { isNamed = true }
            default: break
            }
            for child in get(element, kAXChildrenAttribute) as? [AXUIElement] ?? [] { walk(child) }
        }
        walk(top)
        return fields == 1 && isNamed && left > 0
    }

    /// The real sudo, in front on its terminal, hiding what is typed, and with nothing started yet.
    static func waitingSudo(only: pid_t? = nil) -> [(pid: pid_t, tty: String)] {
        var all = [pid_t](repeating: 0, count: 8192)
        let count = Int(proc_listallpids(&all, Int32(all.count * MemoryLayout<pid_t>.size)))
        return (only.map { [$0] } ?? Array(all.prefix(max(0, count)))).compactMap { pid in
            var path = [CChar](repeating: 0, count: 4096), children = [pid_t](repeating: 0, count: 4)
            guard pid > 0, proc_pidpath(pid, &path, 4096) > 0, String(cString: path) == "/usr/bin/sudo", proc_listchildpids(pid, &children, 16) == 0 else { return nil }
            var query = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid], info = kinfo_proc(), size = MemoryLayout<kinfo_proc>.size
            guard sysctl(&query, 4, &info, &size, nil, 0) == 0, size > 0, info.kp_eproc.e_tpgid == info.kp_eproc.e_pgid,
                  let name = devname(info.kp_eproc.e_tdev, S_IFCHR) else { return nil }
            let tty = "/dev/" + String(cString: name), file = open(tty, O_RDONLY | O_NOCTTY | O_NONBLOCK)
            guard file >= 0 else { return nil }
            defer { close(file) }
            var state = termios()
            return tcgetattr(file, &state) == 0 && state.c_lflag & UInt(ECHO) == 0 ? (pid, tty) : nil
        }
    }

    /// Only Terminal knows which tab is in front; macOS asks once whether Jerox may ask it.
    private static func frontTab() -> String? {
        let ask = Process(), answer = Pipe()
        ask.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        ask.arguments = ["-e", "tell application id \"\(terminal)\" to get tty of selected tab of front window"]
        ask.standardOutput = answer
        ask.standardError = FileHandle.nullDevice
        guard (try? ask.run()) != nil else { return nil }
        let data = answer.fileHandleForReading.readDataToEndOfFile()
        ask.waitUntilExit()
        return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: Typing

    /// The keys go to one checked Apple process instead of to whatever has the focus, so nothing leaks when that window closes
    /// halfway. Blocks for a moment; not for the main thread. False when it stopped before the end.
    func type(_ password: String, pressReturn: Bool = true) -> Bool {
        guard AXIsProcessTrusted() else { return false }
        switch self {
        case .lockScreen:
            guard let pid = Self.running("com.apple.loginwindow"), Self.isApple(pid, "com.apple.loginwindow") else { return false }
            return Self.clear(pid) { Self.isLocked } && Self.send(password, pid) { Self.isLocked } && (!pressReturn || Self.press(0x24, pid) { Self.isLocked })
        case .window(let pid): return Self.type(password, window: pid, pressReturn: pressReturn)
        case .sudo(let sudo):
            guard let pid = Self.running(Self.terminal), Self.isApple(pid, Self.terminal), let tty = Self.waitingSudo(only: sudo).first?.tty else { return false }
            let isWaiting = { NSWorkspace.shared.frontmostApplication?.processIdentifier == pid && !Self.waitingSudo(only: sudo).isEmpty }
            // Control-U empties a hidden line.
            return Self.frontTab() == tty && Self.press(0, pid, text: "\u{15}", while: isWaiting) && Self.send(password, pid, while: isWaiting)
                && Self.frontTab() == tty && (!pressReturn || Self.press(0x24, pid, while: isWaiting))
        }
    }

    private static func type(_ password: String, window pid: pid_t, pressReturn: Bool) -> Bool {
        if field(pid) == nil, running(touchWindow) == pid, let window = (get(app(pid), kAXWindowsAttribute) as? [AXUIElement])?.first, let button = passwordButton(window) {
            AXUIElementPerformAction(button, kAXPressAction as CFString)
            for _ in 0..<20 where field(pid) == nil { Thread.sleep(forTimeInterval: 0.1) }
        }
        guard let field = field(pid) else { return false }
        let isOwnWindow = running(passwordWindow) == pid
        guard isOwnWindow || isMacPassword(field) else { return false }
        let isWaiting = { Self.field(pid).map { CFEqual($0, field) } == true }
        // An app lock can be drawn by an Apple helper; the keys belong there, or else to the app.
        var owner: pid_t = 0
        AXUIElementGetPid(field, &owner)
        let places = owner == pid || !isApple(owner, remoteField) ? [pid] : [owner, pid]
        for place in places {
            guard clear(place, while: isWaiting), send(password, place, while: isWaiting) else { return false }
            Thread.sleep(forTimeInterval: 0.15)
            // Return only when everything arrived in this very field.
            if (get(field, kAXValueAttribute) as? String)?.count == password.count { return !pressReturn || press(0x24, place, while: isWaiting) }
        }
        _ = clear(pid, while: isWaiting)
        return false
    }

    /// To the end of the line, then delete back to its start.
    private static func clear(_ pid: pid_t, while isWaiting: () -> Bool) -> Bool {
        press(0x7C, pid, .maskCommand, while: isWaiting) && press(0x33, pid, .maskCommand, while: isWaiting)
    }

    private static func send(_ text: String, _ pid: pid_t, while isWaiting: () -> Bool) -> Bool {
        for character in text where !press(0, pid, text: String(character), while: isWaiting) { return false }
        return true
    }

    private static func press(_ key: CGKeyCode, _ pid: pid_t, _ flags: CGEventFlags = [], text: String = "", while isWaiting: () -> Bool) -> Bool {
        let source = CGEventSource(stateID: .hidSystemState), letters = Array(text.utf16)
        guard isWaiting(), let down = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: false) else { return false }
        for event in [down, up] {
            event.flags = flags
            if !letters.isEmpty { event.keyboardSetUnicodeString(stringLength: letters.count, unicodeString: letters) }
            event.postToPid(pid)
            Thread.sleep(forTimeInterval: 0.01)
        }
        return true
    }
}
