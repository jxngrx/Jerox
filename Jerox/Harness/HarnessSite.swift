#if JEROX_HARNESS
import AppKit
import SwiftUI

/// Pictures of the real screens for the README and the website.
/// All content is invented. `scripts/harness.sh site <out folder>`
@MainActor
enum HarnessSite {
    static func run(_ notch: NotchWindowController, _ model: AppModel, _ out: URL) async {
        let s = notch.state
        fill(s, model)
        pets(out)
        let sample = Data("{\"total\":290,\"today\":20,\"streak\":6,\"day\":\(Date().timeIntervalSinceReferenceDate),\"last\":{}}".utf8)
        if let wellness = try? JSONDecoder().decode(Wellness.self, from: sample) { NotchPreferences.wellness = wellness; s.wellness = wellness }
        s.shelfItems = files()
        guard let view = notch.harnessPanel?.contentView else { return }
        func still(_ name: String, height: CGFloat = 400) { NotchHarness.write(view, to: out.appendingPathComponent("\(name).png"), width: 1100, height: height) }

        LyricsService.shared.harnessFill([])
        notch.open(tab: .nook); await NotchHarness.pause(1)
        for tab in NotchTab.allCases { notch.open(tab: tab); await NotchHarness.pause(1); still("tab-\(tab)") }
        notch.showControls(true); await NotchHarness.pause(0.8); still("sound"); notch.showControls(false)

        notch.collapse(); await NotchHarness.pause(1.2); still("closed", height: 60)
        LyricsService.shared.harnessFill(lyrics)
        notch.open(tab: .home); await NotchHarness.pause(1.2)
        for (i, line) in lyrics.enumerated() { s.playbackPosition = line.time + 1; await NotchHarness.pause(0.9); still("lyrics-\(i)") }
        s.playbackPosition = 61; await NotchHarness.pause(0.9); still("lyrics")
        LyricsService.shared.harnessFill([]); notch.collapse(); await NotchHarness.pause(1)

        func banner(_ app: String, _ title: String, _ body: String, _ actions: [String]) {
            let b = MacBanner(id: title, app: app, title: title, subtitle: "", body: body, actions: actions)
            notch.showNotificationPeek(NotchNotificationPeek(symbol: "bell.badge.fill", title: title, subtitle: body,
                                                             artwork: NSWorkspace.shared.icon(forFile: "/System/Applications/\(app).app"), banner: b), duration: 9, first: false)
        }
        banner("Messages", "Mia", "Train is on time. See you at the station at six?", ["Reply"])
        banner("Mail", "Print shop", "Your posters are ready", [])
        await NotchHarness.pause(0.9); still("message"); notch.endPeek(); await NotchHarness.pause(0.5); notch.endPeek(); await NotchHarness.pause(0.6)
        for kind in WellnessKind.allCases { notch.remind(kind); await NotchHarness.pause(1.4); still("break-\(kind.rawValue)"); notch.endPeek(); await NotchHarness.pause(0.6) }
        for level in [0.2, 0.4, 0.6, 0.8] { s.hud = NotchHUDInfo(value: level); s.mode = .hudPeek; await NotchHarness.pause(0.8); still("volume-\(Int(level * 10))", height: 80) }
        notch.collapse(); await NotchHarness.pause(0.6)

        for widget in NookWidget.allCases { UserDefaults.standard.set(![.media, .stats, .focus, .todos, .youtube, .calendar, .note, .plant, .awake].contains(widget), forKey: widget.key) }
        notch.refreshGeometryAndTheme(); notch.open(tab: .nook); await NotchHarness.pause(1); still("widgets")
        for widget in NookWidget.allCases { UserDefaults.standard.removeObject(forKey: widget.key) }
        notch.refreshGeometryAndTheme()

        let countdowns = CountdownStore.shared
        countdowns.addDuration(title: "Tea", seconds: 240, symbol: "cup.and.saucer.fill", colorHex: 0xFF9F0A)
        countdowns.addDate(title: "Lisbon", target: Date() + 1_400_000, symbol: "airplane", colorHex: 0x64D2FF)
        notch.open(tab: .nook); notch.open(tab: .countdowns); await NotchHarness.pause(1.4); still("countdowns")
        countdowns.items = []
        notch.collapse()

        await windows(notch, model, out)
    }

