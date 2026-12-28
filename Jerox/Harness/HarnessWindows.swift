#if JEROX_HARNESS
import AppKit
import SwiftUI

/// Pictures of every Settings page and Studio page, light and dark, from windows parked off the screen.
/// The Keychain and the updater are switched off in test mode (`APIKey`, `JeroxUpdater`).
@MainActor
enum HarnessWindows {
    static func shots(model: AppModel, out: URL, settingsOnly: Bool = false) async {
        for look in ["light", "dark"] {
            UserDefaults.standard.set(look, forKey: "theme")
            applyTheme(look)
            for page in ["general", "mouse", "features", "trackpad", "face", "permissions", "history", "models", "advanced"] {
                SettingsView.harnessPage = page
                await snap(SettingsView(onRetention: {}, onHotkey: {}), 820, page == "models" || page == "advanced" ? 1900 : 860, look, out, "settings-\(page)-\(look)")
            }
            let me = Face(name: "Sam", prints: [[1, 0]], openEyes: 0.3, shutEyes: 0.1, model: FacePrint.model)
            FaceID.shared.harness(faces: [me, Face(name: "Alex", prints: [[0, 1]], openEyes: 0.3, shutEyes: 0.1, model: 0)], password: true)
            FaceLessonView.harnessLesson = { var lesson = FaceLesson(); for _ in 0..<6 { lesson.add(FaceFrame(time: 0, print: [1, 0], eyes: 0.3)) }; return lesson }()
            await snap(FaceIDSettingsView().padding(20), 600, 900, look, out, "face-ready-\(look)")
            await snap(FaceLessonView(), 400, 440, look, out, "face-lesson-\(look)")
            for (name, phase) in [("click", FaceID.Phase.ready), ("look", .looking), ("blink", .blink), ("known", .known("Sam")), ("failed", .failed("Face not known. Click to retry"))] where look == "dark" {
                FaceID.shared.harness(faces: [me], password: true, phase: phase)
                await snap(FaceNotchView(face: .shared, top: 32), 201, 182, look, out, "face-notch-\(name)", wait: 0.4)
            }
            FaceID.shared.harness(faces: [], password: false)
            SettingsView.harnessPage = "notch"
            for section in NotchSettingsView.Section.allCases {
                NotchSettingsView.harnessSection = section
                await snap(SettingsView(onRetention: {}, onHotkey: {}), 820, 1500, look, out, "settings-notch-\(section.rawValue.lowercased())-\(look)")
            }
            if settingsOnly { continue }
            for category in ToolCategory.allCases {
                let state = StudioState()
                state.category = category
                if let first = ToolCatalog.tools(in: category).first { state.selectedTool = first.id }
                await snap(StudioView(state: state, model: model), 1080, 860, look, out, "studio-\(category.rawValue)-\(look)")
            }
            for tool in ToolCatalog.all {
                let state = StudioState()
                state.category = tool.category
                state.selectedTool = tool.id
                await snap(StudioView(state: state, model: model), 1080, 700, look, out, "tools/\(tool.id.rawValue)-\(look)", wait: 0.25)
            }
        }
    }

    /// Nothing downloaded yet; then one feature is downloaded, used, removed and downloaded again without a relaunch.
    static func offers(model: AppModel, out: URL) async {
        let store = PackStore.shared
        for pack in Pack.all where store.isInstalled(pack.id) { store.remove(pack.id) }
        SettingsView.harnessPage = "features"
        await snap(SettingsView(onRetention: {}, onHotkey: {}), 820, 900, "dark", out, "features-none")
        let state = StudioState()
        state.category = .pdf
        state.selectedTool = .pdfMerge
        await snap(StudioView(state: state, model: model), 1080, 700, "dark", out, "pdf-1-offer")
        for step in ["pdf-2-downloaded", "pdf-3-downloaded-again"] {
            store.install("pdf")
            while store.working.contains("pdf") { await NotchHarness.pause(0.1) }
            await snap(StudioView(state: state, model: model), 1080, 700, "dark", out, step)
            store.remove("pdf")
        }
    }

    nonisolated(unsafe) static var menu: NSMenu?

