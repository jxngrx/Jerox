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
    let volume = NotchVolumeMonitor()
    let brightness = NotchBrightnessMonitor()
    let mediaKeys = NotchMediaKeyInterceptor()
    let telemetry = NotchTelemetryMonitor()
    let connectivity = NotchConnectivityMonitor()
    let calendar = NotchCalendarService()
    let ai = AISessionMonitor()
    let sideAIDock = NotchSideAIDockController()
    let converter = NotchQuickConverter()

    private var panel: NotchPanel?
    private var hoverTimer: DispatchWorkItem?
    private var peekTimer: DispatchWorkItem?
    private var shrinkTimer: DispatchWorkItem?
    private var focusTimer: Timer?
    private var waterTimer: Timer?
    private var eyeBreakTimer: Timer?
    private var postureTimer: Timer?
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
            LyricsService.shared.fetchIfNeeded(title: info.title, artist: info.artist)
            self?.showNotificationPeek(
                NotchNotificationPeek(
                    symbol: "music.note",
                    title: info.title,
                    subtitle: info.artist.isEmpty ? info.source : info.artist,
                    tint: self?.state.artworkAccent ?? .white,
                    targetTab: .home,
                    artwork: art
                ),
                duration: 2.8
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

        installDragDetection()
        Task { @MainActor in
            FloatingFilePocketController.shared.start()
            NotchCircleAskController.shared.installHoldShortcut()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) { [weak self] in
            guard let self, self.state.mode == .closed else { return }
            self.showNotificationPeek(
                NotchNotificationPeek(
                    symbol: "hand.wave.fill",
                    title: "hello",
                    subtitle: "",
                    tint: Color(red: 0.62, green: 0.72, blue: 1.0)
                ),
                duration: 2.3
            )
        }
        installSwipeGestures()
        installUnlockObserver()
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
        enabled = false
        hoverTimer?.cancel()
        peekTimer?.cancel()
        shrinkTimer?.cancel()
        focusTimer?.invalidate()
        focusTimer = nil
        waterTimer?.invalidate()
        waterTimer = nil
        media.stop()
        ai.stop()
        sideAIDock.stop()
        telemetry.stop()
        connectivity.stop()
        battery.stop()
        volume.stop()
        brightness.stop()
        mediaKeys.stop()
        if let dragMonitor { NSEvent.removeMonitor(dragMonitor) }
        if let mouseUpMonitor { NSEvent.removeMonitor(mouseUpMonitor) }
        if let swipeMonitor { NSEvent.removeMonitor(swipeMonitor) }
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
        state.geometry = NotchGeometry.current(for: primaryNotchScreen())
        state.themeVersion += 1
        applyPanelFrame(expanded: state.mode != .closed)
        sideAIDock.syncVisibility()
        scheduleWaterReminder()
    }

    func previewWaterReminder() {
        showNotificationPeek(
            NotchNotificationPeek(
                symbol: "drop.fill",
                title: "💧 Time to drink water",
                subtitle: "Take a sip — stay hydrated ✨",
                tint: .cyan,
                targetTab: .nook
            ),
            duration: 4.0
        )
        NotchSharePicker.performHaptic()
    }

    private func scheduleWaterReminder() {
        waterTimer?.invalidate()
        waterTimer = nil
        eyeBreakTimer?.invalidate()
        eyeBreakTimer = nil
        postureTimer?.invalidate()
        postureTimer = nil
        guard enabled else { return }
        if NotchPreferences.waterReminderEnabled {
            let seconds = TimeInterval(NotchPreferences.waterIntervalMinutes * 60)
            let t = Timer(timeInterval: seconds, repeats: true) { [weak self] _ in
                self?.previewWaterReminder()
            }
            RunLoop.main.add(t, forMode: .common)
            waterTimer = t
        }
        if NotchPreferences.eyeBreakEnabled {
            let t = Timer(timeInterval: 20 * 60, repeats: true) { [weak self] _ in
                self?.showNotificationPeek(
                    NotchNotificationPeek(symbol: "eye.fill", title: "👀 20-20-20 Eye Break", subtitle: "Look 20 ft away for 20s", tint: .mint, targetTab: .nook),
                    duration: 4.5
                )
            }
            RunLoop.main.add(t, forMode: .common)
            eyeBreakTimer = t
        }
        if NotchPreferences.postureReminderEnabled {
            let t = Timer(timeInterval: 45 * 60, repeats: true) { [weak self] _ in
                self?.showNotificationPeek(
                    NotchNotificationPeek(symbol: "figure.mind.and.body", title: "🧘 Posture Check", subtitle: "Relax shoulders & sit tall", tint: .purple, targetTab: .nook),
                    duration: 4.0
                )
            }
            RunLoop.main.add(t, forMode: .common)
            postureTimer = t
        }
    }

    func open(tab: NotchTab? = nil, mirror: Bool = false) {
        if !enabled, let model {
            UserDefaults.standard.set(true, forKey: "notchEnabled")
            start(model: model)
        }
        peekTimer?.cancel()
        hoverTimer?.cancel()
        shrinkTimer?.cancel()
        if let tab {
            state.showControlsOverlay = false
            state.activeTab = tab
        }
        if mirror { state.showMirror = true }
        applyPanelFrame(mode: .open)
        state.volumeLevel = SystemAudioControl.getVolume()
        state.isMuted = SystemAudioControl.isMuted()
        state.brightnessLevel = SystemBrightnessControl.getBrightness()
        if state.activeTab == .calendar { calendar.refresh(dayOffset: state.selectedDayOffset) }
        if state.activeTab == .ai { ai.refresh() }
        panel?.ignoresMouseEvents = false
        withAnimation(MotionTokens.open) {
            state.mode = .open
        }
        panel?.orderFrontRegardless()
    }

    func makeKeyForInput() {
        NSApp.activate(ignoringOtherApps: true)
        panel?.makeKeyAndOrderFront(nil)
    }

    func collapse() {
        hoverTimer?.cancel()
        shrinkTimer?.cancel()
        state.isFileDragHovering = false
        state.showMirror = false
        withAnimation(MotionTokens.close) {
            state.mode = .closed
        }
        updateMousePassthrough()
    }

    func toggleMirror() {
        if state.mode == .open && state.showMirror {
            state.showMirror = false
        } else {
            open(mirror: true)
        }
    }

    func toggleFocusTimer(minutes: Int) {
        focusTimer?.invalidate()
        focusTimer = nil
        waterTimer?.invalidate()
        waterTimer = nil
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
            onOpenNotification: { [weak self] peek in
                guard let self else { return }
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
        installMousePassthrough()
    }

    private func installMousePassthrough() {
        let handler: (NSEvent) -> Void = { [weak self] _ in
            self?.updateMousePassthrough()
        }
        hitTestGlobalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged], handler: handler)
        hitTestLocalMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] event in
            self?.updateMousePassthrough()
            return event
        }
    }

    private func updateMousePassthrough() {
        guard let panel else { return }
        if state.isFileDragHovering || state.isDropTargeted || state.isAirDropTargeted {
            panel.ignoresMouseEvents = false
            return
        }
        let loc = NSEvent.mouseLocation
        let hit = currentVisibleRect().insetBy(dx: -8, dy: -8).contains(loc)
        if panel.ignoresMouseEvents == hit {
            panel.ignoresMouseEvents = !hit
        }
    }

    private func currentVisibleRect() -> NSRect {
        let screen = primaryNotchScreen()
        let frame = screen.frame
        let size = panelSize(for: state.mode, screenWidth: frame.width)
        let w = min(frame.width, size.width)
        let h = size.height
        let x = frame.midX - w / 2 + CGFloat(NotchPreferences.offsetX)
        let y = frame.maxY - h - CGFloat(NotchPreferences.offsetY)
        return NSRect(x: x, y: y, width: w, height: h)
    }

    private func primaryNotchScreen() -> NSScreen {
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

    func syncPanelFrame() {
        // Panel frame stays fixed at max size to eliminate synchronous setFrame hitches.
        // Only click-through hit region updates dynamically.
        updateMousePassthrough()
    }

    private func repositionPanel() {
        state.geometry = NotchGeometry.current(for: primaryNotchScreen())
        applyFixedPanelFrame()
    }

    private func applyPanelFrame(expanded: Bool) {
        updateMousePassthrough()
    }

    private func applyPanelFrame(mode: NotchMode) {
        updateMousePassthrough()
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

    private func panelSize(for mode: NotchMode, screenWidth: CGFloat) -> CGSize {
        let g = state.geometry
        switch mode {
        case .closed:
            let standby = NotchStandbyMode(rawValue: UserDefaults.standard.string(forKey: "notchStandbyMode") ?? "") ?? .minimal
            let hasWing = standby != .minimal || state.focusRunning || state.nowPlaying.isPlaying || !state.shelfItems.isEmpty || state.aiSessions.contains(where: \.isActive)
            let extraW: CGFloat = hasWing ? 100 : 0
            let satW: CGFloat = state.focusRunning ? 40 : 0
            return CGSize(width: g.notchWidth + extraW + satW, height: g.notchHeight)
        case .batteryPeek:
            return CGSize(width: g.notchWidth + 160, height: g.notchHeight)
        case .hudPeek:
            if NotchPreferences.hudStyle == .compactWing {
                return CGSize(width: g.notchWidth + 174, height: g.notchHeight)
            }
            return CGSize(width: max(300, g.notchWidth + 132), height: g.notchHeight + 36)
        case .notificationPeek:
            return CGSize(width: max(320, g.notchWidth + 186), height: g.notchHeight + 48)
        case .open:
            let customW = CGFloat(NotchPreferences.expandedWidth)
            let customH = CGFloat(NotchPreferences.expandedHeight)
            let baseW: CGFloat
            let baseH: CGFloat
            if state.showControlsOverlay {
                baseW = max(customW, 560)
                baseH = max(customH, 196)
            } else if state.activeTab == .nook {
                baseW = NotchPreferences.nookContentWidth(maxScreenWidth: screenWidth)
                baseH = max(customH, 234)
            } else if state.activeTab == .home {
                baseW = min(max(customW, 400), 440)
                baseH = 186
            } else if state.activeTab == .clipboard || (state.activeTab == .shelf && state.trayListMode) {
                baseW = min(max(customW, 400), 440)
                baseH = 320
            } else if state.activeTab == .typewriter {
                baseW = max(customW, 580)
                baseH = 264
            } else if state.activeTab == .countdowns || state.activeTab == .more || state.activeTab == .finance {
                baseW = max(customW, 640)
                baseH = 232
            } else {
                baseW = max(customW, 680)
                baseH = max(customH, 212)
            }
            let contentH = state.showMirror ? max(baseH, 224) : baseH
            // Ensure the panel is always wide enough for the floating NotchDockBar underneath
            // so narrow tabs (Music, Clipboard) never clip left/right dock icons.
            let minDockW: CGFloat = 580
            return CGSize(width: max(minDockW, baseW), height: contentH + 46)
        }
    }

    private func handleHover(_ hovering: Bool) {
        hoverTimer?.cancel()
        if hovering {
            if state.mode != .open {
                let item = DispatchWorkItem { [weak self] in
                    guard let self, self.state.isHovered else { return }
                    self.open()
                }
                hoverTimer = item
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: item)
            }
        } else {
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
        peekTimer?.cancel()
        shrinkTimer?.cancel()
        withAnimation(MotionTokens.compactActivity) {
            state.mode = mode
        }
        updateMousePassthrough()
        let hide = DispatchWorkItem { [weak self] in
            guard let self, self.state.mode == mode else { return }
            withAnimation(MotionTokens.close) {
                self.state.mode = .closed
            }
            self.updateMousePassthrough()
        }
        peekTimer = hide
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: hide)
    }

    func showNotificationPeek(_ peek: NotchNotificationPeek, duration: TimeInterval) {
        guard state.mode != .open else { return }
        state.notificationPeek = peek
        showPeek(.notificationPeek, duration: duration)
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
                    && self.state.activeTab != .calendar {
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
        let tabs = NotchTab.allCases
        guard let idx = tabs.firstIndex(of: state.activeTab) else { return }
        let next = (idx + delta + tabs.count) % tabs.count
        withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
            state.showControlsOverlay = false
            state.activeTab = tabs[next]
            if tabs[next] == .calendar { calendar.refresh(dayOffset: state.selectedDayOffset) }
            if tabs[next] == .ai { ai.refresh() }
        }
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
