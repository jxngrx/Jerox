import AppKit
import SwiftUI
import UniformTypeIdentifiers

@Observable
final class StudioState {
    var category: ToolCategory = .home
    var selectedTool: ToolID = .imageConvert
    var incomingURLs: [URL] = []
    var incomingText: String = ""
    var showCommandPalette = false
    var shelfItems: [URL] = []
}

struct StudioView: View {
    @Bindable var state: StudioState
    var model: AppModel
    @State private var sidebarQuery = ""
    @State private var paletteQuery = ""
    @AppStorage("theme") private var theme = "system"

    var body: some View {
        ZStack {
            StudioAmbientBackground()

            HStack(spacing: 0) {
                sidebar
                    .padding(.vertical, 12)
                    .padding(.leading, 12)

                contentArea
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            if state.showCommandPalette {
                commandPaletteOverlay
            }
        }
        .frame(minWidth: 980, minHeight: 640)
        .preferredColorScheme(resolvedColorScheme(theme))
        .onAppear { applyTheme(theme) }
        .onChange(of: theme) { _, value in applyTheme(value) }
        .onKeyPress(keys: [KeyEquivalent("k")], phases: .down) { press in
            if press.modifiers.contains(.command) {
                withAnimation(.spring(response: 0.22, dampingFraction: 0.82)) {
                    state.showCommandPalette.toggle()
                    paletteQuery = ""
                }
                return .handled
            }
            return .ignored
        }
        .onKeyPress(.escape) {
            if state.showCommandPalette {
                withAnimation(.easeOut(duration: 0.16)) { state.showCommandPalette = false }
                return .handled
            }
            return .ignored
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Brand header
            HStack(spacing: 10) {
                JeroxLogo(size: 32)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Jerox Studio")
                        .font(.system(size: 14, weight: .bold))
                    Text("\(ToolCatalog.all.count) tools")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.top, 26)
            .padding(.bottom, 6)

            // Search / Command Palette trigger
            Button {
                withAnimation(.spring(response: 0.22, dampingFraction: 0.82)) {
                    state.showCommandPalette = true
                    paletteQuery = ""
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").font(.system(size: 11.5)).foregroundStyle(.secondary)
                    Text("Find a tool").font(.system(size: 12)).foregroundStyle(.secondary)
                    Spacer()
                    KeyCap(text: "⌘K")
                }
                .padding(.horizontal, 10).padding(.vertical, 7)
                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.7))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 6)
            .padding(.bottom, 4)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 2) {
                    ForEach(ToolCategory.allCases) { cat in
                        Button {
                            withAnimation(.spring(response: 0.26, dampingFraction: 0.84)) {
                                state.category = cat
                                if let first = ToolCatalog.tools(in: cat).first {
                                    state.selectedTool = first.id
                                }
                            }
                        } label: {
                            HStack(spacing: 10) {
                                CategoryBadge(symbol: cat.symbol, color: cat.color, size: 22)
                                Text(cat.shortTitle)
                                    .font(.system(size: 13, weight: state.category == cat ? .semibold : .medium))
                                Spacer()
                                if cat != .home {
                                    Text("\(ToolCatalog.tools(in: cat).count)")
                                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                                        .foregroundStyle(.tertiary)
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(
                                state.category == cat ? cat.color.opacity(0.16) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(state.category == cat ? cat.color.opacity(0.28) : .clear, lineWidth: 0.7)
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 4)
            }

            Divider().padding(.horizontal, 8)

            // Quick utility row
            VStack(spacing: 6) {
                Picker("", selection: $theme) {
                    Image(systemName: "circle.lefthalf.filled").tag("system")
                    Image(systemName: "sun.max.fill").tag("light")
                    Image(systemName: "moon.fill").tag("dark")
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .help("Appearance: System / Light / Dark")

                HStack(spacing: 6) {
                    Button { AppDelegate.shared?.toggleShelf() } label: {
                        Label("Shelf", systemImage: "tray.and.arrow.down")
                            .font(.system(size: 11, weight: .medium))
                            .frame(maxWidth: .infinity)
                    }.buttonStyle(.bordered).controlSize(.small)
                    Button { AppDelegate.shared?.showSettings(nil) } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: 12))
                    }.buttonStyle(.bordered).controlSize(.small)
                    .help("Settings")
                }
            }
            .padding(.horizontal, 6)
            .padding(.bottom, 6)
        }
        .frame(width: 214)
        .jeroxPanel(radius: 18)
    }

