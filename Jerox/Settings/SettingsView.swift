import AppKit
import AVFoundation
import CoreGraphics
import Foundation
import ServiceManagement
import Speech
import SwiftUI

struct SettingsView: SettingsBlocks {
    private enum Page: String, CaseIterable, Identifiable {
        case general, features, notch, mouse, trackpad, face, permissions, history, models, advanced
        var id: String { rawValue }
        var title: String {
            switch self {
            case .general: "General"
            case .features: "Features"
            case .notch: "Notch"
            case .mouse: "Mouse"
            case .trackpad: "Trackpad"
            case .face: "Face ID"
            case .permissions: "Permissions"
            case .history: "History"
            case .models: "Models"
            case .advanced: "Advanced"
            }
        }
        var symbol: String {
            switch self {
            case .general: "switch.2"
            case .features: "square.and.arrow.down"
            case .notch: "menubar.rectangle"
            case .mouse: "cursorarrow"
            case .trackpad: "hand.point.up.left.fill"
            case .face: "faceid"
            case .permissions: "checkmark.shield.fill"
            case .history: "clock"
            case .models: "cpu"
            case .advanced: "gearshape"
            }
        }
        var color: Color {
            switch self {
            case .general: JeroxInk.cyan
            case .features: JeroxInk.violet
            case .notch: JeroxInk.coral
            case .mouse: JeroxInk.amber
            case .trackpad: JeroxInk.emerald
            case .face: JeroxInk.accent
            case .permissions: JeroxInk.emerald
            case .history: JeroxInk.amber
            case .models: JeroxInk.violet
            case .advanced: JeroxInk.accent
            }
        }
    }