    private static func windows(_ notch: NotchWindowController, _ model: AppModel, _ out: URL) async {
        let s = notch.state
        func snap(_ view: some View, _ w: CGFloat, _ h: CGFloat, _ name: String, wait: Double = 0.8) async {
            let (window, host) = NotchHarness.offscreen(view.environment(\.colorScheme, .dark), w, h)
            await NotchHarness.pause(wait)
            NotchHarness.write(host, to: out.appendingPathComponent("\(name).png"))
            window.close()
        }
        UserDefaults.standard.set("dark", forKey: "theme"); applyTheme("dark")
        await snap(PickerView(model: model, onPaste: { _, _ in }), PickerMetrics.width, PickerMetrics.height, "clipboard")
        let choice = PromptChoice()
        choice.prompts = builtInRephrasePrompts; choice.selection = 1
        await snap(PromptPickerView(state: choice, onPick: { _ in }), PromptPickerView.width, PromptPickerView.chrome + CGFloat(choice.prompts.count) * PromptPickerView.rowPitch, "rewrite")
        let dictate = DictateState()
        dictate.bars = [0.3, 0.55, 0.9, 0.6, 1, 0.7, 0.45, 0.8, 0.35]; dictate.elapsed = 7
        dictate.text = "Let's move the review to Thursday so everyone has time to read the draft"
        await snap(DictateMark(state: dictate, onStop: {}), 420, 110, "dictate")
        let circle = CircleAskSession()
        circle.thumbnail = cover; circle.context = .ready
        circle.send = { _, _ in "It's a paper sky lantern. A small flame warms the air inside, and the warm air lifts it." }
        circle.typed("What is this?"); circle.ask()
        await snap(CircleAskCard(session: circle) {}, 490, 240, "circle", wait: 1.2)

        await snap(StudioView(state: { let t = StudioState(); t.category = .home; return t }(), model: model), 1180, 760, "studio")
        await snap(StudioView(state: { let t = StudioState(); t.category = .color; t.selectedTool = .colorPalette; return t }(), model: model), 1180, 760, "studio-color")
        await snap(StudioView(state: { let t = StudioState(); t.category = .screenQR; t.selectedTool = .qrGenerator; return t }(), model: model), 1180, 760, "studio-qr")
        NotchWidgetGalleryView.harnessSection = .all
        await snap(NotchWidgetGalleryView {}, 860, 760, "gallery")
        SettingsView.harnessPage = "mouse"
        await snap(SettingsView(onRetention: {}, onHotkey: {}), 820, 700, "settings-mouse")
        SettingsView.harnessPage = "notch"; NotchSettingsView.harnessSection = .look
        await snap(SettingsView(onRetention: {}, onHotkey: {}), 820, 760, "settings-notch")
        SettingsView.harnessPage = "features"
        await snap(SettingsView(onRetention: {}, onHotkey: {}), 820, 760, "settings-features")

        LyricsService.shared.harnessFill(lyrics)
        await snap(NotchFullscreenPlayerView(state: s, media: notch.media) {}, 1440, 900, "player", wait: 2.5)
        for (i, line) in lyrics.enumerated().prefix(4) { s.playbackPosition = line.time + 1; await snap(NotchFullscreenPlayerView(state: s, media: notch.media) {}, 1440, 900, "player-\(i)", wait: 1.6) }
        s.playbackPosition = 61
        await snap(LockScreenPlayerView(state: s, media: notch.media), 1440, 760, "lockscreen", wait: 1.6)
        LyricsService.shared.harnessFill([])
        await snap(HelloView(), 1440, 900, "hello", wait: 3.6)

        let me = Face(name: "Sam", prints: [[1, 0]], openEyes: 0.3, shutEyes: 0.1, model: FacePrint.model)
        for (name, phase) in [("face-look", FaceID.Phase.looking), ("face-blink", .blink), ("face-known", .known("Sam"))] {
            FaceID.shared.harness(faces: [me], password: true, phase: phase)
            await snap(FaceNotchView(face: .shared, top: 32), 201, 182, name, wait: 1)
        }
        FaceID.shared.harness(faces: [], password: false)
    }

