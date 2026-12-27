import AppKit
import AVFoundation
import CoreGraphics
import Foundation
import ServiceManagement
import Speech
import SwiftUI

struct SettingsView: View {
    private enum Page: String, CaseIterable, Identifiable {
        case general, features, notch, mouse, trackpad, permissions, history, models, advanced
        var id: String { rawValue }
        var title: String {
            switch self {
            case .general: "General"
            case .features: "Features"
            case .notch: "Notch"
            case .mouse: "Mouse"
            case .trackpad: "Trackpad"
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
    static var harnessPage = "general", harnessSection = "Behavior"
    @State private var page: Page? = Page(rawValue: harnessPage)
    @State private var notchSubTab = NotchSettingsSubTab(rawValue: harnessSection) ?? .behavior
    #else
    @State private var page: Page? = .general
    @State private var notchSubTab: NotchSettingsSubTab = .behavior
    #endif
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("micUID") private var micUID = ""
    @AppStorage("speechLocale") private var speechLocale = ""
    @AppStorage("showDictateOverlay") private var showOverlay = true
    @AppStorage("notchEnabled") private var notchEnabled = true
    @AppStorage("notchAutoDrag") private var notchAutoDrag = true
    @AppStorage("notchBatteryPeek") private var notchBatteryPeek = true
    @AppStorage("notchHUD") private var notchHUD = true
    @AppStorage("notchSurfaceStyle") private var notchSurfaceStyle = NotchSurfaceStyle.solid.rawValue
    @AppStorage("notchHUDStyle") private var notchHUDStyle = NotchHUDStyle.minimalPill.rawValue
    @AppStorage("notchStandbyMode") private var notchStandbyMode = NotchStandbyMode.minimal.rawValue
    @AppStorage("notchAmbientGlow") private var notchAmbientGlow = true
    @AppStorage("notchAnimationStyle") private var notchAnimationStyle = NotchAnimationStyle.fluid.rawValue
    @AppStorage("notchAnimationSpeed") private var notchAnimationSpeed = 1.0
    @AppStorage("notchSilhouette") private var notchSilhouette = "notch"
    @AppStorage("notchClosedShowEars") private var notchClosedShowEars = true
    @AppStorage("notchClosedEarSize") private var notchClosedEarSize = 6.0
    @AppStorage("notchExpandedShowEars") private var notchExpandedShowEars = true
    @AppStorage("notchClosedBottomRadius") private var notchClosedBottomRadius = 10.0
    @AppStorage("notchLyricsEnabled") private var notchLyricsEnabled = false
    @AppStorage("notchShakePocket") private var notchShakePocket = false
    @State private var demoState: Int = 0
    @AppStorage("notchTrackPeek") private var notchTrackPeek = true
    @AppStorage("notchAIAlerts") private var notchAIAlerts = true
    @AppStorage("notchAIDockMode") private var notchAIDockMode = AISessionsDockMode.notch.rawValue
    @AppStorage("notchBrightnessHUD") private var notchBrightnessHUD = true
    @AppStorage("notchUnlockPeek") private var notchUnlockPeek = true
    @AppStorage("notchSwipeGestures") private var notchSwipeGestures = true
    @AppStorage("notchHaptics") private var notchHaptics = true
    @AppStorage("nookShowMedia") private var nookShowMedia = true
    @AppStorage("nookShowStats") private var nookShowStats = true
    @AppStorage("nookShowFocus") private var nookShowFocus = true
    @AppStorage("nookShowTodos") private var nookShowTodos = false
    @AppStorage("nookAutoDeleteDoneTodos") private var nookAutoDeleteDoneTodos = true
    @AppStorage("notchWaterReminder") private var notchWaterReminder = true
    @AppStorage("notchWaterIntervalMinutes") private var notchWaterIntervalMinutes = 30.0
    @AppStorage("notchEyeBreak") private var notchEyeBreak = true
    @AppStorage("notchPostureReminder") private var notchPostureReminder = true
    @AppStorage("notchFollowCursorScreen") private var notchFollowCursorScreen = false
    @AppStorage("notchFocusSyncKeepAwake") private var notchFocusSyncKeepAwake = true
    @AppStorage("notchMenuBarHider") private var notchMenuBarHider = false
    @AppStorage("notchSizePreset") private var notchSizePreset = NotchSizePreset.auto.rawValue
    @AppStorage("notchWidthAdjust") private var notchWidthAdjust = 0.0
    @AppStorage("notchHeightAdjust") private var notchHeightAdjust = 0.0
    @AppStorage("notchOffsetX") private var notchOffsetX = 0.0
    @AppStorage("notchOffsetY") private var notchOffsetY = 0.0
    @AppStorage("notchExpandedWidth") private var notchExpandedWidth = 780.0
    @AppStorage("notchExpandedHeight") private var notchExpandedHeight = 218.0
    @AppStorage("notchTopRadius") private var notchTopRadius = 18.0
    @AppStorage("notchBottomRadius") private var notchBottomRadius = 28.0
    @AppStorage("notchTheme") private var notchTheme = NotchThemePreset.obsidian.rawValue
    @AppStorage("notchBGOpacity") private var notchBGOpacity = 0.96
    @State private var notchCustomColor: Color = NotchPreferences.customBGColor()
    @AppStorage(MouseCursorStyle.key) private var mouseCursor = MouseCursorStyle.system.rawValue
    @AppStorage("theme") private var theme = "system"
    @AppStorage("loginItem") private var loginItem = false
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
        .onChange(of: mouseCursor) { _, _ in MouseCursor.shared.apply() }
        .onChange(of: notchEnabled) { _, on in
            if on, let del = AppDelegate.shared { del.notch.start(model: del.model) }
            else { AppDelegate.shared?.notch.stop() }
        }
        .onChange(of: notchRefreshToken) { _, _ in
            AppDelegate.shared?.notch.refreshGeometryAndTheme()
        }
        .onChange(of: notchMenuBarHider) { _, on in
            NotchMenuBarHider.shared.setEnabled(on)
        }
        .onChange(of: notchCustomColor) { _, val in
            NotchPreferences.saveCustomBGColor(val)
            notchTheme = NotchThemePreset.custom.rawValue
            AppDelegate.shared?.notch.refreshGeometryAndTheme()
        }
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

    private var notchRefreshToken: String {
        "\(notchSizePreset)|\(notchWidthAdjust)|\(notchHeightAdjust)|\(notchOffsetX)|\(notchOffsetY)|\(notchExpandedWidth)|\(notchExpandedHeight)|\(notchTopRadius)|\(notchBottomRadius)|\(notchSilhouette)|\(notchClosedShowEars)|\(notchClosedEarSize)|\(notchExpandedShowEars)|\(notchClosedBottomRadius)|\(notchTheme)|\(notchBGOpacity)|\(notchSurfaceStyle)|\(notchHUDStyle)|\(notchStandbyMode)|\(notchAmbientGlow)|\(notchAIDockMode)|\(nookShowMedia)|\(nookShowStats)|\(nookShowFocus)|\(nookShowTodos)|\(nookAutoDeleteDoneTodos)|\(notchWaterReminder)|\(Int(notchWaterIntervalMinutes))|\(notchEyeBreak)|\(notchPostureReminder)|\(notchFollowCursorScreen)|\(notchFocusSyncKeepAwake)"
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
        case .notch:
            notchLiveDemoCard
            Picker("", selection: $notchSubTab) {
                ForEach(NotchSettingsSubTab.allCases) { tab in
                    Text(tab.title).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            notchSubTabBody
        case .mouse:
            group("Cursor", hint: "Replaces the pointer everywhere on your Mac. The center of the dot is where you click. Click for one tap, right-click for both hands, middle-click to jump, or hold to keep tapping. Text and resize pointers are hidden while a custom cursor is on.") {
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

    private func group<Content: View>(_ title: String, hint: String? = nil, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 4)
            if let hint {
                Text(hint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }
            Color.clear.frame(height: 4)
            VStack(spacing: 0) { content() }
                .padding(.bottom, -1)
                .padding(.top, 2)
                .glassCard(radius: 12, padded: false)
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

    /// Label leading, control trailing: every settings row shares this grid.
    private func row<Control: View>(_ title: String, @ViewBuilder control: () -> Control) -> some View {
        line {
            HStack(spacing: 12) {
                Text(title).frame(maxWidth: .infinity, alignment: .leading)
                control()
            }
        }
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

    private func moduleSwitch(_ id: String) -> Binding<Bool> {
        Binding { NotchModuleRegistry.isEnabled(id) } set: { on in
            NotchModuleRegistry.setEnabled(id, on)
            AppDelegate.shared?.notch.state.themeVersion += 1
        }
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

    private func notchSlider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, format: (Double) -> String) -> some View {
        row(title) {
            HStack(spacing: 8) {
                Slider(value: value, in: range).frame(width: 150)
                Text(format(value.wrappedValue))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 52, alignment: .trailing)
            }
        }
    }

    private func switchToggle(_ isOn: Binding<Bool>) -> some View {
        Toggle("", isOn: isOn).labelsHidden().toggleStyle(.switch).controlSize(.mini)
    }

    private func stepper(_ value: Binding<Int>, in range: ClosedRange<Int>) -> some View {
        HStack(spacing: 8) {
            Text("\(value.wrappedValue)").monospacedDigit().foregroundStyle(.secondary)
            Stepper("", value: value, in: range).labelsHidden()
        }
    }

    private func line<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .overlay(alignment: .bottom) {
                Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 1).padding(.horizontal, 14)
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

    // MARK: - Live Animated Notch Demo + Classified Sub-Tabs

    private enum NotchSettingsSubTab: String, CaseIterable, Identifiable {
        case behavior = "Behavior"
        case standby = "Standby"
        case appearance = "Appearance"
        case layout = "Layout"
        case wellness = "Wellness"
        var id: String { rawValue }
        var title: String {
            switch self {
            case .standby: "Content"
            case .wellness: "Reminders"
            default: rawValue
            }
        }
    }

    private var notchLiveDemoCard: some View {
        let preset = NotchThemePreset(rawValue: notchTheme) ?? .obsidian
        let isOpen = demoState == 2
        let isPeek = demoState == 1
        let pillW: CGFloat = isOpen ? 360 : (isPeek ? 236 : 164)
        let pillH: CGFloat = isOpen ? 76 : (isPeek ? 36 : 26)
        // A drawing with sample text, so the settings below can be judged without opening the notch.
        return VStack(spacing: 12) {
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.08, green: 0.11, blue: 0.18), Color(red: 0.04, green: 0.05, blue: 0.08)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(height: 112)
                VStack(spacing: 0) {
                    RoundedRectangle(cornerRadius: isOpen ? 18 : 13, style: .continuous)
                        .fill(preset.baseColor.opacity(notchBGOpacity))
                        .frame(width: pillW, height: pillH)
                        .overlay(
                            RoundedRectangle(cornerRadius: isOpen ? 18 : 13, style: .continuous)
                                .strokeBorder(
                                    notchAmbientGlow ? Color.cyan.opacity(0.65) : Color.white.opacity(0.14),
                                    lineWidth: notchAmbientGlow ? 1.5 : 0.8
                                )
                        )
                        .shadow(color: notchAmbientGlow ? Color.cyan.opacity(0.32) : .clear, radius: 10, y: 2)
                        .overlay {
                            if isOpen {
                                HStack(spacing: 14) {
                                    RoundedRectangle(cornerRadius: 6).fill(Color.cyan.opacity(0.25)).frame(width: 44, height: 44)
                                        .overlay(Image(systemName: "waveform").foregroundStyle(.cyan))
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text("Preview").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                                        Text("\(preset.rawValue) · \(notchSurfaceStyle)").font(.system(size: 10)).foregroundStyle(.white.opacity(0.7))
                                    }
                                    Spacer()
                                }
                                .padding(.horizontal, 14)
                            } else if isPeek {
                                HStack {
                                    Image(systemName: "bolt.fill").foregroundStyle(.green).font(.system(size: 10))
                                    Spacer()
                                    Text("Charging").font(.system(size: 10, weight: .semibold)).foregroundStyle(.white)
                                }.padding(.horizontal, 12)
                            } else {
                                HStack {
                                    Circle().fill(Color.cyan).frame(width: 5, height: 5)
                                    Spacer()
                                    Text(notchStandbyMode == NotchStandbyMode.minimal.rawValue ? "Closed" : notchStandbyMode)
                                        .font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                                }.padding(.horizontal, 12)
                            }
                        }
                        .padding(.top, 0)
                        .animation(MotionTokens.open, value: demoState)
                        .animation(.easeOut(duration: 0.2), value: notchAmbientGlow)
                }
            }
            .clipped()

            HStack(spacing: 8) {
                Picker("", selection: $demoState) {
                    Text("Closed").tag(0)
                    Text("Peek").tag(1)
                    Text("Open").tag(2)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 240)
                Spacer()
                Button("Open the notch") { AppDelegate.shared?.notch.open() }.controlSize(.small)
            }
        }
        .padding(12)
        .glassCard(radius: 12, padded: false)
    }

    @ViewBuilder
    private var notchSubTabBody: some View {
        switch notchSubTab {
        case .behavior:
            group("Notch") {
                row("Use the notch") { switchToggle($notchEnabled) }
                row("Follow the pointer to other screens") { switchToggle($notchFollowCursorScreen) }
                row("Swipe between tabs") { switchToggle($notchSwipeGestures) }
                row("Trackpad feedback") { switchToggle($notchHaptics) }
                row("Open the tray when you drag a file") { switchToggle($notchAutoDrag) }
                row("Open the tray when you shake a dragged file") { switchToggle($notchShakePocket) }
                row("Hide other menu bar icons") { switchToggle($notchMenuBarHider) }
            }
            group("Tabs", hint: "Tabs you switch off stay available from the menu bar and the command palette.") {
                ForEach(NotchModuleRegistry.all.filter { $0.id != "jerox" && ($0.id != "finance" || PackStore.shared.isInstalled("finance")) }) { module in
                    row(module.displayName) { switchToggle(moduleSwitch(module.id)) }
                }
            }
            group("Show a short message for") {
                row("Charging") { switchToggle($notchBatteryPeek) }
                row("Track changes") { switchToggle($notchTrackPeek) }
                row("Volume") { switchToggle($notchHUD) }
                row("Brightness") { switchToggle($notchBrightnessHUD) }
                row("Unlocking the Mac") { switchToggle($notchUnlockPeek) }
                row("AI sessions") { switchToggle($notchAIAlerts) }
            }
            group("Music and AI") {
                row("Synced lyrics from lrclib.net") { switchToggle($notchLyricsEnabled) }
                row("Show AI sessions") {
                    Picker("", selection: $notchAIDockMode) {
                        Text("In the notch").tag(AISessionsDockMode.notch.rawValue)
                        Text("At the screen edge").tag(AISessionsDockMode.sideEdge.rawValue)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 250)
                }
            }
        case .standby:
            group("When closed", hint: "What stays visible beside the camera.") {
                row("Show") {
                    Picker("", selection: $notchStandbyMode) {
                        ForEach(NotchStandbyMode.allCases) { m in Text(m.rawValue).tag(m.rawValue) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
            }
            group("On the Jerox tab") {
                row("Media") { switchToggle($nookShowMedia) }
                row("Processor and battery") { switchToggle($nookShowStats) }
                row("Focus timer") { switchToggle($nookShowFocus) }
                row("To-dos") { switchToggle($nookShowTodos) }
                row("Remove to-dos when done") { switchToggle($nookAutoDeleteDoneTodos) }
            }
        case .appearance:
            group("Look") {
                row("Glow around the edge") { switchToggle($notchAmbientGlow) }
                row("Surface") {
                    Picker("", selection: $notchSurfaceStyle) {
                        ForEach(NotchSurfaceStyle.allCases) { s in Text(s.rawValue).tag(s.rawValue) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
                row("Volume and brightness style") {
                    Picker("", selection: $notchHUDStyle) {
                        ForEach(NotchHUDStyle.allCases) { s in Text(s.rawValue).tag(s.rawValue) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                row("Theme") {
                    Picker("", selection: $notchTheme) {
                        ForEach(NotchThemePreset.allCases) { t in Text(t.rawValue).tag(t.rawValue) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                row("Custom color") {
                    ColorPicker("", selection: $notchCustomColor, supportsOpacity: false).labelsHidden()
                }
                notchSlider("Opacity", value: $notchBGOpacity, range: 0.65...1.0, format: { "\(Int($0 * 100))%" })
            }
            group("Motion", hint: "Softer when Reduce Motion or Low Power Mode is on.") {
                row("Style") {
                    Picker("", selection: $notchAnimationStyle) {
                        ForEach(NotchAnimationStyle.allCases) { s in Text(s.rawValue).tag(s.rawValue) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 240)
                }
                notchSlider("Speed", value: $notchAnimationSpeed, range: 0.5...1.5, format: { String(format: "%.1fx", $0) })
            }
            group("Shape", hint: notchSilhouette == "island" ? "The island floats, so it has no top corners to curve." : nil) {
                row("Style") {
                    Picker("", selection: $notchSilhouette) {
                        Text("Notch").tag("notch")
                        Text("Island").tag("island")
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 210)
                }
                row("Curved top corners when closed") {
                    switchToggle($notchClosedShowEars).disabled(notchSilhouette == "island")
                }
                notchSlider("Corner size when closed", value: $notchClosedEarSize, range: 0...14, format: { "\(Int($0)) pt" })
                    .disabled(notchSilhouette == "island" || !notchClosedShowEars)
                    .opacity(notchSilhouette == "island" || !notchClosedShowEars ? 0.5 : 1)
                row("Corner presets") {
                    HStack(spacing: 6) {
                        ForEach([("Subtle", 4.0), ("Classic", 6.0), ("Bold", 10.0)], id: \.0) { label, val in
                            Button(label) {
                                notchClosedShowEars = true
                                notchClosedEarSize = val
                            }
                            .controlSize(.small)
                            .buttonStyle(.bordered)
                            .tint(abs(notchClosedEarSize - val) < 0.5 ? JeroxInk.accent : .secondary)
                        }
                    }
                    .disabled(notchSilhouette == "island")
                }
                row("Curved top corners when open") {
                    switchToggle($notchExpandedShowEars).disabled(notchSilhouette == "island")
                }
                notchSlider("Corner size when open", value: $notchTopRadius, range: 0...24, format: { "\(Int($0)) pt" })
                    .disabled(notchSilhouette == "island" || !notchExpandedShowEars)
                    .opacity(notchSilhouette == "island" || !notchExpandedShowEars ? 0.5 : 1)
                notchSlider("Bottom corners when closed", value: $notchClosedBottomRadius, range: 4...16, format: { "\(Int($0)) pt" })
                row("Reset shape") {
                    Button("Reset") {
                        notchSilhouette = "notch"
                        notchClosedShowEars = true
                        notchClosedEarSize = 6
                        notchExpandedShowEars = true
                        notchTopRadius = 14
                        notchClosedBottomRadius = 10
                        notchBottomRadius = 26
                    }
                    .controlSize(.small)
                }
            }
        case .layout:
            group("Size and position", hint: "Adjust these if the notch does not line up with your Mac.") {
                row("Notch size") {
                    Picker("", selection: $notchSizePreset) {
                        ForEach(NotchSizePreset.allCases) { p in Text(p.rawValue).tag(p.rawValue) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                notchSlider("Closed width", value: $notchWidthAdjust, range: -80...120, format: { "\(Int($0)) pt" })
                notchSlider("Closed height", value: $notchHeightAdjust, range: -10...20, format: { "\(Int($0)) pt" })
                notchSlider("Move left or right", value: $notchOffsetX, range: -60...60, format: { "\(Int($0)) pt" })
                notchSlider("Move up or down", value: $notchOffsetY, range: -10...16, format: { "\(Int($0)) pt" })
                notchSlider("Open width", value: $notchExpandedWidth, range: 480...1200, format: { "\(Int($0)) pt" })
                notchSlider("Open height", value: $notchExpandedHeight, range: 190...320, format: { "\(Int($0)) pt" })
                notchSlider("Bottom corners when open", value: $notchBottomRadius, range: 10...40, format: { "\(Int($0)) pt" })
                row("Check and reset") {
                    HStack(spacing: 8) {
                        Button("Open the notch") { AppDelegate.shared?.notch.open() }.controlSize(.small)
                        Button("Open mirror") { MirrorWindowController.shared.open() }.controlSize(.small)
                        Button("Reset") {
                            notchSizePreset = NotchSizePreset.auto.rawValue
                            notchWidthAdjust = 0; notchHeightAdjust = 0
                            notchOffsetX = 0; notchOffsetY = 0
                            notchExpandedWidth = 780; notchExpandedHeight = 218
                            notchTopRadius = 18; notchBottomRadius = 28
                            AppDelegate.shared?.notch.refreshGeometryAndTheme()
                        }.controlSize(.small)
                    }
                }
            }
        case .wellness:
            group("Reminders") {
                row("Drink water") { switchToggle($notchWaterReminder) }
                notchSlider("Water every", value: $notchWaterIntervalMinutes, range: 10...120, format: { "\(Int($0)) min" })
                row("Rest your eyes every 20 minutes") { switchToggle($notchEyeBreak) }
                row("Check your posture every 45 minutes") { switchToggle($notchPostureReminder) }
                row("Keep the Mac awake during a focus timer") { switchToggle($notchFocusSyncKeepAwake) }
                row("Try it") {
                    Button("Show a reminder") { AppDelegate.shared?.notch.previewWaterReminder() }.controlSize(.small)
                }
            }
        }
    }
}