    @ViewBuilder
    private var contentArea: some View {
        switch state.category {
        case .home:
            homeOverview
        case .image:
            ImageStudioView(selectedTool: $state.selectedTool, incomingURLs: $state.incomingURLs)
        case .pdf:
            PDFStudioView(selectedTool: $state.selectedTool, incomingURLs: $state.incomingURLs)
        case .screenQR:
            ScreenQRStudioView(selectedTool: $state.selectedTool, incomingURLs: $state.incomingURLs)
        case .media:
            MediaStudioView(selectedTool: $state.selectedTool, incomingURLs: $state.incomingURLs)
        case .text:
            TextStudioView(selectedTool: $state.selectedTool, incomingText: $state.incomingText)
        case .developer:
            DevStudioView(selectedTool: $state.selectedTool, incomingText: $state.incomingText)
        case .color:
            ColorStudioView(selectedTool: $state.selectedTool)
        case .files:
            FilesStudioView(selectedTool: $state.selectedTool, incomingURLs: $state.incomingURLs, model: model)
        case .resources:
            ResourcesStudioView(selectedTool: $state.selectedTool)
        }
    }

    private var homeOverview: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("What do you want to work on?")
                            .font(.system(size: 22, weight: .semibold))
                        Text("Drop a file to open the right tool, or pick a group.")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        KeepAwakeService.shared.toggle()
                    } label: {
                        Label(
                            KeepAwakeService.shared.isActive ? "Mac stays awake" : "Keep Mac awake",
                            systemImage: "cup.and.saucer.fill"
                        )
                        .font(.system(size: 12, weight: .medium))
                    }
                    .buttonStyle(.bordered)
                    .tint(KeepAwakeService.shared.isActive ? .green : nil)
                }

                // Universal Smart Drop Zone
                StudioDropZone(
                    title: "Drop files here",
                    subtitle: "Images, PDFs, video, audio, text or folders",
                    symbol: "arrow.down.doc.fill",
                    accent: JeroxInk.accent
                ) { urls in
                    let target = ToolCatalog.suggestedCategory(for: urls)
                    state.incomingURLs = urls
                    state.category = target
                    if let first = ToolCatalog.tools(in: target).first {
                        state.selectedTool = first.id
                    }
                }

                // Quick live actions
                HStack(spacing: 10) {
                    quickActionCard("Clipboard", subtitle: hotkey("show", ShortcutDefaults.showCode, ShortcutDefaults.showMods), symbol: "doc.on.clipboard.fill", color: .blue) {
                        AppDelegate.shared?.toggle(anchor: .cursor)
                    }
                    quickActionCard("Read screen", subtitle: hotkey("read", ShortcutDefaults.readCode, ShortcutDefaults.readMods), symbol: "text.viewfinder", color: .cyan) {
                        AppDelegate.shared?.readScreen()
                    }
                    quickActionCard("Dictate", subtitle: hotkey("dictate", ShortcutDefaults.dictateCode, ShortcutDefaults.dictateMods), symbol: "waveform", color: .purple) {
                        AppDelegate.shared?.toggleDictation()
                    }
                    quickActionCard("Pick a color", subtitle: "Anywhere on screen", symbol: "eyedropper.halffull", color: .orange) {
                        ScreenQREngine.pickScreenColor { c in
                            guard let c else { return }
                            let s = c.usingColorSpace(.sRGB) ?? c
                            let hex = colorValues(from: RGBA(r: s.redComponent, g: s.greenComponent, b: s.blueComponent, a: s.alphaComponent)).hex
                            AppDelegate.shared?.publish(hex)
                            AppDelegate.shared?.showToast("Copied \(hex)", isError: false)
                        }
                    }
                }

                // Bento grid of all studios
                Text("All tools")
                    .font(.system(size: 13, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 225), spacing: 14)], spacing: 14) {
                    ForEach(ToolCategory.allCases.filter { $0 != .home }) { cat in
                        Button {
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.84)) {
                                state.category = cat
                                if let first = ToolCatalog.tools(in: cat).first { state.selectedTool = first.id }
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    CategoryBadge(symbol: cat.symbol, color: cat.color, size: 34)
                                    Spacer()
                                    Text("\(ToolCatalog.tools(in: cat).count) tools")
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                }
                                Text(cat.shortTitle)
                                    .font(.system(size: 15, weight: .semibold))
                                Text(cat.subtitle)
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                            }
                            .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
                            .glassCard(radius: 18)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(28)
        }
    }

    /// The shortcut the user has set, not the factory one.
    private func hotkey(_ name: String, _ code: Int, _ mods: Int) -> String {
        let saved = UserDefaults.standard
        return shortcutParts(
            code: saved.object(forKey: "hotkey.\(name).code") as? Int ?? code,
            mods: saved.object(forKey: "hotkey.\(name).mods") as? Int ?? mods
        ).joined()
    }

    private func quickActionCard(_ title: String, subtitle: String, symbol: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                CategoryBadge(symbol: symbol, color: color, size: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 12.5, weight: .semibold))
                    Text(subtitle).font(.system(size: 11)).lineLimit(1).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .glassCard(radius: 14, padded: false)
        }
        .buttonStyle(.plain)
    }

    private var commandPaletteOverlay: some View {
        let matches = ToolCatalog.search(paletteQuery)
        return ZStack {
            Color.black.opacity(0.32)
                .ignoresSafeArea()
                .onTapGesture { state.showCommandPalette = false }
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Search tools, for example pdf or crop", text: $paletteQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 15))
                    KeyCap(text: "Esc")
                }
                .padding(16)
                Divider()
                if matches.isEmpty {
                    Text("No tool matches “\(paletteQuery)”.")
                        .font(.system(size: 13)).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity).padding(.vertical, 28)
                }
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(matches) { tool in
                            Button {
                                state.category = tool.category
                                state.selectedTool = tool.id
                                state.showCommandPalette = false
                            } label: {
                                HStack(spacing: 12) {
                                    CategoryBadge(symbol: tool.symbol, color: tool.category.color, size: 26)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(tool.title).font(.system(size: 13, weight: .semibold))
                                        Text(tool.subtitle).font(.system(size: 11)).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Text(tool.category.shortTitle).font(.caption2).foregroundStyle(.tertiary)
                                }
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }.padding(8)
                }.frame(maxHeight: 340)
            }
            .frame(width: 560)
            .jeroxPanel(radius: 18)
            .shadow(color: .black.opacity(0.35), radius: 30, y: 12)
        }
    }
}