    /// Every pet on a turntable: 24 pictures side by side.
    private static func pets(_ out: URL) {
        for style in MouseCursorStyle.allCases {
            guard let companion = style.companion, let ctx = CGContext(data: nil, width: 24 * 280, height: 280, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { continue }
            for i in 0..<24 {
                var frame = CompanionFrame(pose: companion.stand)
                frame.yaw = -2.2 + Double(i) / 24 * 2 * .pi
                ctx.saveGState()
                ctx.translateBy(x: CGFloat(i) * 280 + 140, y: 70); ctx.scaleBy(x: 2.9, y: 2.9)
                CompanionArt.draw(companion, frame, in: ctx, ground: .zero)
                ctx.restoreGState()
            }
            if let image = ctx.makeImage() { try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: out.appendingPathComponent("pet-\(style.rawValue).png")) }
        }
    }

    // MARK: - Invented content

    private static let lyrics = [(44, "We folded every letter small"), (52, "and lit them on the pier"), (60, "Paper lanterns, paper lanterns"), (66, "carry what we couldn't say from here"), (74, "♪"), (82, "Watch them go")]
        .map { LyricLine(time: $0.0, text: $0.1) }

    /// A cover drawn here: blue dusk over water, three paper lanterns.
    private static let cover = NSImage(size: NSSize(width: 900, height: 900), flipped: false) { r in
        NSGradient(colors: [NSColor(red: 0.42, green: 0.66, blue: 1, alpha: 1), NSColor(red: 0.09, green: 0.33, blue: 0.95, alpha: 1), NSColor(red: 0.02, green: 0.05, blue: 0.22, alpha: 1)])!.draw(in: r, angle: 90)
        NSGradient(colors: [NSColor(red: 0.01, green: 0.03, blue: 0.14, alpha: 1), NSColor(red: 0.07, green: 0.24, blue: 0.70, alpha: 1)])!.draw(in: NSRect(x: 0, y: 0, width: 900, height: 230), angle: 90)
        for (x, y, k) in [(300.0, 520.0, 1.0), (610, 660, 0.62), (690, 390, 0.42)] {
            let glow = NSColor(red: 0.78, green: 0.88, blue: 1, alpha: 1), middle = NSPoint(x: x, y: y)
            NSGradient(colors: [glow.withAlphaComponent(0.5), glow.withAlphaComponent(0.14), glow.withAlphaComponent(0)])!.draw(fromCenter: middle, radius: 0, toCenter: middle, radius: 270 * k, options: [])
            for i in 0..<5 {
                glow.withAlphaComponent(0.34 - Double(i) * 0.06).setFill()
                let w = (150 - Double(i) * 18) * k
                NSBezierPath(roundedRect: NSRect(x: x - w / 2 + Double(i % 2) * 12, y: 190 - Double(i) * 26, width: w, height: 7), xRadius: 3.5, yRadius: 3.5).fill()
            }
            let body = NSBezierPath()
            body.move(to: NSPoint(x: x - 62 * k, y: y - 80 * k)); body.line(to: NSPoint(x: x + 62 * k, y: y - 80 * k))
            body.curve(to: NSPoint(x: x, y: y + 130 * k), controlPoint1: NSPoint(x: x + 120 * k, y: y + 50 * k), controlPoint2: NSPoint(x: x + 90 * k, y: y + 130 * k))
            body.curve(to: NSPoint(x: x - 62 * k, y: y - 80 * k), controlPoint1: NSPoint(x: x - 90 * k, y: y + 130 * k), controlPoint2: NSPoint(x: x - 120 * k, y: y + 50 * k))
            NSGradient(colors: [NSColor(red: 1, green: 1, blue: 1, alpha: 1), NSColor(red: 0.52, green: 0.72, blue: 1, alpha: 1)])!.draw(in: body, angle: 90)
        }
        return true
    }

