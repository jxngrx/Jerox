#if JEROX_HARNESS
import AppKit
import QuartzCore
import SwiftUI

/// Test mode for the notch, compiled only when `JEROX_HARNESS` is defined (see `scripts/harness.sh`).
/// Shows the notch with invented sample content, runs one scripted check, writes the result and quits.
/// Nothing else of the app starts: no clipboard polling, shortcuts, Sparkle, Keychain, media or network.
///
/// JX3_MODE=measure|tabs|shots|windows|extras|circle   JX3_OUT=<folder>   JX3_LABEL=<name>   JX3_SCREEN=<index>
@MainActor
enum NotchHarness {
    private static let env = ProcessInfo.processInfo.environment
    private static var out: URL { URL(fileURLWithPath: env["JX3_OUT"] ?? NSTemporaryDirectory()) }
    private static var label: String { env["JX3_LABEL"] ?? "run" }
    static var screen: NSScreen? {
        guard let i = env["JX3_SCREEN"].flatMap(Int.init), NSScreen.screens.indices.contains(i) else { return nil }
        return NSScreen.screens[i]
    }

    /// The sub-page a tab opens on, by its label.
    static var page = ""

    static func run() {
        URLProtocol.registerClass(HarnessNetwork.self)
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        // The app delegate object exists for the views that look it up, but it is never installed,
        // so `applicationDidFinishLaunching` does not run.
        let delegate = appDelegate
        DispatchQueue.main.async {
            Task { @MainActor in
                await script(delegate.notch, delegate.model)
                app.terminate(nil)
            }
        }
        app.run()
    }

    private static func script(_ notch: NotchWindowController, _ model: AppModel) async {
        fill(notch.state)
        notch.startPanelOnly(model: model)
        await pause(1.0)
        if env["JX3_MODE"] != "offers" { // everything below shows the downloaded features
            for pack in Pack.all { PackStore.shared.install(pack.id) }
            for _ in 0..<100 where !PackStore.shared.working.isEmpty { await pause(0.1) }
            print("features: \(PackStore.shared.installed.sorted()) \(PackStore.shared.errors)")
        }
        switch env["JX3_MODE"] ?? "measure" {
        case "shots": await shots(notch)
        case "tabs": await tabs(notch)
        case "offers": await HarnessWindows.offers(model: model, out: out)
        case "settings": await HarnessWindows.shots(model: model, out: out, settingsOnly: true)
        case "windows": await HarnessWindows.shots(model: model, out: out)
        case "extras":
            await extras(notch)
            await HarnessWindows.extras(notch: notch, model: model, out: out)
        case "film": await film(notch)
        case "film2": await filmPicker(model); await filmFace()
        case "tour": await tour()
        case "site": await HarnessSite.run(notch, model, out)
        case "circle": await NotchCircleAskController.shared.harnessCheck(out: out, label: label)
        default: await measure(notch)
        }
    }

    /// Every step and picture of the first-run tour, and the first page of "What's new".
    private static func tour() async {
        func snap(_ view: OnboardingView, _ name: String) async {
            let (window, host) = offscreen(view, OnboardingView.size.width, OnboardingView.size.height)
            await pause(name.contains("face") ? 1.4 : 0.4)
            write(host, to: out.appendingPathComponent("\(name).png"))
            window.close()
        }
        for (i, step) in TourStep.allCases.enumerated() {
            for shot in 0..<max(1, step.shots.count) { await snap(OnboardingView(step: i, shot: shot, still: true) {}, "tour-\(i)-\(step)-\(shot)") }
        }
        await snap(OnboardingView(steps: TourStep.whatsNew, version: "9.9.9", still: true) {}, "whats-new")
        // The tour running by itself.
        let (window, host) = offscreen(OnboardingView(step: 4) {}, OnboardingView.size.width, OnboardingView.size.height)
        for i in 0..<60 { await pause(0.15); write(host, to: out.appendingPathComponent(String(format: "live-%02d.png", i))) }
        window.close()
    }

