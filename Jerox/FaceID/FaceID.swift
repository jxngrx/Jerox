import AppKit
import SwiftUI

/// Unlocks the lock screen and fills in macOS password windows when an enrolled face looks at the Mac and blinks.
/// macOS lets no app unlock it by face, so Jerox types the saved password for you.
@Observable
final class FaceID {
    static let shared = FaceID()

    enum Phase: Equatable {
        case ready, looking, blink, known(String), failed(String)
        var isScanning: Bool { self == .looking || self == .blink }
    }

    static let onKey = "faceIDOn", lockKey = "faceIDLock", windowsKey = "faceIDWindows", sudoKey = "faceIDSudo", autoKey = "faceIDAuto"
    /// Wrong faces in a row before only the password helps, as on an iPhone.
    static let mostMisses = 5

    private(set) var faces: [Face] = []
    private(set) var hasPassword = false
    private(set) var phase = Phase.ready
    /// The saved password was refused, so it is not tried again until a new one is saved.
    private(set) var isPasswordOld = UserDefaults.standard.bool(forKey: "faceIDPasswordOld") {
        didSet { UserDefaults.standard.set(isPasswordOld, forKey: "faceIDPasswordOld") }
    }

    @ObservationIgnored private let camera = FaceCamera()
    @ObservationIgnored private var match = FaceMatch(faces: [])
    @ObservationIgnored private var misses = 0
    @ObservationIgnored private var target: PasswordPrompt?
    @ObservationIgnored private var panel: NSPanel?
    @ObservationIgnored private var timeout: Task<Void, Never>?
    @ObservationIgnored private var windowTimer: Timer?
    @ObservationIgnored private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    @ObservationIgnored private var lastWake = Date.distantPast
    @ObservationIgnored private var knownAt = Date.distantPast
    /// The open prompt was already offered or answered.
    @ObservationIgnored private var offered: PasswordPrompt?
    @ObservationIgnored private let search = DispatchQueue(label: "com.jxngrx.jerox.faceid.prompts", qos: .utility)
    @ObservationIgnored private var isSearching = false
    /// Jerox itself is asking for the password, to protect Face ID; a face must not answer that.
    @ObservationIgnored private var isConfirming = false

    var isOn: Bool { UserDefaults.standard.bool(forKey: Self.onKey) }
    /// Looks by itself; otherwise only after a click on the notch.
    private var isAutomatic: Bool { UserDefaults.standard.bool(forKey: Self.autoKey) }
    private func allows(_ key: String) -> Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
    /// Prints of an older macOS face model have to be made again.
    func isOutdated(_ face: Face) -> Bool { face.model != FacePrint.model }
    var usable: [Face] { faces.filter { !isOutdated($0) } }
    var isReady: Bool { hasPassword && !isPasswordOld && !usable.isEmpty && FaceCamera.isAllowed && AXIsProcessTrusted() && FacePrint.isAvailable }

    // MARK: On and off

    func load() {
        #if !JEROX_HARNESS
        faces = FaceVault.faces
        hasPassword = FaceVault.password != nil
        #endif
    }

