import AppKit
import SwiftUI

final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

final class NotchWindowController {
    let state = NotchState()
    let media = NotchMediaMonitor()
    let battery = NotchBatteryMonitor()
    private let privacy = PrivacyMonitor()
    let volume = NotchVolumeMonitor()
    let brightness = NotchBrightnessMonitor()
    let mediaKeys = NotchMediaKeyInterceptor()
    let telemetry = NotchTelemetryMonitor()
    let connectivity = NotchConnectivityMonitor()
    let calendar = NotchCalendarService()
    let reminders = NotchRemindersService()
    let macNotifications = MacNotificationMonitor()
    let ai = AISessionMonitor()
    let sideAIDock = NotchSideAIDockController()
    let converter = NotchQuickConverter()
    let youtubeSubs = NotchYouTubeSubMonitor()

    private var panel: NotchPanel?
    private var hoverTimer: DispatchWorkItem?
    private var peekTimer: DispatchWorkItem?
    private var focusTimer: Timer?
    private var breakTimers: [Timer] = []
    private var samples: [WellnessKind] = [.water, .eyes, .posture]

    private struct QueuedPeek {
        var peek: NotchNotificationPeek
        var duration: TimeInterval
        var key: String?
    }
    private var waiting = PeekQueue<QueuedPeek>()
    private var shown: QueuedPeek?
    private var peekEnds = Date.distantPast
    private var dragMonitor: Any?
    private var mouseUpMonitor: Any?
    private var hitTestGlobalMonitor: Any?
    private var hitTestLocalMonitor: Any?
    private var swipeMonitor: Any?
    private var swipeGestureConsumed = false
    private var swipeAccumX: CGFloat = 0
    private var lastNonPhaseSwipeAt: Date = .distantPast
    private var lastCompletedDragChangeCount: Int = 0
    private var screenObserver: NSObjectProtocol?
    private var unlockObserver: NSObjectProtocol?
    private weak var model: AppModel?
    private var enabled = false

    func start(model: AppModel) {
        self.model = model
        guard UserDefaults.standard.object(forKey: "notchEnabled") == nil || UserDefaults.standard.bool(forKey: "notchEnabled") else {
            return
        }
        guard !enabled else { return }
        enabled = true

        state.geometry = NotchGeometry.current(for: primaryNotchScreen())
        ensurePanel()
        repositionPanel()

        media.onTrackChanged = { [weak self] info, art in
            self?.showNotificationPeek(
                NotchNotificationPeek(
                    symbol: "music.note",
                    title: info.title,
                    subtitle: info.artist.isEmpty ? info.source : info.artist,
                    tint: self?.state.artworkAccent ?? .white,
                    targetTab: .home,
                    artwork: art
                ),
                duration: 2.8, key: "song"
            )
        }
        media.start(state: state)
        ai.onSessionFinished = { [weak self] session in
            let pink = Color(red: 1.0, green: 0.24, blue: 0.50)
            self?.showNotificationPeek(
                NotchNotificationPeek(
                    symbol: session.provider.symbol,
                    title: session.projectName.isEmpty ? session.provider.rawValue : session.projectName,
                    subtitle: session.title,
                    tint: pink,
                    targetTab: .ai,
                    aiSessionID: session.id
                ),
                duration: 4.0
            )
        }
        ai.start(state: state)
        sideAIDock.start(state: state, monitor: ai)
        telemetry.start(state: state)
        connectivity.onConnectionChanged = { [weak self] peek in
            self?.showNotificationPeek(peek, duration: 3.2)
        }
        connectivity.start(state: state)
        battery.onChargingChanged = { [weak self] _ in
            self?.showPeek(.batteryPeek, duration: 2.8)
        }
        battery.start(state: state)
        privacy.start(state: state)
        volume.onVolumeChanged = { [weak self] info in
            guard let self else { return }
            self.state.hud = info
            self.state.volumeLevel = info.value
            self.state.isMuted = (info.value <= 0.01)
            self.showPeek(.hudPeek, duration: 1.5)
        }
        brightness.onBrightnessChanged = { [weak self] info in
            guard let self else { return }
            self.state.hud = info
            self.state.brightnessLevel = info.value
            self.showPeek(.hudPeek, duration: 1.5)
        }
        mediaKeys.onVolumeChanged = volume.onVolumeChanged
        mediaKeys.onBrightnessChanged = brightness.onBrightnessChanged
        state.volumeLevel = SystemAudioControl.getVolume()
        state.isMuted = SystemAudioControl.isMuted()
        state.brightnessLevel = SystemBrightnessControl.getBrightness()
        volume.start()
        brightness.start()
        mediaKeys.start()
        calendar.attach(state: state)
        reminders.attach(state: state)
        macNotifications.onBanner = { [weak self] banner, icon in
            self?.showNotificationPeek(
                NotchNotificationPeek(symbol: "bell.badge.fill", title: banner.title, subtitle: banner.body, tint: .white, artwork: icon, banner: banner),
                duration: banner.isCall ? .infinity : banner.actions.isEmpty ? 5 : 7, first: banner.isCall
            )
        }
        macNotifications.onGone = { [weak self] id in self?.dropBanner(id) }
        macNotifications.start()
        youtubeSubs.start(state: state)

        installDragDetection()
        Task { @MainActor in
            FloatingFilePocketController.shared.start()
            NotchCircleAskController.shared.installHoldShortcut()
        }
        installSwipeGestures()
        installUnlockObserver()
        LockScreenPlayer.shared.start(state: state, media: media)
        CountdownStore.shared.onDone = { [weak self] item in
            NSSound(named: "Glass")?.play()
            self?.showNotificationPeek(
                NotchNotificationPeek(symbol: item.symbol, title: item.title, subtitle: "Time is up", tint: item.color, targetTab: .countdowns), duration: 8, first: true)
        }
        scheduleWaterReminder()
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main
        ) { [weak self] _ in
            self?.repositionPanel()
        }

