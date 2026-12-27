#if JEROX_HARNESS
import AppKit
import SwiftUI

/// Pictures of every Settings page and Studio page, light and dark, from windows parked off the screen.
/// The Keychain and the updater are switched off in test mode (`APIKey`, `JeroxUpdater`).
@MainActor
enum HarnessWindows {
    static func shots(model: AppModel, out: URL) async {
        let sections = ["Behavior", "Standby", "Appearance", "Layout", "Wellness"]
        for look in ["light", "dark"] {
            UserDefaults.standard.set(look, forKey: "theme")
            applyTheme(look)
            for page in ["general", "features", "trackpad", "permissions", "history", "models", "advanced"] {
                SettingsView.harnessPage = page
                await snap(SettingsView(onRetention: {}, onHotkey: {}), 820, page == "models" || page == "advanced" ? 1900 : 860, look, out, "settings-\(page)-\(look)")
            }
            SettingsView.harnessPage = "notch"
            for section in sections {
                SettingsView.harnessSection = section
                await snap(SettingsView(onRetention: {}, onHotkey: {}), 820, 1500, look, out, "settings-notch-\(section.lowercased())-\(look)")
            }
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
        await snap(NotchCommandPaletteView {}, 560, 380, dark, out, "search")
        NotchHarness.page = "notch:"
        await snap(NotchCommandPaletteView {}, 560, 380, dark, out, "search-tabs")
        NotchHarness.page = ""
        await snap(NotchFullscreenPlayerView(state: notch.state, media: notch.media) {}, 1280, 800, dark, out, "player", wait: 1)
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