    /// Starts or stops everything to fit the settings. Off costs nothing: no camera, no timer, no observers.
    func apply() {
        stop()
        guard isOn else { return }
        load()
        let system = DistributedNotificationCenter.default(), workspace = NSWorkspace.shared.notificationCenter
        observe(system, "com.apple.screenIsLocked") { [weak self] in self?.locked() }
        observe(system, "com.apple.screenIsUnlocked") { [weak self] in self?.misses = 0; self?.finish() }
        observe(system, "com.apple.screensaver.didstop") { [weak self] in self?.woke() }
        observe(workspace, NSWorkspace.screensDidWakeNotification.rawValue) { [weak self] in self?.woke() }
        observe(workspace, NSWorkspace.screensDidSleepNotification.rawValue) { [weak self] in self?.finish() }
        guard allows(Self.windowsKey) || allows(Self.sudoKey) else { return }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.checkPrompts() }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        windowTimer = timer
    }

    func stop() {
        finish()
        windowTimer?.invalidate()
        windowTimer = nil
        for (center, token) in observers { center.removeObserver(token) }
        observers = []
    }

    private func observe(_ center: NotificationCenter, _ name: String, _ action: @escaping () -> Void) {
        observers.append((center, center.addObserver(forName: .init(name), object: nil, queue: .main) { _ in action() }))
    }

    // MARK: When to look

    private func locked() {
        guard allows(Self.lockKey), isReady else { return }
        if isAutomatic, Date().timeIntervalSince(lastWake) < 3 { return scan(.lockScreen) }
        offer(.lockScreen)
        guard isAutomatic else { return }
        // Locking on purpose must not unlock again at once: it looks when the Mac is touched again.
        timeout?.cancel()
        timeout = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(3))
            while let self, !Task.isCancelled, self.target == .lockScreen, self.phase == .ready {
                if let any = CGEventType(rawValue: ~0), CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: any) < 0.6 { return self.scan(.lockScreen) }
                try? await Task.sleep(for: .seconds(0.5))
            }
        }
    }

    private func woke() {
        lastWake = Date()
        // The lock state follows the display by a moment.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [self] in
            guard isOn, allows(Self.lockKey), isReady, PasswordPrompt.isLocked, !phase.isScanning else { return }
            isAutomatic ? scan(.lockScreen) : offer(.lockScreen)
        }
    }

    private func checkPrompts() {
        guard !isSearching, target != .lockScreen, isReady else { return }
        let windows = allows(Self.windowsKey), sudo = allows(Self.sudoKey)
        isSearching = true
        search.async {
            let found = PasswordPrompt.find(windows: windows, sudo: sudo)
            DispatchQueue.main.async { self.isSearching = false; self.found(found) }
        }
    }

    private func found(_ prompt: PasswordPrompt?) {
        guard isOn, target != .lockScreen, !phase.isScanning else { return }
        guard let prompt, !isConfirming else {
            offered = nil
            if target != nil { finish() }
            return
        }
        guard prompt != offered else { return }
        finish()
        offered = prompt
        // Any app can open a password window while you happen to look at the screen, so this is only automatic when asked for.
        isAutomatic ? scan(prompt) : offer(prompt)
    }

    // MARK: Looking

    private func offer(_ target: PasswordPrompt) {
        self.target = target
        phase = misses < Self.mostMisses ? .ready : .failed("Use your password")
        show()
    }

    /// A click on the notch.
    func retry() {
        guard let target, !phase.isScanning else { return }
        if case .known = phase { return }
        scan(target)
    }

    private func scan(_ target: PasswordPrompt) {
        guard isReady, misses < Self.mostMisses else { return offer(target) }
        self.target = target
        match = FaceMatch(faces: usable)
        phase = .looking
        show()
        camera.start { [weak self] in self?.saw($0) }
        timeout?.cancel()
        timeout = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(10))
            guard let self, !Task.isCancelled, self.phase.isScanning else { return }
            self.camera.stop()
            if self.match.sawStranger { self.misses += 1 }
            self.phase = .failed(self.misses >= Self.mostMisses ? "Use your password" : self.match.sawStranger ? "Face not known. Click to retry" : "No blink seen. Click to retry")
        }
    }

    private func saw(_ frame: FaceFrame?) {
        guard phase.isScanning else { return }
        switch match.add(frame) {
        case .nobody, .stranger: phase = .looking
        case .blink: phase = .blink
        case .known(let id): enter(usable.first { $0.id == id }?.name ?? "")
        }
    }

    private func enter(_ name: String) {
        guard let target, let password = FaceVault.password else { return }
        timeout?.cancel()
        camera.stop()
        phase = .known(name)
        knownAt = Date()
        misses = 0
        Task { @MainActor in
            let typed = await Task.detached(priority: .userInitiated) { target.type(password) }.value
            try? await Task.sleep(for: .seconds(3))
            guard self.target == target, self.phase == .known(name) else { return }
            switch target {
            case .lockScreen where !PasswordPrompt.isLocked: self.finish()
            case .lockScreen where typed:
                // Never lock the account by trying a wrong one again and again.
                self.isPasswordOld = !FaceVault.isRight(password)
                self.phase = .failed(self.isPasswordOld ? "Password changed. Save the new one" : "Did not work. Click to retry")
            default: self.phase = .failed("Did not work. Type it yourself")   // when the prompt is gone, so is this
            }
        }
    }

    private func finish() {
        timeout?.cancel()
        camera.stop()
        target = nil
        // The Mac opens faster than the tick is drawn, so the drop stays until it is.
        let left = 1.6 - Date().timeIntervalSince(knownAt)
        if case .known = phase, left > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + left) { [weak self] in
                guard let self, self.target == nil, case .known = self.phase else { return }
                self.finish()
            }
            return
        }
        guard let panel else { return phase = .ready }
        self.panel = nil
        // The phase stays, so the drop fades as it is; whatever comes next sets its own.
        NSAnimationContext.runAnimationGroup { $0.duration = 0.2; panel.animator().alphaValue = 0 } completionHandler: { [weak self] in
            panel.close()
            if let self, self.panel == nil { self.phase = .ready }
        }
    }

    // MARK: Changing it

    /// Everything that could open the Mac to someone else is confirmed first.
    @MainActor func confirm(_ reason: String) async -> Bool {
        isConfirming = true
        defer { isConfirming = false }
        return await FaceVault.confirmOwner(reason)
    }

    /// Nil when it was saved.
    func save(password: String) -> String? {
        guard FaceVault.isRight(password) else { return "macOS says this is not your password." }
        guard FaceVault.save(password: password) else { return "The Keychain did not save it." }
        hasPassword = true
        isPasswordOld = false
        return nil
    }

    /// Adds a face, or replaces the one with the same id.
    func save(_ face: Face) -> Bool {
        var next = faces
        if let index = next.firstIndex(where: { $0.id == face.id }) { next[index] = face } else { next.append(face) }
        return store(next)
    }

    func remove(_ face: Face) { _ = store(faces.filter { $0.id != face.id }) }

    func removeAll() {
        UserDefaults.standard.set(false, forKey: Self.onKey)
        stop()
        _ = store([])
        _ = FaceVault.save(password: nil)
        hasPassword = false
        isPasswordOld = false
    }

    private func store(_ next: [Face]) -> Bool {
        guard FaceVault.save(next) else { return false }
        faces = next
        return true
    }

    // MARK: The notch

    private func show() {
        if let panel {
            if target == .lockScreen { LockScreenSpace.shared?.add(panel) }
            return
        }
        guard let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main else { return }
        let top = max(screen.safeAreaInsets.top, 24)
        // As wide as the notch plus its curved top edges, so the notch seems to grow.
        let notch = screen.frame.width - (screen.auxiliaryTopLeftArea?.width ?? screen.frame.width) - (screen.auxiliaryTopRightArea?.width ?? 0)
        let size = NSSize(width: max(notch, 185) + 16, height: top + 150)
        let frame = NSRect(x: screen.frame.midX - size.width / 2, y: screen.frame.maxY - size.height, width: size.width, height: size.height)
        let panel = SilentPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = FirstClickView(rootView: FaceNotchView(face: self, top: top))
        panel.setFrame(frame, display: true)
        panel.orderFrontRegardless()
        if target == .lockScreen { LockScreenSpace.shared?.add(panel) }
        self.panel = panel
    }

    #if JEROX_HARNESS
    func harness(faces: [Face], password: Bool, phase: Phase = .ready) { self.faces = faces; hasPassword = password; self.phase = phase }
    #endif
}