    static func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

    // MARK: - Sample content (invented)

    private static func fill(_ s: NotchState) {
        s.nowPlaying = NowPlayingInfo(source: "Example Player", title: "Example track", artist: "Example artist", album: "Example", isPlaying: true, duration: 214, canSeek: true)
        s.playbackPosition = 61
        s.battery = BatteryStatus(percent: 72, isCharging: false, isPluggedIn: true, hasBattery: true)
        s.telemetry.cpuPercent = 23
        s.telemetry.memoryUsedGB = 9.4
        s.telemetry.diskTotalGB = 245
        s.telemetry.diskUsedGB = 180
        s.telemetry.diskFreeGB = 65
        s.history = SystemHistory(cpu: (0..<40).map { 24 + 14 * sin(Double($0) / 3) }, memory: (0..<40).map { 55 + 6 * sin(Double($0) / 7) },
                                  disk: (0..<40).map { 71 + Double($0) / 16 }, battery: (0..<40).map { 95 - Double($0) * 0.6 }, lastSlow: Date())
        s.todos = [NotchTodoItem(title: "Example reminder", reminderID: "1", due: Date() - 200_000), NotchTodoItem(title: "Second example", reminderID: "2", due: Date()),
                   NotchTodoItem(title: "Typed in Jerox")]
        s.calendarAuthorized = true
        let start = Calendar.current.date(bySettingHour: 23, minute: 30, second: 0, of: Date())!
        s.events = [
            NotchCalendarEvent(id: "1", title: "Example meeting", startDate: start, endDate: start.addingTimeInterval(1500), isAllDay: false, colorHex: "#0a84ff", meetingURL: URL(string: "https://meet.google.com/example")),
            NotchCalendarEvent(id: "2", title: "Example all-day event", startDate: start, endDate: start, isAllDay: true, colorHex: "#0a84ff", meetingURL: nil),
        ]
        s.monthEventDays = [3, 11, 25]
        s.aiSessions = [AISession(
            id: "example", sessionID: "example", provider: .claude, title: "Example session", projectName: "example-project",
            cwd: nil, fileURL: URL(fileURLWithPath: "/dev/null"), lastUpdated: Date(), isActive: false, isThinking: false,
            totalSteps: 12, inputTokens: 18_000, outputTokens: 2_400,
            messages: [
                AISessionMessage(id: "m1", role: .user, text: "Example question about the build.", stepSummary: nil, stepCount: 0),
                AISessionMessage(id: "m2", role: .assistant, text: "Example answer: the build passes and all checks are green.", stepSummary: "Ran tests", stepCount: 3),
            ],
            statusLine: "Idle")]
    }

    // MARK: - Frame timing

    private static func measure(_ notch: NotchWindowController) async {
        guard let view = notch.harnessPanel?.contentView else { return }
        let recorder = FrameRecorder(view: view)
        let s = notch.state
        // The app moves the playback position once a second while music plays.
        let tick = Timer(timeInterval: 1, repeats: true) { _ in tickPlayback(s) }
        RunLoop.main.add(tick, forMode: .common)
        notch.open(tab: .nook); await pause(0.8); notch.collapse(); await pause(0.8)   // warm up
        await recorder.calibrate()

        for i in 0..<20 {
            let tab: NotchTab = i % 2 == 0 ? .nook : .system
            await recorder.record("open") { notch.open(tab: tab) }
            await recorder.record("close") { notch.collapse() }
        }
        notch.open(tab: .nook); await pause(0.8)
        for round in ["first tab visit", "tab switch"] {
            for tab in NotchTab.allCases.dropFirst() + [.nook] {
                await recorder.record(round) { notch.harnessSelect(tab) }
            }
        }
        notch.collapse(); await pause(0.8)
        for _ in 0..<10 {
            await recorder.record("interrupted") {
                notch.open(tab: .nook)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { notch.collapse() }
            }
        }
        tick.invalidate()
        recorder.write(to: out.appendingPathComponent("\(label).json"), label: label)
    }