    private static func files() -> [URL] {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("jerox-site")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let png = cover.tiffRepresentation.flatMap { NSBitmapImageRep(data: $0)?.representation(using: .png, properties: [:]) } ?? Data()
        return [("Lantern cover.png", png), ("Tour dates.txt", Data("Lisbon, Porto, Faro".utf8)), ("Poster back.png", png)].map { name, data in
            let url = folder.appendingPathComponent(name)
            try? data.write(to: url)
            return url
        }
    }

    private static func fill(_ s: NotchState, _ model: AppModel) {
        s.nowPlaying = NowPlayingInfo(source: "Music", title: "Paper Lanterns", artist: "Harbour Nine", album: "Low Tide", isPlaying: true, duration: 214, canSeek: true)
        s.playbackPosition = 61
        s.artwork = cover
        s.telemetry.netName = "Wi-Fi"; s.telemetry.netConnected = true; s.telemetry.netSpeedKBs = 840
        s.todos = [NotchTodoItem(title: "Send the poster to print", reminderID: "1", due: Date()), NotchTodoItem(title: "Buy oat milk", reminderID: "2", due: Date() + 86_400), NotchTodoItem(title: "Call the venue")]
        let day = Calendar.current.startOfDay(for: Date())
        func event(_ id: String, _ title: String, _ hour: Double, _ color: String, _ link: String? = nil) -> NotchCalendarEvent {
            NotchCalendarEvent(id: id, title: title, startDate: day + hour * 3600, endDate: day + (hour + 0.75) * 3600, isAllDay: false, colorHex: color, meetingURL: link.flatMap(URL.init))
        }
        s.events = [event("1", "Design review", 22, "#0a84ff", "https://meet.google.com/example"), event("2", "Dinner with Mia", 23, "#ff9f0a")]
        s.aiSessions = [AISession(id: "a", sessionID: "a", provider: .claude, title: "Fix the checkout test", projectName: "lantern-shop", cwd: nil, fileURL: URL(fileURLWithPath: "/dev/null"), lastUpdated: Date(),
                                  isActive: false, isThinking: false, totalSteps: 12, inputTokens: 18_000, outputTokens: 2_400,
                                  messages: [AISessionMessage(id: "1", role: .user, text: "Why does the checkout test fail on Mondays?", stepSummary: nil, stepCount: 0),
                                             AISessionMessage(id: "2", role: .assistant, text: "The test compared local time with UTC. I fixed the date helper and all 48 tests pass. Shall I open a pull request?", stepSummary: "Edited 2 files, ran tests", stepCount: 5)],
                                  statusLine: "Waiting for you")]
        model.history = ClipboardHistory()
        for text in ["#FF9F0A", "let total = items.reduce(0) { $0 + $1.price }", "14 Lake View Road, Pune 411001", "https://example.com/tour-dates", "Doors open at 7, first song at 8"] {
            model.add(Captured(clip: Clip(text, kind: classifyText(text))))
        }
        if let png = cover.tiffRepresentation.flatMap({ NSBitmapImageRep(data: $0)?.representation(using: .png, properties: [:]) }) {
            model.add(Captured(clip: Clip("", kind: .image, blobExt: "png", hash: sha256Hex(png)), payload: png, thumb: thumbnailPNG(png)))
        }
    }
}
#endif