/// The black drop under the notch: the scan, words only when there is something to do, and a click to look again.
struct FaceNotchView: View {
    var face: FaceID
    var top: CGFloat
    @State private var isOpen = false

    private var words: String {
        switch face.phase {
        case .ready: "Click to use Face ID"
        case .blink: "Now blink"
        case .failed(let why): why
        case .looking, .known: ""
        }
    }
    private var spoken: String {
        switch face.phase { case .looking: "Look at the camera"; case .known(let name): "Hello, \(name)"; default: words }
    }

    var body: some View {
        Button { face.retry() } label: {
            VStack(spacing: 12) {
                FaceMark(phase: face.phase).frame(width: 68, height: 68)
                if !words.isEmpty {
                    Text(words).font(.system(size: 12, weight: .medium)).foregroundStyle(.white).multilineTextAlignment(.center).lineLimit(2)
                        .frame(height: 30).padding(.horizontal, 14).transition(.opacity)
                }
            }
            .padding(.top, top + 14)
            .frame(maxWidth: .infinity)
            .frame(height: isOpen ? top + (words.isEmpty ? 104 : 142) : top, alignment: .top)
            .background(.black)
            .clipShape(NotchShape(topCornerRadius: 8, bottomCornerRadius: isOpen ? 34 : 10))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(maxHeight: .infinity, alignment: .top)
        .animation(MotionTokens.shouldReduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.8), value: words)
        .onAppear { withAnimation(MotionTokens.shouldReduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.75)) { isOpen = true } }
        .accessibilityLabel("Face ID. \(spoken)")
    }
}