    /// Longest gap for each tab on its own, five rounds, printed. Also the thing to point a profiler at.
    private static func tabs(_ notch: NotchWindowController) async {
        guard let view = notch.harnessPanel?.contentView else { return }
        let recorder = FrameRecorder(view: view)
        await recorder.calibrate()
        notch.open(tab: .nook); await pause(0.8)
        for _ in 0..<5 {
            for tab in NotchTab.allCases.dropFirst() + [.nook] {
                await recorder.record("\(tab)") { notch.harnessSelect(tab) }
            }
        }
        for _ in 0..<5 {
            notch.collapse(); await pause(0.6)
            await recorder.record("open \(NotchTab.nook)") { notch.open(tab: .nook) }
        }
        recorder.printLongest()
    }

    private static func tickPlayback(_ s: NotchState) { s.playbackPosition += 1 }

    // MARK: - Pictures of the harness's own window

    private static func shots(_ notch: NotchWindowController) async {
        snap(notch, "closed")
        for tab in NotchTab.allCases {
            notch.open(tab: tab)
            await pause(1.0)
            snap(notch, "tab-\(tab)")
        }
        notch.showControls(true)
        await pause(0.8)
        snap(notch, "sound-and-display")

        for (tab, name) in [(NotchTab.more, "Calc"), (.more, "Prompter"), (.more, "Shell"), (.more, "Session"),
                            (.tools, "Mixer"), (.tools, "Storage"), (.ai, "Usage")] {
            notch.open(tab: .nook)
            await pause(0.8)
            page = name
            if name == "Shell" { ShellRunner.shared.command = "echo Example output; sleep 20"; ShellRunner.shared.run() }
            notch.harnessSelect(tab)
            await pause(1.0)
            snap(notch, "sub-\(name.lowercased())")
            if name == "Shell" {
                ShellRunner.shared.stop()
                await pause(1.0)
                snap(notch, "sub-shell-stopped")
            }
            page = ""
        }
        // The real monitor, before the dots are set by hand below.
        let monitor = PrivacyMonitor()
        monitor.start(state: notch.state)
        await pause(1.0)
        print("privacy monitor: camera \(notch.state.cameraInUse), microphone \(notch.state.micInUse)")
        for tab in [NotchTab.finance, .calendar, .ai, .home, .nook, .system] {   // nothing loaded, nothing found
            notch.state.nowPlaying = NowPlayingInfo()
            notch.state.events = []; notch.state.calendarAuthorized = false
            notch.state.aiSessions = []
            notch.state.battery = BatteryStatus(); notch.state.telemetry = SystemTelemetry()
            notch.open(tab: tab)
            await pause(1.0)
            snap(notch, "empty-\(tab)")
        }
        notch.state.cameraInUse = true; notch.state.micInUse = true
        await pause(0.5)
        snap(notch, "dots-open")
        notch.collapse()
        await pause(0.8)
        snap(notch, "dots-closed")
    }

