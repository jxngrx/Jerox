import AppKit
import AVFoundation
import CoreGraphics
import Foundation
import ServiceManagement
import Speech
import SwiftUI

struct SettingsView: View {
    private enum Page: String, CaseIterable, Identifiable {
        case general, notch, mouse, trackpad, permissions, history, models, advanced
        var id: String { rawValue }
        var title: String {
            switch self {
            case .general: "General"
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
            case .general: "waveform"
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
    @State private var page: Page? = .general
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
    @State private var notchSubTab: NotchSettingsSubTab = .behavior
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
    @AppStorage("nookShowTodos") private var nookShowTodos = true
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
        case .trackpad:
            TrackpadSettingsView()
        case .notch:
            notchLiveDemoCard
            Picker("", selection: $notchSubTab) {
                ForEach(NotchSettingsSubTab.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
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
            group("Network & Privacy", hint: "No accounts or tracking. Everything stays local except optional features below.") {
                row("Synced Lyrics") { Text("lrclib.net · Opt-in (off by default)").font(.caption).foregroundStyle(.secondary) }
                row("Finance Watchlist") { Text("query1.finance.yahoo.com · Only when tab opens").font(.caption).foregroundStyle(.secondary) }
                row("Model Downloads") { Text("huggingface.co · Only when you click Download").font(.caption).foregroundStyle(.secondary) }
                row("Auto Updates") { Text("github.com (Sparkle EdDSA signed)").font(.caption).foregroundStyle(.secondary) }
                row("AI Rephrase") { Text("Keychain-stored key · Selected provider only").font(.caption).foregroundStyle(.secondary) }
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
            group("Rephrase", hint: "Pick an offline model below, or bring your own key. OpenRouter defaults to a free model.") {
                row("Rephrase after dictate") { switchToggle($dictateRephrase) }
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
            group("Search Hugging Face", hint: "Any text model in GGUF format. Pick a Q4_K_M file for the best balance of size and quality. It needs about as much free memory as its file size.") {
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
            group("Offline rephrase", hint: "Qwen runs on this Mac. After the download there is no key and no network. Tap the circle to use one.") {
                ForEach(modelStore.rephraseModels) { model in speechModelRow(model) }
            }
            group("After dictation", hint: "Friendly chat is the default.") {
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
                    line { Text("Online rephrase is off.").foregroundStyle(.secondary) }
                }
            }
            group("Your prompts", hint: "Built-ins are 1–3. Yours start at 4.") {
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
        case .permissions:
            EmbeddedPermissionsPanel()
            group("Network & Privacy", hint: "No accounts or tracking. Everything stays local except optional features below.") {
                row("Synced Lyrics") { Text("lrclib.net · Opt-in (off by default)").font(.caption).foregroundStyle(.secondary) }
                row("Finance Watchlist") { Text("query1.finance.yahoo.com · Only when tab opens").font(.caption).foregroundStyle(.secondary) }
                row("Model Downloads") { Text("huggingface.co · Only when you click Download").font(.caption).foregroundStyle(.secondary) }
                row("Auto Updates") { Text("github.com (Sparkle EdDSA signed)").font(.caption).foregroundStyle(.secondary) }
                row("AI Rephrase") { Text("Keychain-stored key · Selected provider only").font(.caption).foregroundStyle(.secondary) }
            }
        case .advanced:
            group("Updates", hint: "Sparkle checks GitHub Releases, verifies the EdDSA signature, then installs and relaunches.") {
                if let version = updater.availableVersion {
                    row("Update available (\(version))") {
                        Button("Update Now") { updater.checkForUpdates(nil) }
                            .controlSize(.small)
                    }
                }
                row(appVersion) {
                    HStack(spacing: 8) {
                        Button("What's New") { AppDelegate.shared?.showWhatsNew() }
                            .controlSize(.small)
                        Button("Check for Updates…") { AppDelegate.shared?.checkForUpdatesAction(nil) }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                    }
                }
                row("Automatically check for updates") {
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
            group("App") {
                row("Open at login") { switchToggle($loginItem) }
                row("Show the dictation bar") { switchToggle($showOverlay) }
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
            group("Clipboard", hint: "Pins stay until you unpin them.") {
                row("JSON pretty-print") { switchToggle($prettyJSON) }
                row("Items to keep") { stepper($limit, in: 1...5000) }
                row("Days to keep") { stepper($days, in: 1...3650) }
            }
            group("Backup", hint: "Export or restore all Notch, Theme, Nook, and Trackpad settings as one JSON file.") {
                row("Settings backup") {
                    HStack(spacing: 8) {
                        Button("Export…") { NotchBackup.exportSettings() }.controlSize(.small)
                        Button("Import…") { NotchBackup.importSettings() }.controlSize(.small)
                    }
                }
            }
            group("Shortcuts", hint: "Edit, then press the keys. Esc cancels.") {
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
            group("Appearance", hint: "Follow macOS System appearance, or force Light or Dark mode across Settings & Studio.") {
                row("Theme mode") {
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
                line { ShortcutRecorder(title: "Read screen", requiresModifier: true, code: $readCode, mods: $readMods) }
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
            Text(title.uppercased())
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .tracking(0.5)
                .padding(.horizontal, 4)
            if let hint {
                Text(hint)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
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
        }
    }

    private func loadProvider() {
        skipPersist = true
        keyReady = false
        loadedProvider = providerRaw
        apiKey = APIKey.read(providerRaw)
        modelName = savedAIModel(service: providerRaw)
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
    }

    private var notchLiveDemoCard: some View {
        let preset = NotchThemePreset(rawValue: notchTheme) ?? .obsidian
        let isOpen = demoState == 2
        let isPeek = demoState == 1
        let pillW: CGFloat = isOpen ? 360 : (isPeek ? 236 : 164)
        let pillH: CGFloat = isOpen ? 76 : (isPeek ? 36 : 26)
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
                                        Text("Jerox Live Demo").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.white)
                                        Text("\(preset.rawValue) · \(notchSurfaceStyle)").font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.55))
                                    }
                                    Spacer()
                                    Text(notchStandbyMode).font(.system(size: 9.5, weight: .bold)).foregroundStyle(.cyan)
                                        .padding(.horizontal, 7).padding(.vertical, 3)
                                        .background(Color.cyan.opacity(0.15), in: Capsule())
                                }
                                .padding(.horizontal, 14)
                            } else if isPeek {
                                HStack {
                                    Image(systemName: "bolt.fill").foregroundStyle(.green).font(.system(size: 10))
                                    Spacer()
                                    Text("Charging 92%").font(.system(size: 10, weight: .semibold)).foregroundStyle(.white)
                                }.padding(.horizontal, 12)
                            } else {
                                HStack {
                                    Circle().fill(Color.cyan).frame(width: 5, height: 5)
                                    Spacer()
                                    Text(notchStandbyMode == NotchStandbyMode.minimal.rawValue ? "Closed" : notchStandbyMode)
                                        .font(.system(size: 9.5, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                                }.padding(.horizontal, 12)
                            }
                        }
                        .padding(.top, 0)
                        .animation(.spring(response: 0.34, dampingFraction: 0.78), value: demoState)
                        .animation(.easeOut(duration: 0.2), value: notchAmbientGlow)
                }
            }
            .clipped()

            HStack(spacing: 8) {
                Picker("", selection: $demoState) {
                    Text("Closed").tag(0)
                    Text("Peek").tag(1)
                    Text("Expanded").tag(2)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 240)
                Spacer()
                Button("Open Real Notch") { AppDelegate.shared?.notch.open() }.controlSize(.small)
            }
        }
        .padding(12)
        .glassCard(radius: 12, padded: false)
    }

    @ViewBuilder
    private var notchSubTabBody: some View {
        switch notchSubTab {
        case .behavior:
            group("Notch Behavior", hint: "Core interactions, gestures, peeks, and hardware HUDs.") {
                row("Enable Notch") { switchToggle($notchEnabled) }
                row("Auto-open Tray on file drag") { switchToggle($notchAutoDrag) }
                row("Swipe gestures between tabs") { switchToggle($notchSwipeGestures) }
                row("Tactile haptics") { switchToggle($notchHaptics) }
                row("Battery charging peek") { switchToggle($notchBatteryPeek) }
                row("Track-change peek") { switchToggle($notchTrackPeek) }
                row("AI session alerts") { switchToggle($notchAIAlerts) }
                row("AI Sessions Dock") {
                    Picker("", selection: $notchAIDockMode) {
                        ForEach(AISessionsDockMode.allCases) { m in Text(m.rawValue).tag(m.rawValue) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 210)
                }
                row("Unlock welcome peek") { switchToggle($notchUnlockPeek) }
                row("Volume HUD under notch") { switchToggle($notchHUD) }
                row("Brightness HUD under notch") { switchToggle($notchBrightnessHUD) }
                row("Shake dragged file for Pocket") { switchToggle($notchShakePocket) }
                row("Synced lyrics (lrclib.net)") { switchToggle($notchLyricsEnabled) }
            }
        case .standby:
            group("Closed Notch (Standby)", hint: "Choose what stays visible beside the camera when the notch is closed and idle.") {
                row("Show when closed") {
                    Picker("", selection: $notchStandbyMode) {
                        ForEach(NotchStandbyMode.allCases) { m in Text(m.rawValue).tag(m.rawValue) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                row("Ambient lighting around notch") { switchToggle($notchAmbientGlow) }
            }
            group("Home Widgets", hint: "Customize which widgets show in the Jerox dashboard.") {
                row("Show Media card") { switchToggle($nookShowMedia) }
                row("Show CPU & Battery") { switchToggle($nookShowStats) }
                row("Show Focus timer") { switchToggle($nookShowFocus) }
                row("Show To-dos") { switchToggle($nookShowTodos) }
                row("Auto-delete completed tasks") { switchToggle($nookAutoDeleteDoneTodos) }
            }
        case .appearance:
            group("Surface, HUD & Theme", hint: "Solid black, native macOS Liquid Glass, Aurora animation, and ambient rim glow.") {
                row("Ambient rim lighting") { switchToggle($notchAmbientGlow) }
                row("Surface style") {
                    Picker("", selection: $notchSurfaceStyle) {
                        ForEach(NotchSurfaceStyle.allCases) { s in Text(s.rawValue).tag(s.rawValue) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
                row("HUD style") {
                    Picker("", selection: $notchHUDStyle) {
                        ForEach(NotchHUDStyle.allCases) { s in Text(s.rawValue).tag(s.rawValue) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                row("Expanded theme") {
                    Picker("", selection: $notchTheme) {
                        ForEach(NotchThemePreset.allCases) { t in Text(t.rawValue).tag(t.rawValue) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                row("Custom container color") {
                    ColorPicker("", selection: $notchCustomColor, supportsOpacity: false).labelsHidden()
                }
                notchSlider("Opacity", value: $notchBGOpacity, range: 0.65...1.0, format: { "\(Int($0 * 100))%" })
            }
            group("Motion", hint: "Automatically softens when Reduce Motion or Low Power Mode is active.") {
                row("Animation style") {
                    Picker("", selection: $notchAnimationStyle) {
                        ForEach(NotchAnimationStyle.allCases) { s in Text(s.rawValue).tag(s.rawValue) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 240)
                }
                notchSlider("Speed", value: $notchAnimationSpeed, range: 0.5...1.5, format: { String(format: "%.1fx", $0) })
            }
            group("Notch Shape & Ears", hint: notchSilhouette == "island" ? "Floating Dynamic Island has no screen edge to join." : "Concave top ears extend outside the notch body without shrinking compact content.") {
                row("Style") {
                    Picker("", selection: $notchSilhouette) {
                        Text("Notch").tag("notch")
                        Text("Dynamic Island").tag("island")
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 210)
                }
                row("Show top ears when closed") {
                    switchToggle($notchClosedShowEars).disabled(notchSilhouette == "island")
                }
                notchSlider("Closed ear size", value: $notchClosedEarSize, range: 0...14, format: { "\(Int($0)) pt" })
                    .disabled(notchSilhouette == "island" || !notchClosedShowEars)
                    .opacity(notchSilhouette == "island" || !notchClosedShowEars ? 0.5 : 1)
                row("Ear presets") {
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
                row("Show top ears when expanded") {
                    switchToggle($notchExpandedShowEars).disabled(notchSilhouette == "island")
                }
                notchSlider("Expanded ear size", value: $notchTopRadius, range: 0...24, format: { "\(Int($0)) pt" })
                    .disabled(notchSilhouette == "island" || !notchExpandedShowEars)
                    .opacity(notchSilhouette == "island" || !notchExpandedShowEars ? 0.5 : 1)
                notchSlider("Closed bottom radius", value: $notchClosedBottomRadius, range: 4...16, format: { "\(Int($0)) pt" })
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
            group("Alignment & Size", hint: "Tune for older or newer MacBook notches.") {
                row("Notch size preset") {
                    Picker("", selection: $notchSizePreset) {
                        ForEach(NotchSizePreset.allCases) { p in Text(p.rawValue).tag(p.rawValue) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                notchSlider("Closed width adjust", value: $notchWidthAdjust, range: -80...120, format: { "\(Int($0)) pt" })
                notchSlider("Closed height adjust", value: $notchHeightAdjust, range: -10...20, format: { "\(Int($0)) pt" })
                notchSlider("Horizontal offset (X)", value: $notchOffsetX, range: -60...60, format: { "\(Int($0)) pt" })
                notchSlider("Vertical offset (Y)", value: $notchOffsetY, range: -10...16, format: { "\(Int($0)) pt" })
                notchSlider("Expanded width", value: $notchExpandedWidth, range: 480...1200, format: { "\(Int($0)) pt" })
                notchSlider("Expanded height", value: $notchExpandedHeight, range: 190...320, format: { "\(Int($0)) pt" })
                notchSlider("Top ear radius", value: $notchTopRadius, range: 4...28, format: { "\(Int($0)) pt" })
                notchSlider("Bottom corner radius", value: $notchBottomRadius, range: 10...40, format: { "\(Int($0)) pt" })
                row("Quick actions") {
                    HStack(spacing: 8) {
                        Button("Preview Notch") { AppDelegate.shared?.notch.open() }.controlSize(.small)
                        Button("Big Mirror") { MirrorWindowController.shared.open() }.controlSize(.small)
                        Button("Reset") {
                            notchSizePreset = NotchSizePreset.auto.rawValue
                            notchWidthAdjust = 0; notchHeightAdjust = 0
                            notchOffsetX = 0; notchOffsetY = 0
                            notchExpandedWidth = 780; notchExpandedHeight = 200
                            notchTopRadius = 18; notchBottomRadius = 28
                            AppDelegate.shared?.notch.refreshGeometryAndTheme()
                        }.controlSize(.small)
                    }
                }
            }
        case .wellness:
            group("Wellness & Focus", hint: "Gentle animated nudges below the notch and Focus timer automation.") {
                row("Drink Water reminder") { switchToggle($notchWaterReminder) }
                notchSlider("Water interval", value: $notchWaterIntervalMinutes, range: 10...120, format: { "\(Int($0)) min" })
                row("20-20-20 Eye Break") { switchToggle($notchEyeBreak) }
                row("Posture check (45 min)") { switchToggle($notchPostureReminder) }
                row("Keep Awake during Focus") { switchToggle($notchFocusSyncKeepAwake) }
                row("Follow cursor display") { switchToggle($notchFollowCursorScreen) }
                row("Menu bar icon hider") { switchToggle($notchMenuBarHider) }
                row("Preview") {
                    Button("Show nudge") { AppDelegate.shared?.notch.previewWaterReminder() }.controlSize(.small)
                }
            }
        }
    }
}