        panel?.orderFrontRegardless()
    }

    func stop() {
        LockScreenPlayer.shared.stop()
        enabled = false
        hoverTimer?.cancel()
        peekTimer?.cancel()
        focusTimer?.invalidate()
        focusTimer = nil
        breakTimers.forEach { $0.invalidate() }
        breakTimers = []
        waiting.removeAll()
        shown = nil
        macNotifications.stop()
        media.stop()
        ai.stop()
        sideAIDock.stop()
        telemetry.stop()
        connectivity.stop()
        battery.stop()
        volume.stop()
        brightness.stop()
        mediaKeys.stop()
        youtubeSubs.stop()
        if let dragMonitor { NSEvent.removeMonitor(dragMonitor) }
        if let mouseUpMonitor { NSEvent.removeMonitor(mouseUpMonitor) }
        if let swipeMonitor { NSEvent.removeMonitor(swipeMonitor) }
        if let hitTestGlobalMonitor { NSEvent.removeMonitor(hitTestGlobalMonitor) }
        if let hitTestLocalMonitor { NSEvent.removeMonitor(hitTestLocalMonitor) }
        hitTestGlobalMonitor = nil
        hitTestLocalMonitor = nil
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        if let unlockObserver { DistributedNotificationCenter.default().removeObserver(unlockObserver) }
        dragMonitor = nil
        mouseUpMonitor = nil
        swipeMonitor = nil
        screenObserver = nil
        unlockObserver = nil
        state.showMirror = false
        state.mode = .closed
        panel?.orderOut(nil)
    }

    func refreshGeometryAndTheme() {
        repositionPanel()
        state.themeVersion += 1
        sideAIDock.syncVisibility()
        scheduleWaterReminder()
        youtubeSubs.syncPreferences()
    }

    // MARK: - Breaks

    /// A sample from Settings; each click shows the next one.
    func previewWaterReminder() {
        remind(samples.first!)
        samples.append(samples.removeFirst())
    }

    func remind(_ kind: WellnessKind) {
        let peek = NotchNotificationPeek(symbol: kind.symbol, title: kind.title, subtitle: "", tint: kind.tint, targetTab: .nook, reminder: kind)
        showNotificationPeek(peek, duration: 14, key: kind.rawValue)
        NotchSharePicker.performHaptic()
    }

    func snooze(_ kind: WellnessKind) {
        endPeek()
        DispatchQueue.main.asyncAfter(deadline: .now() + 5 * 60) { [weak self] in
            if self?.enabled == true { self?.remind(kind) }
        }
    }

    /// The points earned, for the little party in the notch.
    @discardableResult func finish(_ kind: WellnessKind) -> Int {
        if kind == .water { NotchPreferences.addWaterCup() }
        var wellness = NotchPreferences.wellness
        let points = wellness.earn(kind)
        NotchPreferences.wellness = wellness
        state.wellness = wellness
        NotchSharePicker.performHaptic()
        return points
    }

    private func scheduleWaterReminder() {
        breakTimers.forEach { $0.invalidate() }
        breakTimers = []
        guard enabled else { return }
        for (kind, isOn, minutes) in [(WellnessKind.water, NotchPreferences.waterReminderEnabled, WidgetNumber.waterEvery.value),
                                      (.eyes, NotchPreferences.eyeBreakEnabled, WidgetNumber.eyesEvery.value), (.posture, NotchPreferences.postureReminderEnabled, WidgetNumber.postureEvery.value)] where isOn {
            let t = Timer(timeInterval: TimeInterval(minutes * 60), repeats: true) { [weak self] _ in
                // Not in the middle of a call or a focus session.
                guard let self, !self.state.focusRunning, !self.state.micInUse, !self.state.cameraInUse else { return }
                self.remind(kind)
            }
            t.tolerance = 10
            RunLoop.main.add(t, forMode: .common)
            breakTimers.append(t)
        }
    }

    func open(tab: NotchTab? = nil, mirror: Bool = false) {
        if !enabled, let model {
            UserDefaults.standard.set(true, forKey: "notchEnabled")
            start(model: model)
        }
        peekTimer?.cancel()
        shown = nil
        hoverTimer?.cancel()
        if let tab { select(tab) }
        if mirror { state.showMirror = true }
        state.volumeLevel = SystemAudioControl.getVolume()
        state.isMuted = SystemAudioControl.isMuted()
        state.brightnessLevel = SystemBrightnessControl.getBrightness()
        if tab == nil { refreshData(for: state.activeTab) }
        panel?.ignoresMouseEvents = false
        if state.mode != .open { prepare(state.page) }
        withAnimation(MotionTokens.open) {
            state.mode = .open
            state.preparedPage = nil
        }
        panel?.orderFrontRegardless()
    }

    /// Every tab change goes through here: one state change, one spring.
    func select(_ tab: NotchTab) {
        if state.mode == .open && state.page != .tab(tab) { prepare(.tab(tab)) }
        withAnimation(state.mode == .open ? MotionTokens.switchModule : nil) {
            state.showControlsOverlay = false
            state.activeTab = tab
            state.preparedPage = nil
        }
        refreshData(for: tab)
    }

    func showControls(_ show: Bool) {
        prepare(show ? .controls : .tab(state.activeTab))
        withAnimation(MotionTokens.switchModule) {
            state.showControlsOverlay = show
            state.preparedPage = nil
        }
    }

    /// Builds a page, invisible and at its final size, before anything moves. Building takes 20 to 40 ms;
    /// done inside the spring that is a visible jump, done here it is a short wait before a smooth motion.
    private func prepare(_ page: NotchPage) {
        guard let view = panel?.contentView else { return }
        state.preparedPage = page
        view.needsLayout = true
        view.layoutSubtreeIfNeeded()
        CATransaction.flush()
    }

    private func refreshData(for tab: NotchTab) {
        if tab == .calendar { calendar.refresh(dayOffset: state.selectedDayOffset) }
        if tab == .ai { ai.refresh() }
    }

    func makeKeyForInput() {
        NSApp.activate(ignoringOtherApps: true)
        panel?.makeKeyAndOrderFront(nil)
    }

    func collapse() {
        hoverTimer?.cancel()
        state.isFileDragHovering = false
        state.showMirror = false
        withAnimation(MotionTokens.close) {
            state.mode = .closed
            state.preparedPage = nil
        }
        updateMousePassthrough()
        // Whatever came in while the notch was open.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            if let self, self.state.mode == .closed { self.endPeek() }
        }
    }

    func toggleMirror() {
        if state.mode == .open && state.showMirror {
            state.showMirror = false
        } else {
            open(mirror: true)
        }
    }

    func pressBanner(_ action: String, _ banner: MacBanner) {
        macNotifications.press(action, of: banner)
        endPeek()
    }

    func toggleFocusTimer(minutes: Int) {
        focusTimer?.invalidate()
        focusTimer = nil
        if minutes <= 0 {
            state.focusRunning = false
            state.focusRemaining = 0
            state.focusTotal = 0
            if NotchPreferences.focusSyncKeepAwake && KeepAwakeService.shared.isActive {
                KeepAwakeService.shared.toggle()
            }
            return
        }
        state.focusTotal = minutes * 60
        state.focusRemaining = minutes * 60
        state.focusRunning = true
        if NotchPreferences.focusSyncKeepAwake && !KeepAwakeService.shared.isActive {
            KeepAwakeService.shared.toggle()
        }
        let completedMins = minutes
        let t = Timer(timeInterval: 1.0, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            if self.state.focusRemaining > 1 {
                self.state.focusRemaining -= 1
            } else {
                timer.invalidate()
                self.focusTimer = nil
                self.state.focusRunning = false
                self.state.focusRemaining = 0
                NotchPreferences.recordFocusSession(minutes: completedMins)
                if NotchPreferences.focusSyncKeepAwake && KeepAwakeService.shared.isActive {
                    KeepAwakeService.shared.toggle()
                }
                AppDelegate.shared?.showToast("Focus timer complete!", isError: false)
                self.open(tab: .nook)
            }
        }
        RunLoop.main.add(t, forMode: .common)
        focusTimer = t
    }

    private func ensurePanel() {
        installMousePassthrough()
        guard panel == nil, let model else { return }
        let root = NotchView(
            state: state,
            media: media,
            calendar: calendar,
            ai: ai,
            converter: converter,
            model: model,
            onHoverChange: { [weak self] hovering in self?.handleHover(hovering) },
            onCollapse: { [weak self] in self?.collapse() },
            onExpandTab: { [weak self] tab in self?.open(tab: tab) },
            onToggleFocus: { [weak self] mins in self?.toggleFocusTimer(minutes: mins) },
            onFocusTextField: { [weak self] in self?.makeKeyForInput() },
            onRefreshYouTube: { [weak self] in self?.youtubeSubs.syncPreferences(forceRefresh: true) },
            onOpenNotification: { [weak self] peek in
                guard let self else { return }
                if let banner = peek.banner {
                    self.macNotifications.open(banner)
                    self.endPeek()
                    return
                }
                if let sid = peek.aiSessionID { self.state.selectedAISessionID = sid }
                self.open(tab: peek.targetTab ?? .nook)
            }
        )
        let host = NSHostingView(rootView: root)
        host.sizingOptions = []
        let p = NotchPanel(
            contentRect: NSRect(x: 0, y: 0, width: 700, height: 260),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.hidesOnDeactivate = false
        p.ignoresMouseEvents = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.contentView = host
        panel = p
    }

    private func installMousePassthrough() {
        guard hitTestGlobalMonitor == nil else { return }
        let handler: (NSEvent) -> Void = { [weak self] _ in
            self?.updateMousePassthrough()
        }
        hitTestGlobalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged], handler: handler)
        hitTestLocalMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] event in
            self?.updateMousePassthrough()
            return event
        }
    }

    /// Clicks reach the notch only where it draws something; everywhere else the window ignores the mouse.
    func updateMousePassthrough() {
        guard let panel else { return }
        if state.isFileDragHovering || state.isDropTargeted || state.isAirDropTargeted {
            panel.ignoresMouseEvents = false
            return
        }
        let screen = state.geometry.screenFrame
        let mouse = NSEvent.mouseLocation
        let hit = state.layout.contains(CGPoint(
            x: mouse.x - screen.midX - CGFloat(NotchPreferences.offsetX),
            y: screen.maxY - CGFloat(NotchPreferences.offsetY) - mouse.y
        ))
        if panel.ignoresMouseEvents == hit { panel.ignoresMouseEvents = !hit }
        // A window that ignores the mouse gets no "left" event, so say so here.
        if !hit && state.isHovered {
            state.isHovered = false
            handleHover(false)
        }
    }

    private func primaryNotchScreen() -> NSScreen {
        #if JEROX_HARNESS
        if let screen = MainActor.assumeIsolated({ NotchHarness.screen }) { return screen }
        #endif
        if NotchPreferences.followCursorScreen {
            let loc = NSEvent.mouseLocation
            if let screen = NSScreen.screens.first(where: { $0.frame.contains(loc) }) {
                return screen
            }
        }
        return NSScreen.screens.first { $0.safeAreaInsets.top > 0 }
            ?? NSScreen.main
            ?? NSScreen.screens[0]
    }

    private func repositionPanel() {
        state.geometry = NotchGeometry.current(for: primaryNotchScreen())
        applyFixedPanelFrame()
    }

    private func applyFixedPanelFrame() {
        let screen = primaryNotchScreen()
        let frame = screen.frame
        // Full screen width prevents auto-sized Jerox dashboard tabs or wide widgets from clipping;
        // dynamic ignoresMouseEvents ensures transparent areas never block clicks.
        let maxW = frame.width
        let maxH = max(CGFloat(NotchPreferences.expandedHeight), 360) + 120
        let x = frame.minX
        let y = frame.maxY - maxH - CGFloat(NotchPreferences.offsetY)
        panel?.setFrame(NSRect(x: x, y: y, width: maxW, height: maxH), display: false)
        updateMousePassthrough()
    }

    private func handleHover(_ hovering: Bool) {
        hoverTimer?.cancel()
        // The buttons of a message must stay where they are: the pointer holds it, leaving lets it go.
        if state.mode == .notificationPeek, let shown, shown.peek.staysUnderPointer {
            if hovering { peekTimer?.cancel() } else if shown.duration.isFinite { holdPeek(max(2.5, peekEnds.timeIntervalSinceNow)) }
            return
        }
        if hovering {
            if state.mode != .open {
                prepare(state.page)
                let item = DispatchWorkItem { [weak self] in
                    guard let self, self.state.isHovered else { return }
                    self.open()
                }
                hoverTimer = item
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: item)
            }
        } else {
            state.preparedPage = nil
            if state.isDropTargeted || state.isAirDropTargeted || state.isFileDragHovering || state.showMirror || state.isWidgetGalleryOpen { return }
            let item = DispatchWorkItem { [weak self] in
                guard let self, !self.state.isHovered, !self.state.isDropTargeted, !self.state.isAirDropTargeted, !self.state.isWidgetGalleryOpen else { return }
                self.collapse()
            }
            hoverTimer = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: item)
        }
    }

    func showPeek(_ mode: NotchMode, duration: TimeInterval) {
        guard state.mode != .open else { return }
        if mode == .batteryPeek && UserDefaults.standard.object(forKey: "notchBatteryPeek") != nil && !UserDefaults.standard.bool(forKey: "notchBatteryPeek") {
            return
        }
        if mode == .hudPeek && UserDefaults.standard.object(forKey: "notchHUD") != nil && !UserDefaults.standard.bool(forKey: "notchHUD") {
            return
        }
        // Volume in the middle of a message: the message comes back afterwards.
        if state.mode == .notificationPeek, let shown {
            waiting.add(shown, first: true)
            self.shown = nil
        }
        display(mode, for: duration)
    }

    private func display(_ mode: NotchMode, for duration: TimeInterval) {
        withAnimation(MotionTokens.compactActivity) {
            state.mode = mode
            state.waitingPeeks = waiting.count
        }
        updateMousePassthrough()
        holdPeek(duration)
    }

    /// Restarts the clock of the message on screen.
    func holdPeek(_ duration: TimeInterval) {
        peekTimer?.cancel()
        let hide = DispatchWorkItem { [weak self] in self?.endPeek() }
        peekTimer = hide
        peekEnds = Date() + duration
        if duration.isFinite { DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: hide) }
    }

    /// The next message in line, or the closed notch.
    func endPeek() {
        guard state.mode != .open else { return }
        peekTimer?.cancel()
        shown = nil
        if let next = waiting.next() {
            shown = next
            state.notificationPeek = next.peek
            display(.notificationPeek, for: next.duration)
        } else if state.mode != .closed {
            withAnimation(MotionTokens.close) { state.mode = .closed }
            updateMousePassthrough()
        }
    }

    /// Messages never replace each other: they line up and are shown one by one. A new one with the same `key`
    /// does take the place of the old one, so skipping through ten songs is not ten messages.
    func showNotificationPeek(_ peek: NotchNotificationPeek, duration: TimeInterval, key: String? = nil, first: Bool = false) {
        // An open notch shows songs and AI sessions itself. Other apps' notifications and breaks wait until it closes.
        guard state.mode != .open || peek.staysUnderPointer else { return }
        let item = QueuedPeek(peek: peek, duration: duration, key: key)
        if state.mode == .notificationPeek, let key, shown?.key == key {
            shown = item
            state.notificationPeek = peek
            holdPeek(duration)
            return
        }
        if first, state.mode == .notificationPeek, let shown { waiting.add(shown, first: true) }
        waiting.add(item, key: key, first: first)
        if state.mode == .closed || (first && state.mode == .notificationPeek) {
            endPeek()
        } else {
            withAnimation(MotionTokens.compactActivity) { state.waitingPeeks = waiting.count }
        }
    }

    private func dropBanner(_ id: String) {
        // A call that stopped ringing. Other banners leave by their own clock.
        waiting.remove { $0.peek.banner?.id == id && $0.duration.isInfinite }
        if let shown, shown.peek.banner?.id == id, shown.duration.isInfinite { endPeek() }
    }

    private func installSwipeGestures() {
        swipeMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self,
                  NotchPreferences.swipeGesturesEnabled,
                  self.state.mode == .open,
                  event.window == self.panel else { return event }

            // Ignore macOS momentum/inertia scroll events completely so one swipe never flips multiple tabs.
            if !event.momentumPhase.isEmpty {
                return event
            }

            if event.phase.contains(.began) {
                self.swipeGestureConsumed = false
                self.swipeAccumX = 0
                return event
            }

            if event.phase.contains(.ended) || event.phase.contains(.cancelled) {
                self.swipeGestureConsumed = false
                self.swipeAccumX = 0
                return event
            }

            let dx = event.scrollingDeltaX
            let dy = event.scrollingDeltaY

            if event.phase.contains(.changed) {
                guard !self.swipeGestureConsumed else { return nil }
                self.swipeAccumX += dx

                if abs(self.swipeAccumX) >= 24 && abs(self.swipeAccumX) > abs(dy) * 1.2 {
                    self.swipeGestureConsumed = true
                    self.swipeTab(delta: self.swipeAccumX < 0 ? 1 : -1)
                    return nil
                } else if dy > 26 && abs(dx) < 10
                    && self.state.activeTab != .clipboard
                    && self.state.activeTab != .shelf
                    && self.state.activeTab != .ai
                    && self.state.activeTab != .calendar
                    && self.state.activeTab != .countdowns {
                    self.swipeGestureConsumed = true
                    self.collapse()
                    return nil
                }
                return event
            }

            // Fallback for discrete mouse wheels without gesture phases.
            let now = Date()
            if event.phase.isEmpty && now.timeIntervalSince(self.lastNonPhaseSwipeAt) > 0.45 && abs(dx) > abs(dy) && abs(dx) > 18 {
                self.lastNonPhaseSwipeAt = now
                self.swipeTab(delta: dx < 0 ? 1 : -1)
                return nil
            }
            return event
        }
    }

    private func swipeTab(delta: Int) {
        let tabs = NotchTab.shown(active: state.activeTab)
        guard let idx = tabs.firstIndex(of: state.activeTab) else { return }
        let next = (idx + delta + tabs.count) % tabs.count
        select(tabs[next])
        NotchSharePicker.performHaptic()
    }

    private func installUnlockObserver() {
        unlockObserver = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("com.apple.screenIsUnlocked"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self, NotchPreferences.unlockPeekEnabled else { return }
            let activeAI = self.state.aiSessions.filter(\.isActive).count
            let sub: String
            if activeAI > 0 {
                sub = "\(activeAI) AI session\(activeAI == 1 ? "" : "s") active"
            } else if self.state.battery.hasBattery {
                sub = "Battery \(self.state.battery.percent)%"
            } else {
                sub = "Ready when you are"
            }
            self.showNotificationPeek(
                NotchNotificationPeek(
                    symbol: "hand.wave.fill",
                    title: "Welcome back",
                    subtitle: sub,
                    tint: .cyan,
                    targetTab: activeAI > 0 ? .ai : .nook
                ),
                duration: 2.8
            )
        }
    }

    // MARK: - Auto-Detect Drag-to-Notch (Shelf & AirDrop Tray)

    private func installDragDetection() {
        lastCompletedDragChangeCount = NSPasteboard(name: .drag).changeCount
        dragMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDragged) { [weak self] _ in
            self?.checkFileDragNearNotch()
        }
        mouseUpMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp) { [weak self] _ in
            guard let self else { return }
            self.lastCompletedDragChangeCount = NSPasteboard(name: .drag).changeCount
            guard self.state.isFileDragHovering else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                self.state.isFileDragHovering = false
                if !self.state.isHovered && self.state.mode == .open && !self.state.showMirror {
                    self.collapse()
                }
            }
        }
    }

    private func checkFileDragNearNotch() {
        if UserDefaults.standard.object(forKey: "notchAutoDrag") != nil && !UserDefaults.standard.bool(forKey: "notchAutoDrag") {
            return
        }
        let dragBoard = NSPasteboard(name: .drag)
        // Ignore stale file URLs left in NSPasteboard(.drag) from a previous drag session.
        guard dragBoard.changeCount != lastCompletedDragChangeCount else { return }
        let hasFiles = dragBoard.canReadObject(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
        guard hasFiles else { return }

        let loc = NSEvent.mouseLocation
        let screenFrame = state.geometry.screenFrame
        let halfW = state.geometry.notchWidth / 2
        let centerX = screenFrame.midX + CGFloat(NotchPreferences.offsetX)
        let topY = screenFrame.maxY - CGFloat(NotchPreferences.offsetY)
        let notchRect = NSRect(
            x: centerX - halfW,
            y: topY - state.geometry.notchHeight,
            width: state.geometry.notchWidth,
            height: state.geometry.notchHeight + max(0, CGFloat(NotchPreferences.offsetY))
        )

        if notchRect.contains(loc) {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if !self.state.isFileDragHovering {
                    self.state.isFileDragHovering = true
                    self.open(tab: .shelf)
                }
            }
        }
    }
}

#if JEROX_HARNESS
extension NotchWindowController {
    var harnessPanel: NSPanel? { panel }

    /// Shows the panel without starting any monitor, timer or shortcut.
    func startPanelOnly(model: AppModel) {
        self.model = model
        enabled = true
        ensurePanel()
        repositionPanel()
        panel?.orderFrontRegardless()
    }

    /// Same as a two-finger swipe to that tab.
    func harnessSelect(_ tab: NotchTab) { select(tab) }
}
#endif