    /// Breaks, other apps' notifications in a line, lyrics, and every widget at once.
    private static func messages(_ notch: NotchWindowController) async {
        let s = notch.state
        for kind in WellnessKind.allCases {
            notch.remind(kind); await pause(0.9); snap(notch, "break-\(kind.rawValue)")
            BreakView.harnessEarned = 10
            notch.endPeek(); await pause(0.5)
            notch.remind(kind); await pause(0.9); snap(notch, "break-\(kind.rawValue)-done")
            BreakView.harnessEarned = nil
            notch.endPeek(); await pause(0.5)
        }
        func banner(_ app: String, _ title: String, _ body: String, _ actions: [String]) {
            let b = MacBanner(id: title, app: app, title: title, subtitle: "", body: body, actions: actions)
            let icon = NSWorkspace.shared.icon(forFile: "/System/Applications/\(app).app")
            notch.showNotificationPeek(NotchNotificationPeek(symbol: "bell.badge.fill", title: title, subtitle: body, artwork: icon, banner: b),
                                       duration: b.isCall ? .infinity : 5, first: b.isCall)
        }
        banner("Messages", "Example person", "First example message, long enough to need a second line in the notch so wrapping shows.", ["Reply"])
        banner("Mail", "Example sender", "Second example", [])
        banner("Calendar", "Example event", "Third example", [])
        await pause(0.8); snap(notch, "message-1-of-3")
        banner("FaceTime", "Example caller", "FaceTime Video", ["Answer", "Decline"])
        await pause(0.8); snap(notch, "message-call-first")
        var order: [String] = []
        for _ in 0..<5 {
            order.append(s.mode == .notificationPeek ? s.notificationPeek?.title ?? "" : "closed")
            notch.endPeek(); await pause(0.4)
        }
        print("queue:", order == ["Example caller", "Example person", "Example sender", "Example event", "closed"] ? "ok" : "WRONG \(order)")
        banner("Mail", "Example sender", "Interrupted by the volume keys", [])
        await pause(0.5)
        s.hud = NotchHUDInfo(value: 0.4)
        notch.showPeek(.hudPeek, duration: 0.6)
        await pause(0.3); let during = s.mode
        await pause(0.9)
        print("volume over a message:", during == .hudPeek && s.mode == .notificationPeek ? "ok" : "WRONG")
        notch.open(tab: .home); await pause(0.4)
        banner("Mail", "Example sender", "Arrives while open", [])
        await pause(0.3); let open = s.mode
        LyricsService.shared.harnessFill(LyricsService.harnessSample)
        await pause(1.0); snap(notch, "lyrics")
        LyricsService.shared.harnessFill([])
        await pause(0.8); snap(notch, "lyrics-none")
        notch.collapse(); await pause(1.2)
        print("message while open:", open == .open && s.mode == .notificationPeek ? "ok" : "WRONG")
        notch.endPeek(); await pause(0.5)
        for widget in NookWidget.allCases { UserDefaults.standard.set(![.media, .focus].contains(widget), forKey: widget.key) }
        notch.refreshGeometryAndTheme()
        notch.open(tab: .nook); await pause(1.0)
        if let view = notch.harnessPanel?.contentView { write(view, to: out.appendingPathComponent("all-widgets.png"), height: 300) }
        for widget in NookWidget.allCases { UserDefaults.standard.removeObject(forKey: widget.key) }
        notch.refreshGeometryAndTheme()
        notch.collapse(); await pause(0.8)
    }

    /// Short messages, the tray with files, and the closed notch with an activity.
    private static func extras(_ notch: NotchWindowController) async {
        let s = notch.state
        s.hud = NotchHUDInfo(value: 0.6)
        s.notificationPeek = NotchNotificationPeek(symbol: "music.note", title: "Example track", subtitle: "Example artist")
        await messages(notch)
        for (mode, name) in [(NotchMode.batteryPeek, "peek-battery"), (.hudPeek, "peek-volume"), (.notificationPeek, "peek-message")] {
            s.mode = mode
            await pause(0.8)
            snap(notch, name)
        }
        let files = HarnessWindows.samples(["png", "pdf", "txt"])
        s.shelfItems = files
        notch.open(tab: .shelf); await pause(1.0); snap(notch, "tray-files")
        s.trayListMode = true; await pause(0.8); snap(notch, "tray-list")
        s.trayListMode = false
        s.conversionState = .running(fileName: "Example.png", sourceURL: files[0], progress: 0.4)
        await pause(0.8); snap(notch, "tray-converting")
        notch.collapse(); await pause(0.8); snap(notch, "closed-converting")
        notch.open(tab: .shelf)
        s.conversionState = .completed(outputURL: files[0], sourceURL: files[0]); await pause(1.0); snap(notch, "tray-converted")
        s.conversionState = .failed(message: "Example.png could not be converted."); await pause(0.8); snap(notch, "tray-failed")
        s.conversionState = .idle
        notch.collapse(); await pause(0.8)
        s.nowPlaying.isPlaying = false; await pause(0.5); snap(notch, "closed-files")
        s.focusTotal = 1500; s.focusRemaining = 900; s.focusRunning = true
        await pause(0.8); snap(notch, "closed-focus")
        s.focusRunning = false; s.nowPlaying.isPlaying = true
    }