// MARK: - Floating Drop Shelf View

struct DropShelfView: View {
    @Bindable var state: StudioState
    var onClose: () -> Void
    @State private var isTargeted = false

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Image(systemName: "tray.and.arrow.down.fill").foregroundStyle(JeroxInk.accent)
                Text("Shelf").font(.system(size: 13, weight: .semibold))
                Spacer()
                if !state.shelfItems.isEmpty {
                    Button("Clear") { state.shelfItems.removeAll() }.buttonStyle(.plain).font(.caption).foregroundStyle(.secondary)
                }
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }.buttonStyle(.plain)
            }
            if state.shelfItems.isEmpty {
                Text("Drop files here to keep them close while you switch apps.")
                    .font(.caption).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(state.shelfItems, id: \.path) { url in
                            HStack(spacing: 8) {
                                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 22, height: 22)
                                Text(url.lastPathComponent).font(.system(size: 12)).lineLimit(1)
                                Spacer()
                                Button {
                                    state.incomingURLs = [url]
                                    state.category = ToolCatalog.suggestedCategory(for: [url])
                                    AppDelegate.shared?.openStudio()
                                } label: { Image(systemName: "wand.and.stars").font(.system(size: 11)) }
                                .buttonStyle(.plain).help("Open in Jerox Studio")
                                Button {
                                    state.shelfItems.removeAll { $0 == url }
                                } label: { Image(systemName: "xmark").font(.system(size: 10)) }
                                .buttonStyle(.plain).foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 8).padding(.vertical, 5)
                            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
                            .onDrag { NSItemProvider(object: url as NSURL) }
                        }
                    }
                }
                Button("Send All to Studio") {
                    state.incomingURLs = state.shelfItems
                    state.category = ToolCatalog.suggestedCategory(for: state.shelfItems)
                    AppDelegate.shared?.openStudio()
                }.buttonStyle(PrimaryGlassButtonStyle()).controlSize(.small)
            }
        }
        .padding(14)
        .frame(width: 260, height: 260)
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(isTargeted ? JeroxInk.accent : .clear, lineWidth: 2)
        )
        .jeroxPanel(radius: 16)
        .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
            loadDroppedURLs(providers) { urls in
                for u in urls where !state.shelfItems.contains(u) { state.shelfItems.append(u) }
            }
            return true
        }
    }
}