    var onRetention: () -> Void
    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        return "Version \(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
    }
    var onHotkey: () -> Void
    #if JEROX_HARNESS
    static var harnessPage = "general"
    @State private var page: Page? = Page(rawValue: harnessPage)
    #else
    @State private var page: Page? = .general
    #endif
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("micUID") private var micUID = ""
    @AppStorage("speechLocale") private var speechLocale = ""
    @AppStorage("showDictateOverlay") private var showOverlay = true
    @AppStorage(MouseCursorStyle.key) private var mouseCursor = MouseCursorStyle.system.rawValue
    @AppStorage(PointerShape.key) private var pointerShape = ""
    @AppStorage("theme") private var theme = "system"
    @AppStorage("loginItem") private var loginItem = false
    @AppStorage("helloAtStartup") private var hello = true
    @AppStorage("dictateNotes") private var notesJSON = "[]"
    @State private var mics: [(uid: String, name: String)] = []
    @AppStorage("prettyJSON") private var prettyJSON = false
    @AppStorage("historyLimit") private var limit = 200
    @AppStorage("historyDays") private var days = 14
    @AppStorage("hotkey.show.code") private var showCode = ShortcutDefaults.showCode
    @AppStorage("hotkey.show.mods") private var showMods = ShortcutDefaults.showMods
    @AppStorage("hotkey.paste.code") private var pasteCode = ShortcutDefaults.pasteCode
    @AppStorage("hotkey.paste.mods") private var pasteMods = ShortcutDefaults.pasteMods
    @AppStorage("hotkey.plain.code") private var plainCode = ShortcutDefaults.plainCode
    @AppStorage("hotkey.plain.mods") private var plainMods = ShortcutDefaults.plainMods
    @AppStorage("hotkey.pin.code") private var pinCode = ShortcutDefaults.pinCode
    @AppStorage("hotkey.pin.mods") private var pinMods = ShortcutDefaults.pinMods
    @AppStorage("hotkey.rephrase.code") private var rephraseCode = ShortcutDefaults.rephraseCode
    @AppStorage("hotkey.rephrase.mods") private var rephraseMods = ShortcutDefaults.rephraseMods
    @AppStorage("hotkey.dictate.code") private var dictateCode = ShortcutDefaults.dictateCode
    @AppStorage("hotkey.dictate.mods") private var dictateMods = ShortcutDefaults.dictateMods
    @AppStorage("hotkey.read.code") private var readCode = ShortcutDefaults.readCode
    @AppStorage("hotkey.read.mods") private var readMods = ShortcutDefaults.readMods
    @AppStorage("hotkey.studio.code") private var studioCode = ShortcutDefaults.studioCode
    @AppStorage("hotkey.studio.mods") private var studioMods = ShortcutDefaults.studioMods
    @AppStorage("speechEngine") private var speechEngine = SpeechCatalog.apple
    private let modelStore = ModelStore.shared
    @AppStorage("localModel") private var localModel = ""
    @AppStorage("aiProvider") private var providerRaw = AIService.openrouter.rawValue
    @AppStorage(JeroxProxy.enabledKey) private var jeroxProxyEnabled = false
    @AppStorage(JeroxProxy.urlKey) private var jeroxProxyURL = ""
    @State private var proxyQuotaText = ""
    @AppStorage("dictateRephrase") private var dictateRephrase = true
    @AppStorage("dictateRephrasePrompt") private var dictateRephrasePrompt = "friendly"
    @State private var customPrompts = RephrasePromptStore.load()
    @State private var promptName = ""
    @State private var promptInstruction = ""
    @State private var editingPrompt: String?
    @State private var apiKey = ""
    @State private var modelName = ""
    @State private var loadedProvider = ""
    @State private var skipPersist = false
    @State private var keyReady = false
    @State private var permissionsTick = 0
    @State private var hfQuery = ""
    @State private var hfResults: [HFRepo] = []
    @State private var hfFiles: [HFFile] = []
    @State private var hfOpen: String?
    @State private var hfBusy = false
    @State private var hfNote = ""
    @State private var testing = false
    @State private var testOK = false
    @State private var testNote = ""
    private let updater = JeroxUpdater.shared

    var body: some View {
        ZStack {
            StudioAmbientBackground()
            HStack(spacing: 0) {
                VStack(spacing: 5) {
                    mascot
                        .padding(.bottom, 10)
                    ForEach(Page.allCases) { item in
                        let selected = (page == item)
                        Button {
                            withAnimation(.spring(response: 0.24, dampingFraction: 0.84)) {
                                page = item
                            }
                        } label: {
                            HStack(spacing: 10) {
                                CategoryBadge(symbol: item.symbol, color: item.color, size: 22)
                                Text(item.title)
                                    .font(.system(size: 13, weight: selected ? .medium : .regular))
                                    .foregroundStyle(selected ? .white : JeroxInk.textPrimary)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(
                                selected ? JeroxInk.accent : Color.clear,
                                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                    Text(appVersion)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 8)
                        .textSelection(.enabled)
                }
                .padding(.horizontal, 10)
                .padding(.top, 28)
                .padding(.bottom, 12)
                .frame(width: 210)
                .background(JeroxInk.sidebarBG)
                .overlay(alignment: .trailing) { Rectangle().fill(JeroxInk.border).frame(width: 1) }

                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        HStack(spacing: 10) {
                            if let p = page {
                                CategoryBadge(symbol: p.symbol, color: p.color, size: 28)
                            }
                            Text(page?.title ?? "")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(JeroxInk.textPrimary)
                        }
                        .padding(.horizontal, 4)
                        pageBody
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 24)
                    .padding(.bottom, 28)
                    .frame(maxWidth: 620)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .frame(minWidth: 720, minHeight: 480)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .preferredColorScheme(resolvedColorScheme(theme))
        .tint(JeroxInk.accent)
        .onAppear {
            loadProvider()
            applyTheme(theme)
            mics = micDevices().map { ($0.uid, $0.name) }
            loginItem = (SMAppService.mainApp.status == .enabled)
        }
        .onChange(of: theme) { _, value in applyTheme(value) }
        .onChange(of: mouseCursor + pointerShape) { _, _ in MouseCursor.shared.apply() }
        .onChange(of: loginItem) { _, value in
            let current = (SMAppService.mainApp.status == .enabled)
            if current != value { setOpenAtLogin(value) }
        }
        .onChange(of: apiKey) { _, value in
            guard !skipPersist, loadedProvider == providerRaw else { return }
            APIKey.write(providerRaw, value)
        }
        .onChange(of: modelName) { _, value in
            guard !skipPersist, loadedProvider == providerRaw else { return }
            UserDefaults.standard.set(value, forKey: "aiModel.\(providerRaw)")
        }
        .onChange(of: limit) { _, _ in onRetention() }
        .onChange(of: days) { _, _ in onRetention() }
        .onChange(of: hotkeyToken) { _, _ in onHotkey() }
        .onChange(of: page) { _, _ in permissionsTick += 1 }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            permissionsTick += 1
        }
    }

    private var hotkeyToken: String {
        [showCode, showMods, rephraseCode, rephraseMods, dictateCode, dictateMods, readCode, readMods, studioCode, studioMods]
            .map(String.init).joined(separator: ",")
    }

    private var mascot: some View {
        HStack(spacing: 8) {
            JeroxLogo(size: 40)
            VStack(alignment: .leading, spacing: 0) {
                Text("Jerox").font(.system(size: 15, weight: .semibold))
                Text("Settings").font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
    }

    private var dictateNotes: [DictateNote] {
        decodeDictateNotes(Data(notesJSON.utf8))
    }

    /// Hindi's locale handles Hinglish (code-mixed Hindi/English) speech well, so label it
    /// that way and, for a user in India, put it (then English-India) ahead of the rest.
    private var speechLocales: [Locale] {
        let all = SFSpeechRecognizer.supportedLocales().sorted { $0.identifier < $1.identifier }
        guard Locale.current.region?.identifier == "IN" else { return all }
        let priority = ["hi_IN", "en_IN"]
        let first = priority.compactMap { id in all.first { $0.identifier == id } }
        let rest = all.filter { !priority.contains($0.identifier) }
        return first + rest
    }

    private func speechLocaleLabel(_ locale: Locale) -> String {
        if locale.identifier == "hi_IN" { return "Hinglish (Hindi + English)" }
        return locale.localizedString(forIdentifier: locale.identifier) ?? locale.identifier
    }

    @ViewBuilder private var pageBody: some View {
        switch page {
        case .features:
            group("Features", hint: "Get only what you use. A feature works as soon as it is downloaded. Keep awake, clipboard, files, dictation and the notch are built in.") {
                ForEach(Pack.all) { pack in
                    line {
                        HStack(spacing: 12) {
                            CategoryBadge(symbol: pack.symbol, color: pack.color, size: 26)
                            titled(pack.name, detail: packDetail(pack))
                            PackButton(id: pack.id)
                        }
                    }
                }
            }
            .onAppear { PackStore.shared.refreshCatalog() }
        case .trackpad:
            TrackpadSettingsView()
        case .face:
            FaceIDSettingsView()
        case .notch:
            NotchSettingsView()
        case .mouse:
            group("Pointer", hint: "The center of the circle or crosshair is where you click. With them, the text and resize pointers are hidden.") {
                line {
                    HStack(spacing: 10) { ForEach(PointerShape.allCases) { pointerTile($0) } }
                }
            }
            group("Pet", hint: "Follows the pointer. Click for one tap, right-click for both hands, middle-click to jump, or hold to keep tapping.") {
                line { cursorPreview }
                ForEach(MouseCursorStyle.allCases) { style in
                    choice(style.title, detail: style.detail, selected: mouseCursor == style.rawValue) {
                        mouseCursor = style.rawValue
                    }
                }
            }
        case .permissions:
            EmbeddedPermissionsPanel()
            group("What goes online", hint: "No account and no tracking. Only these features use the internet.") {
                row("Synced lyrics") { note("lrclib.net, off until you turn it on") }
                row("Full-screen player cover") { note("itunes.apple.com, song and artist, while it is open") }
                row("Finance") { note("Yahoo Finance, while the tab is open") }
                row("Model search and downloads") { note("huggingface.co, when you search or download") }
                row("Updates and features") { note("github.com, signed downloads only") }
                row("Jerox AI Proxy") { note("The server address you enter, off until you turn it on") }
                row("AI rephrase") { note("The service you pick. Your key stays in Keychain.") }
            }
        case .history:
            group("Transcriptions", hint: "The last 50 dictations. Copy puts one back on the clipboard.") {
                if dictateNotes.isEmpty {
                    line { Text("No transcriptions yet.").foregroundStyle(.secondary) }
                }
                ForEach(dictateNotes) { note in
                    line {
                        HStack(alignment: .center, spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(note.text).lineLimit(2)
                                Text(note.at.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            iconButton("doc.on.doc", help: "Copy") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(note.text, forType: .string)
                            }
                            iconButton("trash", help: "Delete", role: .destructive) {
                                let left = dictateNotes.filter { $0.id != note.id }
                                notesJSON = String(data: encodeDictateNotes(left), encoding: .utf8) ?? "[]"
                            }
                        }
                    }
                }
            }
        case .models:
            group("Speech to text", hint: "Apple Speech shows live text as you talk. A downloaded model runs fully offline and types when you stop.") {
                choice("Apple Speech", detail: "Built in · live text", selected: speechEngine == SpeechCatalog.apple || SpeechCatalog.active == nil) {
                    speechEngine = SpeechCatalog.apple
                }
                ForEach(SpeechCatalog.models) { model in speechModelRow(model) }
            }
            group("Rephrase", hint: "Use an offline model from the list below, or an online service with your own key.") {
                row("Rephrase after dictation") { switchToggle($dictateRephrase) }
                ForEach(AIService.allCases.filter { $0 != .local }, id: \.self) { service in
                    choice(service.title, detail: service == .openrouter ? "Online · free model by default" : "Online · API key", selected: providerRaw == service.rawValue) {
                        selectProvider(service)
                    }
                }
                if providerRaw != AIService.local.rawValue {
                    line { field("API key", text: $apiKey, secure: true) }
                    line { field("Model", text: $modelName, secure: false) }
                }
                line {
                    HStack(spacing: 10) {
                        Button("Test rephrase", action: testRephrase)
                            .controlSize(.small)
                            .disabled(testing)
                        if testing { ProgressView().controlSize(.small) }
                        Text(testNote)
                            .font(.caption)
                            .foregroundStyle(testOK ? JeroxInk.accent : JeroxInk.danger)
                            .lineLimit(3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            group("Jerox AI Proxy", hint: JeroxProxy.consentText) {
                row("Use Jerox AI Proxy") { switchToggle($jeroxProxyEnabled) }
                if jeroxProxyEnabled {
                    line { field("URL", text: $jeroxProxyURL, secure: false) }
                    if !proxyQuotaText.isEmpty {
                        row("Daily usage") {
                            Text(proxyQuotaText)
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            group("More offline models", hint: "Search huggingface.co for GGUF text models. A Q4_K_M file is a good start. It needs about as much free memory as its size.") {
                line {
                    HStack(spacing: 10) {
                        TextField("", text: $hfQuery, prompt: Text("Search models, e.g. gemma, llama, phi").foregroundStyle(.tertiary))
                            .textFieldStyle(.plain)
                            .onSubmit(searchHuggingFace)
                        if hfBusy { ProgressView().controlSize(.small) }
                        Button("Search", action: searchHuggingFace)
                            .controlSize(.small)
                            .disabled(hfBusy || hfQuery.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                if !hfNote.isEmpty { line { Text(hfNote).font(.caption).foregroundStyle(JeroxInk.danger) } }
                ForEach(hfResults) { repo in
                    line {
                        Button { openHuggingFaceRepo(repo) } label: {
                            HStack {
                                Text(repo.id).lineLimit(1)
                                Spacer()
                                Text("\(repo.downloads.formatted(.number.notation(.compactName))) downloads")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Image(systemName: hfOpen == repo.id ? "chevron.up" : "chevron.down")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    if hfOpen == repo.id {
                        ForEach(hfFiles) { file in hfFileRow(file, repo: repo.id) }
                    }
                }
            }
            group("Offline rephrase", hint: "These run on this Mac. After the download they need no key and no internet.") {
                ForEach(modelStore.rephraseModels) { model in speechModelRow(model) }
            }
            group("Rephrase style after dictation") {
                if dictateRephrase {
                    ForEach(rephrasePromptList(custom: customPrompts)) { prompt in
                        line {
                            Button { dictateRephrasePrompt = prompt.id } label: {
                                HStack {
                                    Text(prompt.name)
                                    Spacer()
                                    if dictateRephrasePrompt == prompt.id {
                                        Image(systemName: "checkmark").foregroundStyle(JeroxInk.accent)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } else {
                    line { Text("Turn on Rephrase after dictation to pick a style.").foregroundStyle(.secondary) }
                }
            }
            group("Your prompts", hint: "Your own prompts come after the three built-in ones.") {
                ForEach(customPrompts) { prompt in
                    line {
                        HStack {
                            Text(prompt.name).lineLimit(1)
                            Spacer()
                            iconButton("pencil", help: "Edit") {
                                editingPrompt = prompt.id
                                promptName = prompt.name
                                promptInstruction = prompt.instruction
                            }
                            iconButton("trash", help: "Delete", role: .destructive) {
                                customPrompts.removeAll { $0.id == prompt.id }
                                if editingPrompt == prompt.id {
                                    editingPrompt = nil
                                    promptName = ""
                                    promptInstruction = ""
                                }
                                RephrasePromptStore.save(customPrompts)
                            }
                        }
                    }
                }
                line { field("Name", text: $promptName, secure: false) }
                line {
                    ZStack(alignment: .topLeading) {
                        if promptInstruction.isEmpty {
                            Text("How to rewrite")
                                .foregroundStyle(.tertiary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 10)
                                .allowsHitTesting(false)
                        }
                        TextEditor(text: $promptInstruction)
                            .font(.body)
                            .scrollContentBackground(.hidden)
                            .padding(4)
                    }
                    .frame(height: 72)
                }
                line {
                    Button(editingPrompt == nil ? "Add prompt" : "Save prompt", action: savePrompt)
                        .buttonStyle(.plain)
                        .foregroundStyle(JeroxInk.accent)
                }
            }
        case .advanced:
            group("Updates", hint: "Jerox checks that an update is signed before it installs, then reopens.") {
                if let version = updater.availableVersion {
                    row("Update available (\(version))") {
                        Button("Update now") { updater.checkForUpdates(nil) }
                            .controlSize(.small)
                    }
                }
                row(appVersion) {
                    HStack(spacing: 8) {
                        Button("What's new") { AppDelegate.shared?.showWhatsNew() }
                            .controlSize(.small)
                        Button("Check for updates…") { AppDelegate.shared?.checkForUpdatesAction(nil) }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                    }
                }
                row("Check automatically") {
                    Toggle("", isOn: Binding(
                        get: { updater.controller.updater.automaticallyChecksForUpdates },
                        set: { updater.controller.updater.automaticallyChecksForUpdates = $0 }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                }
                if !updater.note.isEmpty {
                    line { Text(updater.note).foregroundStyle(JeroxInk.danger) }
                }
            }
            group("Clipboard", hint: "Pins stay until you unpin them.") {
                row("JSON pretty-print") { switchToggle($prettyJSON) }
                row("Items to keep") { stepper($limit, in: 1...5000) }
                row("Days to keep") { stepper($days, in: 1...3650) }
            }
            group("Backup", hint: "Save or restore notch, theme and trackpad settings as one file.") {
                row("Settings backup") {
                    HStack(spacing: 8) {
                        Button("Export…") { NotchBackup.exportSettings() }.controlSize(.small)
                        Button("Import…") { NotchBackup.importSettings() }.controlSize(.small)
                    }
                }
            }
            group("Shortcuts", hint: "Click a shortcut, then press the new keys. Esc cancels.") {
                line { ShortcutRecorder(title: "Open Studio", requiresModifier: true, code: $studioCode, mods: $studioMods) }
                line { ShortcutRecorder(title: "Show Jerox", requiresModifier: true, code: $showCode, mods: $showMods) }
                line { ShortcutRecorder(title: "Paste", code: $pasteCode, mods: $pasteMods) }
                line { ShortcutRecorder(title: "Paste plain", code: $plainCode, mods: $plainMods) }
                line { ShortcutRecorder(title: "Pin", code: $pinCode, mods: $pinMods) }
                line { ShortcutRecorder(title: "Rephrase", requiresModifier: true, code: $rephraseCode, mods: $rephraseMods) }
                line { ShortcutRecorder(title: "Dictate", requiresModifier: true, code: $dictateCode, mods: $dictateMods) }
                line { ShortcutRecorder(title: "Read screen", requiresModifier: true, code: $readCode, mods: $readMods) }
            }
            #if DEBUG
            group("Developer", hint: "Debug builds only. Not shipped.") {
                row("__dev__ Onboarding") {
                    Button("Open") { AppDelegate.shared?.showOnboarding() }
                        .controlSize(.small)
                }
            }
            #endif
        default:
            group("App") {
                row("Open at login") { switchToggle($loginItem) }
                row("Say hello at startup") { switchToggle($hello) }
                row("Appearance") {
                    Picker("", selection: $theme) {
                        Text("System").tag("system")
                        Text("Light").tag("light")
                        Text("Dark").tag("dark")
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 210)
                }
            }
            group("Dictation") {
                line { ShortcutRecorder(title: "Shortcut", requiresModifier: true, code: $dictateCode, mods: $dictateMods) }
                row("Show the dictation bar") { switchToggle($showOverlay) }
                row("Microphone") {
                    Picker("", selection: $micUID) {
                        Text("System default").tag("")
                        ForEach(mics, id: \.uid) { mic in
                            Text(mic.name).tag(mic.uid)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                row("Language") {
                    Picker("", selection: $speechLocale) {
                        Text("System").tag("")
                        ForEach(speechLocales, id: \.identifier) { locale in
                            Text(speechLocaleLabel(locale)).tag(locale.identifier)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
            }
        }
    }

    private func permissionRow(_ title: String, detail: String, granted: Bool, request: @escaping () -> Void) -> some View {
        line {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if granted {
                    Label("Allowed", systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.green)
                } else {
                    Button("Allow…", action: request)
                    .controlSize(.small)
                }
            }
        }
    }

    private func pointerTile(_ shape: PointerShape) -> some View {
        let selected = PointerShape.chosen(pointerShape, pet: mouseCursor) == shape
        let frame = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return Button { pointerShape = shape.rawValue } label: {
            VStack(spacing: 8) {
                if shape == .normal {
                    Image(systemName: "cursorarrow").font(.system(size: 30)).frame(width: 48, height: 48)
                } else {
                    Canvas { context, size in
                        context.withCGContext { ctx in
                            ctx.scaleBy(x: 2, y: 2)
                            CompanionArt.drawPointer(shape, in: ctx, at: CGPoint(x: size.width / 4, y: size.height / 4))
                        }
                    }
                    .frame(width: 48, height: 48)
                }
                Text(shape.title).font(.system(size: 12, weight: .medium))
            }
            .frame(maxWidth: .infinity).padding(.vertical, 10)
            .background(.quaternary.opacity(0.5), in: frame)
            .overlay(frame.strokeBorder(selected ? JeroxInk.accent : .clear, lineWidth: 2))
            .contentShape(frame)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// Every companion on a turntable; the ones not in use are dimmed.
    private var cursorPreview: some View {
        let cast = MouseCursorStyle.allCases.filter { $0.companion != nil }
        return TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { timeline in
            HStack(spacing: 0) {
                ForEach(cast) { style in
                    Canvas { context, size in
                        guard let companion = style.companion else { return }
                        context.withCGContext { ctx in
                            // CompanionArt draws with y up.
                            ctx.translateBy(x: size.width / 2, y: size.height * 0.76)
                            ctx.scaleBy(x: 1.3, y: -1.3)
                            var frame = CompanionFrame(pose: companion.stand)
                            if !reduceMotion {
                                frame.time = timeline.date.timeIntervalSinceReferenceDate
                                frame.yaw = frame.time * 0.9
                            }
                            CompanionArt.draw(companion, frame, in: ctx, ground: .zero)
                        }
                    }
                    .opacity(mouseCursor == style.rawValue || mouseCursor == MouseCursorStyle.system.rawValue ? 1 : 0.4)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 130)
        .accessibilityLabel("Cursor companions preview")
    }

    private func packDetail(_ pack: Pack) -> Text {
        if let error = PackStore.shared.errors[pack.id] { return Text(error).foregroundStyle(JeroxInk.danger) }
        let relaunch = PackStore.shared.needsRelaunch.contains(pack.id)
        return Text(relaunch ? "Updated. The new version starts the next time Jerox opens." : pack.detail).foregroundStyle(.secondary)
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.caption).foregroundStyle(.secondary)
    }

    private func iconButton(_ symbol: String, help: String, role: ButtonRole? = nil, action: @escaping () -> Void) -> some View {
        Button(role: role, action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .medium))
                .frame(width: 26, height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(IconButtonStyle(destructive: role == .destructive))
        .help(help)
    }

    /// A selectable row: title and detail leading, radio trailing.
    private func choice(_ title: String, detail: String, selected: Bool, action: @escaping () -> Void) -> some View {
        line {
            Button(action: action) {
                HStack(spacing: 12) {
                    titled(title, detail: Text(detail).foregroundStyle(.secondary))
                    radio(selected)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func titled(_ title: String, badge: Bool = false, detail: Text) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(title)
                if badge {
                    Text("Recommended")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(JeroxInk.accent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(JeroxInk.accent.opacity(0.14), in: Capsule())
                }
            }
            detail.font(.caption)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func radio(_ on: Bool) -> some View {
        Image(systemName: on ? "checkmark.circle.fill" : "circle")
            .font(.system(size: 15))
            .foregroundStyle(on ? AnyShapeStyle(JeroxInk.accent) : AnyShapeStyle(.tertiary))
            .frame(width: 26)
    }

    private func isChosen(_ model: SpeechModel) -> Bool {
        model.rephrase ? providerRaw == AIService.local.rawValue && localModel == model.id : speechEngine == model.id
    }

    private func choose(_ model: SpeechModel) {
        guard model.rephrase else {
            speechEngine = model.id
            return
        }
        localModel = model.id
        providerRaw = AIService.local.rawValue
    }

    private func speechModelRow(_ model: SpeechModel) -> some View {
        let phase = modelStore.phase(model)
        let size = ByteCountFormatter.string(fromByteCount: model.bytes, countStyle: .file)
        var caption = Text("\(model.detail) · \(size)").foregroundStyle(.secondary)
        if case .failed(let message) = phase { caption = Text(message).foregroundStyle(JeroxInk.danger) }
        if case .downloading = phase, let live = modelStore.status[model.id] { caption = Text(live).foregroundStyle(.secondary) }
        let tooBig = model.rephrase && Double(model.bytes) > Double(ProcessInfo.processInfo.physicalMemory) * 0.6
        if tooBig, phase == .idle { caption = Text("Too big for this Mac's memory").foregroundStyle(JeroxInk.danger) }
        return line {
            HStack(spacing: 12) {
                titled(model.name, badge: model.recommended, detail: caption)
                    .contentShape(Rectangle())
                    .onTapGesture { if phase == .ready { choose(model) } }
                switch phase {
                case .idle, .failed:
                    Button { modelStore.download(model) } label: {
                        Label(phase == .idle ? "Download" : "Retry", systemImage: "arrow.down.circle")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(JeroxInk.accent)
                    .disabled(tooBig)
                    if model.custom { iconButton("xmark", help: "Remove from the list") { modelStore.delete(model) } }
                case .downloading(let done):
                    ProgressView(value: done).frame(width: 80)
                    Text("\(Int(done * 100))%")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 32, alignment: .trailing)
                    iconButton("xmark", help: "Cancel") { modelStore.cancel(model) }
                case .verifying:
                    ProgressView().controlSize(.small)
                    Text("Verifying").font(.caption).foregroundStyle(.secondary)
                case .ready:
                    iconButton("trash", help: "Delete", role: .destructive) { modelStore.delete(model) }
                    Button { choose(model) } label: { radio(isChosen(model)) }
                        .buttonStyle(.plain)
                }
            }
        }
    }

    private func stepper(_ value: Binding<Int>, in range: ClosedRange<Int>) -> some View {
        HStack(spacing: 8) {
            Text("\(value.wrappedValue)").monospacedDigit().foregroundStyle(.secondary)
            Stepper("", value: value, in: range).labelsHidden()
        }
    }

    private func field(_ title: String, text: Binding<String>, secure: Bool) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .frame(width: 64, alignment: .leading)
                .foregroundStyle(.secondary)
            Group {
                if secure {
                    SecureField("", text: text, prompt: Text(title).foregroundStyle(.tertiary))
                } else {
                    TextField("", text: text, prompt: Text(title).foregroundStyle(.tertiary))
                }
            }
            .textFieldStyle(.plain)
            .foregroundStyle(.primary)
            .tint(JeroxInk.accent)
        }
    }

    private func setOpenAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            loginItem = false
        }
    }

    private func searchHuggingFace() {
        let query = hfQuery.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty, !hfBusy else { return }
        hfBusy = true
        hfNote = ""
        hfOpen = nil
        Task { @MainActor in
            do {
                hfResults = try await HuggingFace.search(query)
                if hfResults.isEmpty { hfNote = "No GGUF text models found for that search." }
            } catch {
                hfResults = []
                hfNote = error.localizedDescription
            }
            hfBusy = false
        }
    }

    private func openHuggingFaceRepo(_ repo: HFRepo) {
        if hfOpen == repo.id {
            hfOpen = nil
            return
        }
        hfOpen = repo.id
        hfFiles = []
        hfNote = ""
        hfBusy = true
        Task { @MainActor in
            do {
                let files = try await HuggingFace.files(repo: repo.id)
                guard hfOpen == repo.id else { return }
                hfFiles = files
                if files.isEmpty { hfNote = "This repo has no single-file GGUF models." }
            } catch {
                hfNote = error.localizedDescription
            }
            hfBusy = false
        }
    }

    private func hfFileRow(_ file: HFFile, repo: String) -> some View {
        let size = ByteCountFormatter.string(fromByteCount: file.bytes, countStyle: .file)
        let tooBig = Double(file.bytes) > Double(ProcessInfo.processInfo.physicalMemory) * 0.6
        let added = modelStore.rephraseModels.contains { $0.id == file.name }
        return line {
            HStack(spacing: 12) {
                Text(file.name).font(.system(size: 12)).lineLimit(1).truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(tooBig ? "\(size) · too big" : size)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(tooBig ? JeroxInk.danger : .secondary)
                if added {
                    Text("Added").font(.caption).foregroundStyle(.secondary)
                } else {
                    Button { modelStore.addAndDownload(file, repo: repo) } label: {
                        Label("Download", systemImage: "arrow.down.circle").font(.system(size: 12, weight: .medium))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(JeroxInk.accent)
                    .disabled(tooBig)
                }
            }
            .padding(.leading, 12)
        }
    }

    private func testRephrase() {
        testing = true
        testNote = ""
        Task { @MainActor in
            do {
                _ = try await requestAI(instruction: "Repeat the text exactly.", text: "Hello")
                testOK = true
                testNote = "Rephrase works."
            } catch {
                testOK = false
                testNote = error.localizedDescription
            }
            testing = false
            proxyQuotaText = JeroxProxy.loadTodayQuota()?.statusText ?? ""
        }
    }

    private func loadProvider() {
        skipPersist = true
        keyReady = false
        loadedProvider = providerRaw
        apiKey = APIKey.read(providerRaw)
        modelName = savedAIModel(service: providerRaw)
        proxyQuotaText = JeroxProxy.loadTodayQuota()?.statusText ?? ""
        keyReady = true
        DispatchQueue.main.async { skipPersist = false }
    }

    private func selectProvider(_ service: AIService) {
        skipPersist = true
        providerRaw = service.rawValue
        loadedProvider = service.rawValue
        apiKey = APIKey.read(service.rawValue)
        modelName = savedAIModel(service: service.rawValue)
        DispatchQueue.main.async { skipPersist = false }
    }

    private func savePrompt() {
        let name = promptName.trimmingCharacters(in: .whitespacesAndNewlines)
        let instruction = promptInstruction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !instruction.isEmpty else { return }
        if let editingPrompt, let index = customPrompts.firstIndex(where: { $0.id == editingPrompt }) {
            customPrompts[index].name = name
            customPrompts[index].instruction = instruction
        } else {
            customPrompts.append(RephrasePrompt(id: UUID().uuidString, name: name, instruction: instruction))
        }
        RephrasePromptStore.save(customPrompts)
        promptName = ""
        promptInstruction = ""
        editingPrompt = nil
    }
}