    private static func snap(_ notch: NotchWindowController, _ name: String) {
        guard let view = notch.harnessPanel?.contentView else { return }
        write(view, to: out.appendingPathComponent("\(name).png"), width: 1100, height: 400)
    }

    /// The real break reminders, frame by frame, for videos. Sample points only.
    private static func film(_ notch: NotchWindowController) async {
        let yesterday = Date().addingTimeInterval(-86_400).timeIntervalSinceReferenceDate
        let sample = Data("{\"total\":290,\"today\":20,\"streak\":6,\"day\":\(yesterday),\"last\":{}}".utf8)
        if let wellness = try? JSONDecoder().decode(Wellness.self, from: sample) { NotchPreferences.wellness = wellness; notch.state.wellness = wellness }
        guard let view = notch.harnessPanel?.contentView else { return }
        let tile = NSHostingView(rootView: FilmPoints(state: notch.state))
        let window = NSWindow(contentRect: NSRect(x: -9000, y: -9000, width: 520, height: 420), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.isOpaque = false; window.backgroundColor = .clear; window.contentView = tile; window.orderBack(nil)
        await pause(0.5)
        await record(tile, "points", seconds: 3, width: 520, height: 420) { await pause(0.8); notch.finish(.breathe) }
        window.close()
        for (kind, wait, tail) in [(WellnessKind.posture, 2.4, 3.0), (.eyes, 2.0, 5.0), (.water, 2.0, 3.0)] {
            await record(view, "\(kind)", seconds: 0.3 + wait + tail, width: 560, height: 230) {
                await pause(0.3); notch.remind(kind)
                await pause(wait); NotificationCenter.default.post(name: .init("harnessTakeBreak"), object: nil)
            }
            notch.collapse(); await pause(1.5)
        }
    }

    static func offscreen(_ view: some View, _ width: CGFloat, _ height: CGFloat) -> (NSWindow, NSView) {
        let window = NSWindow(contentRect: NSRect(x: -9000, y: -9000, width: width, height: height), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.isOpaque = false; window.backgroundColor = .clear
        window.appearance = NSAppearance(named: .darkAqua)
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []
        window.contentView = host; window.orderBack(nil)
        return (window, host)
    }

    /// The real clipboard list with invented copies: open, type two letters, one left.
    private static func filmPicker(_ model: AppModel) async {
        model.history = ClipboardHistory()
        for text in ["npm run build", "Invoice 2041 is due on Friday", "14 Lake View Road, Pune 411001", "Meeting moved to 4 pm", "https://example.com/brief"] {
            model.add(Captured(clip: Clip(text, kind: classifyText(text))))
        }
        if let cat = try? Data(contentsOf: out.deletingLastPathComponent().appendingPathComponent("cat.png")) {
            model.add(Captured(clip: Clip("", kind: .image, blobExt: "png", hash: sha256Hex(cat)), payload: cat, thumb: thumbnailPNG(cat)))
        }
        let (window, view) = offscreen(PickerView(model: model, onPaste: { _, _ in }), PickerMetrics.width, PickerMetrics.height)
        await pause(0.8)
        await record(view, "list", seconds: 3.2, width: PickerMetrics.width, height: PickerMetrics.height) {
            await pause(1.0); model.history.setQuery("l")
            await pause(0.25); model.history.setQuery("la")
        }
        window.close()
    }

    /// Learning a face and the scan, driven by numbers. The camera stays off.
    private static func filmFace() async {
        FaceLessonView.harnessLesson = FaceLesson()
        let (lesson, ring) = offscreen(FaceLessonView(), 400, 440)
        await pause(0.8)
        await record(ring, "learn", seconds: 2.6, width: 400, height: 326) {
            func show(_ times: Int, yaw: Double = 0, pitch: Double = 0, eyes: Double = 0.3) async {
                for _ in 0..<times { NotificationCenter.default.post(name: .init("harnessFace"), object: FaceFrame(time: 0, print: [1, 0], eyes: eyes, yaw: yaw, pitch: pitch)); await pause(0.045) }
            }
            await pause(0.3)
            await show(6); await show(4, yaw: 0.4); await show(4, yaw: -0.4); await show(4, pitch: 0.2)
            for _ in 0..<3 { await show(1, eyes: 0.1); await show(1) }
        }
        lesson.close()
        FaceID.shared.harness(faces: [], password: true, phase: .looking)
        let (drop, view) = offscreen(FaceNotchView(face: .shared, top: 32), 201, 182)
        await record(view, "scan", seconds: 4.2, width: 201, height: 182) {
            await pause(1.3); FaceID.shared.harness(faces: [], password: true, phase: .blink)
            await pause(1.0); FaceID.shared.harness(faces: [], password: true, phase: .known("Sam"))
        }
        drop.close()
    }

    private struct FilmPoints: View {
        var state: NotchState
        var body: some View {
            PointsTile(wellness: state.wellness).frame(width: 120).environment(\.colorScheme, .dark)
                .animation(.spring(response: 0.6), value: state.wellness.total)
                .scaleEffect(4).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private static func record(_ view: NSView, _ name: String, seconds: Double, width: CGFloat, height: CGFloat, _ act: @escaping @MainActor () async -> Void) async {
        let folder = out.appendingPathComponent(name)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let b = view.bounds, rect = NSRect(x: b.midX - width / 2, y: view.isFlipped ? b.minY : b.maxY - height, width: width, height: height)
        var frames: [(Double, NSBitmapImageRep)] = []
        let start = Date()
        Task { await act() }
        while Date().timeIntervalSince(start) < seconds {
            if let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width * 3), pixelsHigh: Int(height * 3), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) {
                rep.size = rect.size
                view.cacheDisplay(in: rect, to: rep); frames.append((Date().timeIntervalSince(start), rep))
            }
            await pause(max(0.002, Double(frames.count) / 30 - Date().timeIntervalSince(start)))
        }
        for (time, rep) in frames { try? rep.representation(using: .png, properties: [:])?.write(to: folder.appendingPathComponent(String(format: "%06.3f.png", time))) }
        print("\(name): \(frames.count) frames in \(seconds) s")
    }

    static func write(_ view: NSView, to url: URL, width: CGFloat? = nil, height: CGFloat? = nil) {
        let b = view.bounds
        let w = min(width ?? b.width, b.width), h = min(height ?? b.height, b.height)
        let rect = NSRect(x: b.midX - w / 2, y: view.isFlipped ? b.minY : b.maxY - h, width: w, height: h)
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(w * 2), pixelsHigh: Int(h * 2), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return }
        rep.size = rect.size
        view.cacheDisplay(in: rect, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
}

/// Records the gap between display-link callbacks for 0.6 s after each scripted change.
/// A gap over 1.5 display intervals is a late frame. This sees main-thread stalls, not the render server.
@MainActor
private final class FrameRecorder: NSObject {
    private var link: CADisplayLink?
    private var interval = 0.0
    private var displayHz = 60
    private var last: Double?
    private var changed: Double?
    private var gaps: [Double] = []
    private var stale: [Double] = []
    private var delays: [String: [Double]] = [:]
    private var results: [String: [[Double]]] = [:]

    init(view: NSView) {
        super.init()
        let link = view.displayLink(target: self, selector: #selector(frame(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
        displayHz = view.window?.screen?.maximumFramesPerSecond ?? 60
    }

    /// macOS may call an app less often than the screen refreshes (every third frame on a 165 Hz screen here,
    /// even for an empty window). Late means late against that resting pace.
    func calibrate() async {
        gaps = []
        await NotchHarness.pause(1.5)
        interval = gaps.sorted()[gaps.count / 2]
    }

    @objc private func frame(_ link: CADisplayLink) {
        // The first callback after a change is measured from the change, so a slow first frame still counts.
        if let last { gaps.append(link.timestamp - last) } else if let changed { gaps.append(CACurrentMediaTime() - changed) }
        if last == nil, let changed, link.timestamp < changed {
            // This callback was queued before the change returned. Its time lies inside the wait that `startDelay`
            // already reports, so counting on from it would count that wait twice.
            stale.append(changed - link.timestamp)
            last = changed
        } else {
            last = link.timestamp
        }
    }

    /// Frames count from the moment `change` returns, when motion can start. Time spent before that is `startDelay`.
    func record(_ name: String, _ change: () -> Void) async {
        let start = CACurrentMediaTime()
        change()
        delays[name, default: []].append(CACurrentMediaTime() - start)
        gaps = []; last = nil; changed = CACurrentMediaTime()
        await NotchHarness.pause(0.6)
        results[name, default: []].append(gaps)
        await NotchHarness.pause(0.15)
    }

    func printLongest() {
        link?.invalidate()
        for (name, runs) in results.sorted(by: { $0.key < $1.key }) {
            print(name.padding(toLength: 14, withPad: " ", startingAt: 0),
                  runs.map { r in "\(Int(((r.max() ?? 0) * 1000).rounded()))/\(r.filter { $0 > interval * 1.5 }.count)" }.joined(separator: "  "),
                  "  delay", (delays[name] ?? []).map { "\(Int(($0 * 1000).rounded()))" }.joined(separator: " "))
        }
    }

    func write(to url: URL, label: String) {
        link?.invalidate()
        var report: [String: Any] = ["label": label, "displayHz": displayHz, "pacedHz": (1 / interval).rounded(),
                                     "queuedCallbacks": stale.count, "queuedCallbackMaxAgeMs": ((stale.max() ?? 0) * 10_000).rounded() / 10]
        for (name, runs) in results {
            let all = runs.flatMap { $0 }
            let late = all.filter { $0 > interval * 1.5 }
            let hitch = late.reduce(0) { $0 + $1 - interval }
            var positions: [Int] = []
            for r in runs { for (i, gap) in r.enumerated() where gap > interval * 1.5 { positions.append(i) } }
            report[name] = [
                "changes": runs.count, "frames": all.count, "late": late.count,
                "changesWithLateFrame": runs.filter { $0.contains { $0 > interval * 1.5 } }.count,
                "startDelayMs": ((delays[name] ?? []).sorted()[runs.count / 2] * 10_000).rounded() / 10,
                "startDelayMaxMs": ((delays[name]?.max() ?? 0) * 10_000).rounded() / 10,
                "longestMs": ((all.max() ?? 0) * 10_000).rounded() / 10,
                "lateFramePositions": positions,   // 0 is the first frame of a change
                "hitchMsPerSecond": (hitch * 1000 / max(0.001, all.reduce(0, +)) * 10).rounded() / 10,
            ]
        }
        let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
        try? data?.write(to: url)
    }
}

/// Answers every request inside the app, so the harness never reaches the network.
private final class HarnessNetwork: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { request.url?.isFileURL != true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        guard let url = request.url, url.host == "query1.finance.yahoo.com" else {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        // One symbol has no price and one is priced in rupees, to show both cases.
        let symbol = url.lastPathComponent
        let price = symbol.hasPrefix("ETH") ? "" : "\"regularMarketPrice\": 123.45,"
        let currency = symbol.hasPrefix("NVDA") ? "INR" : "USD"
        let body = """
        {"chart":{"result":[{"meta":{\(price)"chartPreviousClose":120.0,"currency":"\(currency)"},
        "indicators":{"quote":[{"close":[120.0,121.5,119.8,122.0,123.45]}]}}]}}
        """
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}
#endif