    /// Invented files, made by `scripts/harness.sh extras`.
    static func samples(_ kinds: [String]) -> [URL] {
        let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["JX3_SAMPLES"] ?? "/nowhere")
        return kinds.map { folder.appendingPathComponent("Example.\($0)") }
    }

    /// Windows outside Settings and Studio, and the Studio tools with a file loaded.
    static func extras(notch: NotchWindowController, model: AppModel, out: URL) async {
        let dark = "dark"
        for section in NotchWidgetGalleryView.Section.allCases {
            NotchWidgetGalleryView.harnessSection = section
            await snap(NotchWidgetGalleryView {}, 860, section == .all ? 900 : 620, dark, out, "gallery-\(section.rawValue.lowercased())", wait: 0.8)
        }
        UserDefaults.standard.set(12, forKey: WidgetNumber.waterGoal.key)
        for widget in NookWidget.allCases where widget.hasOptions {
            await snap(NotchWidgetGalleryView {}.options(widget).background(JeroxInk.windowBG).preferredColorScheme(.dark), 340, 170, dark, out, "options-\(widget.rawValue.lowercased())", wait: 0.3)
        }
        await snap(LiveBreakTile(kind: .water, state: notch.state).background(.black), 84, 84, dark, out, "water-goal", wait: 0.4)
        UserDefaults.standard.removeObject(forKey: WidgetNumber.waterGoal.key)
        await snap(NotchCommandPaletteView {}, 560, 380, dark, out, "search")
        NotchHarness.page = "notch:"
        await snap(NotchCommandPaletteView {}, 560, 380, dark, out, "search-tabs")
        NotchHarness.page = ""
        await snap(NotchFullscreenPlayerView(state: notch.state, media: notch.media) {}, 1280, 800, dark, out, "player", wait: 1)
        // The hardest case for the lyrics: a pale cover, on a screen as tall as a display and on a small one.
        let cover = notch.state.artwork
        notch.state.artwork = NSImage(size: NSSize(width: 600, height: 600), flipped: false) { NSColor(red: 0.93, green: 0.84, blue: 0.72, alpha: 1).setFill(); $0.fill(); return true }
        LyricsService.shared.harnessFill(LyricsService.harnessSample)
        for (name, width, height) in [("player-lyrics", 1920.0, 1080.0), ("player-lyrics-small", 1280.0, 720.0)] {
            await snap(NotchFullscreenPlayerView(state: notch.state, media: notch.media) {}, width, height, dark, out, name, wait: 1.5)
        }
        notch.state.nowPlaying.isPlaying = true
        await snap(LockScreenPlayerView(state: notch.state, media: notch.media), 1710, 819, dark, out, "player-lock", wait: 1.5)
        LyricsService.shared.harnessFill([])
        notch.state.artwork = cover
        await snap(HelloView(), 1710, 1107, dark, out, "hello", wait: 3.6)
        await snap(HelloView(), 1710, 1107, dark, out, "hello-half", wait: 1.6)
        let countdowns = CountdownStore.shared
        NotchCountdownsView.harnessDate = true
        await snap(NotchCountdownsView(onFocusTextField: {}).padding(12).background(.black), 600, 184, dark, out, "countdowns-date", wait: 1)
        NotchCountdownsView.harnessDate = false
        UserDefaults.standard.set(37, forKey: "countdownMinutes")
        for name in ["countdowns-empty", "countdowns"] {
            notch.open(tab: .nook)
            await NotchHarness.pause(0.4)
            if name == "countdowns" {
                countdowns.addDuration(title: "Tea", seconds: 240, symbol: "cup.and.saucer.fill", colorHex: 0xFF9F0A)
                countdowns.addDate(title: "Holiday", target: Date() + 400_000, symbol: "airplane", colorHex: 0x64D2FF)
                countdowns.items[1].targetDate = Date() + 95
            }
            notch.open(tab: .countdowns)
            await NotchHarness.pause(1.4)
            if let view = notch.harnessPanel?.contentView { NotchHarness.write(view, to: out.appendingPathComponent(name + ".png")) }
        }
        print("countdown wheel keeps its value:", UserDefaults.standard.integer(forKey: "countdownMinutes") == 37 ? "ok" : "WRONG \(UserDefaults.standard.integer(forKey: "countdownMinutes"))")
        UserDefaults.standard.removeObject(forKey: "countdownMinutes")
        NotchWidgetGalleryController.shared.open(state: notch.state)
        await NotchHarness.pause(0.8)
        NotchWidgetGalleryController.shared.dismiss()
        await NotchHarness.pause(0.3)
        NotchWidgetGalleryView.harnessSection = .wellness
        let before = NSApp.windows.filter(\.isVisible).count
        NotchWidgetGalleryController.shared.open(state: notch.state, customize: .water)
        await NotchHarness.pause(1.5)
        print("options open from the notch:", NSApp.windows.filter(\.isVisible).count == before + 2 ? "ok" : "WRONG \(before) \(NSApp.windows.filter(\.isVisible).map { "\(type(of: $0))" })")
        NotchWidgetGalleryController.shared.dismiss()
        await NotchHarness.pause(0.3)
        print("gallery is gone when closed:", NotchWidgetGalleryController.shared.harnessIsGone ? "ok" : "WRONG")
        var alarm = false
        countdowns.onDone = { _ in alarm = true }
        countdowns.addDuration(title: "Short", seconds: 1, symbol: "timer", colorHex: 0xFF375F)
        await NotchHarness.pause(1.6)
        print("countdown alarm:", alarm ? "ok" : "WRONG")
        countdowns.items = []
        let sessions = notch.state.aiSessions
        notch.state.aiSessions = [AISession(id: "busy", sessionID: "busy", provider: .claude, title: "Example", projectName: "example", cwd: nil, fileURL: URL(fileURLWithPath: "/dev/null"),
                                            lastUpdated: Date(), isActive: true, isThinking: false, totalSteps: 1, inputTokens: 1, outputTokens: 1, messages: [], statusLine: "")]
        countdowns.addDate(title: "Holiday", target: Date() + 400_000, symbol: "airplane", colorHex: 0x64D2FF)
        let far = countdowns.running == nil
        countdowns.addDuration(title: "Tea", seconds: 5000, symbol: "cup.and.saucer.fill", colorHex: 0xFF9F0A)
        notch.collapse()
        await NotchHarness.pause(1)
        if let view = notch.harnessPanel?.contentView { NotchHarness.write(view, to: out.appendingPathComponent("closed-countdown.png"), width: 500, height: 60) }
        var order: [String] = []
        func note() { order.append(String("\(notch.state.closedActivity)".prefix { $0 != "(" })) }
        notch.state.focusRunning = true; note()
        countdowns.items = []; note()
        notch.state.focusRunning = false; note()
        notch.state.nowPlaying.isPlaying = false; note()
        let files = notch.state.shelfItems
        notch.state.shelfItems = []; note()
        print("closed notch order:", far && order.last == "ai" && order.first == "countdown" && order[1] == "focus" && !order.dropLast().contains("ai") ? "ok" : "WRONG", order.joined(separator: " "))
        notch.state.shelfItems = files; notch.state.nowPlaying.isPlaying = true; notch.state.aiSessions = sessions
        notch.collapse()
        await NotchHarness.pause(0.6)
        for page in ["", "Drawer"] {
            NotchHarness.page = page
            await snap(NotchSideAIDockView(state: notch.state, monitor: notch.ai, onDrawerToggle: { _ in }, onFocusInput: {}),
                       page.isEmpty ? 76 : 396, 310, dark, out, page.isEmpty ? "ai-dock" : "ai-dock-open")
        }
        NotchHarness.page = ""
        appDelegate.showStatusMenu()
        try? lines(of: menu).joined(separator: "\n").write(to: out.appendingPathComponent("menu-bar-menu.txt"), atomically: true, encoding: .utf8)

        let loads: [ToolCategory: [String]] = [.image: ["png"], .pdf: ["pdf"], .media: ["mp4"], .files: ["txt"]]
        for look in ["light", "dark"] {
            UserDefaults.standard.set(look, forKey: "theme")
            applyTheme(look)
            for files in [[], samples(["png", "txt"])] {
                let state = StudioState()
                state.shelfItems = files
                await snap(DropShelfView(state: state) {}, 260, 260, look, out, "shelf-\(files.isEmpty ? "empty" : "files")-\(look)")
            }
            let search = StudioState()
            search.showCommandPalette = true
            await snap(StudioView(state: search, model: model), 1080, 700, look, out, "studio-search-\(look)")
            for tool in ToolCatalog.all where loads[tool.category] != nil || tool.id == .devPorts {
                let state = StudioState()
                state.category = tool.category
                state.selectedTool = tool.id
                state.incomingURLs = samples(loads[tool.category] ?? [])
                await snap(StudioView(state: state, model: model), 1080, 1000, look, out, "tools-loaded/\(tool.id.rawValue)-\(look)", wait: 0.6)
            }
        }
    }

    private static func lines(of menu: NSMenu?, indent: String = "") -> [String] {
        (menu?.items ?? []).flatMap { [indent + ($0.isSeparatorItem ? "---" : $0.title)] + lines(of: $0.submenu, indent: indent + "    ") }
    }

    private static func snap(_ view: some View, _ w: CGFloat, _ h: CGFloat, _ look: String, _ out: URL, _ name: String, wait: Double = 0.5) async {
        let window = NSWindow(contentRect: NSRect(x: -9000, y: -9000, width: w, height: h), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: look == "light" ? .aqua : .darkAqua)
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []
        window.contentView = host
        window.orderBack(nil)
        await NotchHarness.pause(wait)
        NotchHarness.write(host, to: out.appendingPathComponent("\(name).png"))
        window.close()
    }
}
#endif
