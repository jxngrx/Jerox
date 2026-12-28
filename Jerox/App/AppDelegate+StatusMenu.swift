import AppKit
import Foundation

extension AppDelegate {
    func showStatusMenu() {
        let menu = NSMenu(title: "Jerox")
        menu.autoenablesItems = false

        // Primary quick actions
        menu.addItem(menuItem(
            title: "Open Jerox Studio…",
            symbol: "sparkles",
            action: #selector(openStudioAction(_:)),
            keyEquivalent: "j",
            modifiers: [.command, .option, .control]
        ))

        // Jerox Notch (BoringNotch clone) nested controls
        let notchSub = NSMenu(title: "Jerox Notch")
        notchSub.autoenablesItems = false
        let notchOn = UserDefaults.standard.object(forKey: "notchEnabled") == nil || UserDefaults.standard.bool(forKey: "notchEnabled")
        let toggleNotchItem = menuItem(title: notchOn ? "Hide Notch" : "Enable Notch", symbol: "menubar.rectangle", action: #selector(toggleNotchEnabledAction(_:)))
        toggleNotchItem.state = notchOn ? .on : .off
        notchSub.addItem(toggleNotchItem)
        notchSub.addItem(.separator())
        notchSub.addItem(menuItem(title: "Open Jerox Dashboard", symbol: "lamp.desk.fill", action: #selector(openNotchTabAction(_:)), represented: NotchTab.nook.rawValue))
        notchSub.addItem(menuItem(title: "Open Now Playing & Visualizer", symbol: "music.note", action: #selector(openNotchTabAction(_:)), represented: NotchTab.home.rawValue))
        notchSub.addItem(menuItem(title: "Open AI Sessions & Replies", symbol: "bubble.left.and.text.bubble.right.fill", action: #selector(openNotchTabAction(_:)), represented: NotchTab.ai.rawValue))
        notchSub.addItem(menuItem(title: "Open Files Tray & Quick Convert", symbol: "tray.fill", action: #selector(openNotchTabAction(_:)), represented: NotchTab.shelf.rawValue))
        notchSub.addItem(menuItem(title: "Open Calendar & Meetings", symbol: "calendar", action: #selector(openNotchTabAction(_:)), represented: NotchTab.calendar.rawValue))
        notchSub.addItem(menuItem(title: "Open Quick Tools Hub", symbol: "sparkles", action: #selector(openNotchTabAction(_:)), represented: NotchTab.tools.rawValue))
        notchSub.addItem(menuItem(title: "Open System (CPU, memory, disk)", symbol: "cpu", action: #selector(openNotchTabAction(_:)), represented: NotchTab.system.rawValue))
        notchSub.addItem(menuItem(title: "Toggle Camera Mirror", symbol: "video.fill", action: #selector(toggleNotchMirrorAction(_:))))
        notchSub.addItem(menuItem(title: "Open Big Mirror Window…", symbol: "arrow.up.left.and.arrow.down.right", action: #selector(openBigMirrorAction(_:))))
        notchSub.addItem(.separator())
        let autoDragOn = UserDefaults.standard.object(forKey: "notchAutoDrag") == nil || UserDefaults.standard.bool(forKey: "notchAutoDrag")
        let autoDragItem = menuItem(title: "Auto-Open AirDrop Tray on File Drag", symbol: "hand.draw.fill", action: #selector(toggleNotchAutoDragAction(_:)))
        autoDragItem.state = autoDragOn ? .on : .off
        notchSub.addItem(autoDragItem)
        let notchRoot = submenuItem(title: "Jerox Notch", symbol: "menubar.rectangle", submenu: notchSub)
        notchRoot.state = notchOn ? .on : .off
        menu.addItem(notchRoot)
        menu.addItem(menuItem(
            title: "Clipboard History",
            symbol: "doc.on.clipboard",
            action: #selector(openClipboardAction(_:)),
            keyEquivalent: "v",
            modifiers: [.command, .option, .control]
        ))
        menu.addItem(menuItem(
            title: "Rephrase Selection",
            symbol: "wand.and.stars",
            action: #selector(rephraseAction(_:)),
            keyEquivalent: "r",
            modifiers: [.command, .shift]
        ))
        menu.addItem(menuItem(
            title: dictateListening ? "Stop Dictation" : "Start Dictation",
            symbol: dictateListening ? "stop.circle.fill" : "waveform",
            action: #selector(dictateAction(_:)),
            keyEquivalent: "d",
            modifiers: [.command, .option, .control]
        ))

        menu.addItem(.separator())

        // Quick utilities with nested dropdowns
        let screenSub = NSMenu(title: "Quick Capture")
        screenSub.autoenablesItems = false
        screenSub.addItem(menuItem(
            title: "Read Screen Text (OCR)",
            symbol: "text.viewfinder",
            action: #selector(readScreenAction(_:)),
            keyEquivalent: "t",
            modifiers: [.command, .option, .control]
        ))
        screenSub.addItem(menuItem(
            title: "Pick Screen Color (Eyedropper)",
            symbol: "eyedropper.halffull",
            action: #selector(pickColorAction(_:))
        ))
        screenSub.addItem(.separator())
        screenSub.addItem(menuItem(title: "Screenshot Region", symbol: "crop", action: #selector(captureShotAction(_:)), represented: "region"))
        screenSub.addItem(menuItem(title: "Screenshot Window", symbol: "macwindow", action: #selector(captureShotAction(_:)), represented: "window"))
        screenSub.addItem(menuItem(title: "Screenshot Full Screen", symbol: "display", action: #selector(captureShotAction(_:)), represented: "full"))
        screenSub.addItem(.separator())
        screenSub.addItem(menuItem(title: "Pin Clipboard Image", symbol: "pin.fill", action: #selector(pinClipboardImageAction(_:))))
        menu.addItem(submenuItem(title: "Quick Capture", symbol: "viewfinder", submenu: screenSub))

        menu.addItem(menuItem(
            title: shelfPanel?.isVisible == true ? "Hide Drop Shelf" : "Show Drop Shelf",
            symbol: "tray.and.arrow.down",
            action: #selector(toggleShelfAction(_:))
        ))

        let awakeSub = NSMenu(title: "Keep Mac Awake")
        awakeSub.autoenablesItems = false
        let awakeActive = KeepAwakeService.shared.isActive
        let offItem = menuItem(title: "Off (Normal Sleep)", symbol: "moon.zzz", action: #selector(setKeepAwakeAction(_:)), represented: -1)
        offItem.state = awakeActive ? .off : .on
        awakeSub.addItem(offItem)
        let indefItem = menuItem(title: "Indefinitely", symbol: "infinity", action: #selector(setKeepAwakeAction(_:)), represented: 0)
        indefItem.state = (awakeActive && KeepAwakeService.shared.endsAt == nil) ? .on : .off
        awakeSub.addItem(indefItem)
        awakeSub.addItem(.separator())
        for (label, mins) in [("15 Minutes", 15), ("30 Minutes", 30), ("1 Hour", 60), ("2 Hours", 120), ("4 Hours", 240)] {
            awakeSub.addItem(menuItem(title: label, symbol: "timer", action: #selector(setKeepAwakeAction(_:)), represented: mins))
        }
        let awakeRoot = submenuItem(
            title: awakeActive ? "Keep Mac Awake (Active)" : "Keep Mac Awake",
            symbol: "cup.and.saucer.fill",
            submenu: awakeSub
        )
        awakeRoot.state = awakeActive ? .on : .off
        menu.addItem(awakeRoot)

        // Dynamic Clipboard quick-paste submenu
        if !model.history.items.isEmpty {
            let recentSub = NSMenu(title: "Recent Copies")
            recentSub.autoenablesItems = false
            for (idx, clip) in model.history.items.prefix(10).enumerated() {
                let raw = displayTitle(clip)
                let label = raw.count > 44 ? String(raw.prefix(43)) + "…" : raw
                let item = menuItem(
                    title: "\(idx + 1). \(label)",
                    symbol: kindSymbol(clip.kind),
                    action: #selector(pasteRecentClipAction(_:)),
                    represented: clip.id.uuidString
                )
                recentSub.addItem(item)
            }
            menu.addItem(submenuItem(title: "Recent Copies", symbol: "clock.arrow.circlepath", submenu: recentSub))
        }

        menu.addItem(.separator())

        // Section header for all studios
        let studiosHeader = NSMenuItem(title: "All Tools (\(ToolCatalog.all.count))", action: nil, keyEquivalent: "")
        studiosHeader.isEnabled = false
        menu.addItem(studiosHeader)

        // Every category & every tool from ToolCatalog as nested submenus
        for category in ToolCategory.allCases where category != .home {
            let catMenu = NSMenu(title: category.title)
            catMenu.autoenablesItems = false

            // Top item opens the full studio view for this category
            catMenu.addItem(menuItem(
                title: "Open \(category.title)…",
                symbol: category.symbol,
                action: #selector(openCategoryAction(_:)),
                represented: category.rawValue
            ))
            catMenu.addItem(.separator())

            let tools = ToolCatalog.tools(in: category)
            for tool in tools {
                // Add nested submenus for tools with direct instant sub-actions
                if tool.id == .textCase {
                    let caseMenu = NSMenu(title: tool.title)
                    caseMenu.autoenablesItems = false
                    caseMenu.addItem(menuItem(title: "Open Case Converter…", symbol: tool.symbol, action: #selector(openToolAction(_:)), represented: tool.id.rawValue))
                    caseMenu.addItem(.separator())
                    for c in TextCaseKind.allCases {
                        caseMenu.addItem(menuItem(
                            title: "Clipboard → \(c.rawValue)",
                            symbol: "textformat",
                            action: #selector(clipboardCaseAction(_:)),
                            represented: c.rawValue
                        ))
                    }
                    catMenu.addItem(submenuItem(title: tool.title, symbol: tool.symbol, submenu: caseMenu))
                } else if tool.id == .textClean {
                    let cleanMenu = NSMenu(title: tool.title)
                    cleanMenu.autoenablesItems = false
                    cleanMenu.addItem(menuItem(title: "Open Clean & Transform…", symbol: tool.symbol, action: #selector(openToolAction(_:)), represented: tool.id.rawValue))
                    cleanMenu.addItem(.separator())
                    for a in TextCleanAction.allCases {
                        cleanMenu.addItem(menuItem(
                            title: "Clipboard → \(a.rawValue)",
                            symbol: "sparkles",
                            action: #selector(clipboardCleanAction(_:)),
                            represented: a.rawValue
                        ))
                    }
                    catMenu.addItem(submenuItem(title: tool.title, symbol: tool.symbol, submenu: cleanMenu))
                } else if tool.id == .devEncode {
                    let encMenu = NSMenu(title: tool.title)
                    encMenu.autoenablesItems = false
                    encMenu.addItem(menuItem(title: "Open Encode / Decode…", symbol: tool.symbol, action: #selector(openToolAction(_:)), represented: tool.id.rawValue))
                    encMenu.addItem(.separator())
                    for codec in CodecKind.allCases {
                        let sub = NSMenu(title: codec.rawValue)
                        sub.autoenablesItems = false
                        sub.addItem(menuItem(title: "Encode Clipboard", symbol: "arrow.right", action: #selector(clipboardCodecAction(_:)), represented: "enc:\(codec.rawValue)"))
                        sub.addItem(menuItem(title: "Decode Clipboard", symbol: "arrow.left", action: #selector(clipboardCodecAction(_:)), represented: "dec:\(codec.rawValue)"))
                        encMenu.addItem(submenuItem(title: codec.rawValue, symbol: "arrow.left.arrow.right.square", submenu: sub))
                    }
                    catMenu.addItem(submenuItem(title: tool.title, symbol: tool.symbol, submenu: encMenu))
                } else if tool.id == .devGenerators {
                    let genMenu = NSMenu(title: tool.title)
                    genMenu.autoenablesItems = false
                    genMenu.addItem(menuItem(title: "Open ID & Password Gen…", symbol: tool.symbol, action: #selector(openToolAction(_:)), represented: tool.id.rawValue))
                    genMenu.addItem(.separator())
                    genMenu.addItem(menuItem(title: "Copy New UUID v4", symbol: "number", action: #selector(quickGenerateAction(_:)), represented: "uuid"))
                    genMenu.addItem(menuItem(title: "Copy New NanoID", symbol: "tag", action: #selector(quickGenerateAction(_:)), represented: "nanoid"))
                    genMenu.addItem(menuItem(title: "Copy Strong Password (24)", symbol: "key.fill", action: #selector(quickGenerateAction(_:)), represented: "password"))
                    genMenu.addItem(menuItem(title: "Copy Unix Timestamp", symbol: "clock", action: #selector(quickGenerateAction(_:)), represented: "epoch"))
                    catMenu.addItem(submenuItem(title: tool.title, symbol: tool.symbol, submenu: genMenu))
                } else if tool.id == .cheatSheets {
                    let sheetMenu = NSMenu(title: tool.title)
                    sheetMenu.autoenablesItems = false
                    sheetMenu.addItem(menuItem(title: "Open All Cheat Sheets…", symbol: tool.symbol, action: #selector(openToolAction(_:)), represented: tool.id.rawValue))
                    sheetMenu.addItem(.separator())
                    for sheet in BuiltInResources.sheets {
                        let refMenu = NSMenu(title: sheet.title)
                        refMenu.autoenablesItems = false
                        for entry in sheet.items {
                            refMenu.addItem(menuItem(
                                title: "\(entry.key)  —  \(entry.desc)",
                                symbol: "doc.on.doc",
                                action: #selector(copyLiteralAction(_:)),
                                represented: entry.key
                            ))
                        }
                        sheetMenu.addItem(submenuItem(title: sheet.title, symbol: sheet.symbol, submenu: refMenu))
                    }
                    catMenu.addItem(submenuItem(title: tool.title, symbol: tool.symbol, submenu: sheetMenu))
                } else if tool.id == .savedSnippets {
                    let snipMenu = NSMenu(title: tool.title)
                    snipMenu.autoenablesItems = false
                    snipMenu.addItem(menuItem(title: "Manage Snippets…", symbol: tool.symbol, action: #selector(openToolAction(_:)), represented: tool.id.rawValue))
                    let saved = SnippetStore.load()
                    if !saved.isEmpty {
                        snipMenu.addItem(.separator())
                        for s in saved.prefix(15) {
                            snipMenu.addItem(menuItem(
                                title: "Copy: \(s.title)",
                                symbol: "bookmark",
                                action: #selector(copySnippetAction(_:)),
                                represented: s.id
                            ))
                        }
                    }
                    catMenu.addItem(submenuItem(title: tool.title, symbol: tool.symbol, submenu: snipMenu))
                } else {
                    catMenu.addItem(menuItem(
                        title: tool.title,
                        symbol: tool.symbol,
                        action: #selector(openToolAction(_:)),
                        represented: tool.id.rawValue
                    ))
                }
            }

            menu.addItem(submenuItem(title: category.title, symbol: category.symbol, submenu: catMenu))
        }

        menu.addItem(.separator())

        menu.addItem(menuItem(title: "Check for Updates…", symbol: "arrow.triangle.2.circlepath", action: #selector(checkForUpdatesAction(_:))))
        menu.addItem(menuItem(title: "Permissions Check…", symbol: "checkmark.shield", action: #selector(openPermissionsAction(_:))))
        menu.addItem(menuItem(title: "Settings…", symbol: "gearshape", action: #selector(showSettings(_:)), keyEquivalent: ","))
        menu.addItem(menuItem(title: "Quit Jerox", symbol: "power", action: #selector(quit(_:)), keyEquivalent: "q"))

        #if JEROX_HARNESS
        HarnessWindows.menu = menu   // opening it would show it on the user's screen
        #else
        guard let button = statusItem.button else { return }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height), in: button)
        #endif
    }

    // MARK: - Menu Builders

    private func menuItem(
        title: String,
        symbol: String,
        action: Selector?,
        keyEquivalent: String = "",
        modifiers: NSEvent.ModifierFlags = .command,
        represented: Any? = nil
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: keyEquivalent)
        item.target = self
        if !keyEquivalent.isEmpty { item.keyEquivalentModifierMask = modifiers }
        item.representedObject = represented
        if let img = NSImage(systemSymbolName: symbol, accessibilityDescription: title)?
            .withSymbolConfiguration(.init(pointSize: 13, weight: .medium)) {
            item.image = img
        }
        return item
    }

    private func submenuItem(title: String, symbol: String, submenu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = submenu
        if let img = NSImage(systemSymbolName: symbol, accessibilityDescription: title)?
            .withSymbolConfiguration(.init(pointSize: 13, weight: .medium)) {
            item.image = img
        }
        return item
    }

    // MARK: - Menu Actions

    @objc func openClipboardAction(_ sender: Any?) { toggle(anchor: .statusItem) }
    @objc func openPermissionsAction(_ sender: Any?) { PermissionsChecker.shared.open() }
    @objc func rephraseAction(_ sender: Any?) { rephraseSelection() }

    @objc func toggleNotchEnabledAction(_ sender: Any?) {
        let current = UserDefaults.standard.object(forKey: "notchEnabled") == nil || UserDefaults.standard.bool(forKey: "notchEnabled")
        let next = !current
        UserDefaults.standard.set(next, forKey: "notchEnabled")
        if next { notch.start(model: model); showToast("Jerox Notch enabled", isError: false) }
        else { notch.stop(); showToast("Jerox Notch hidden", isError: false) }
    }

    @objc func openNotchTabAction(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let tab = NotchTab(rawValue: raw) else { return }
        notch.open(tab: tab)
    }

    @objc func toggleNotchMirrorAction(_ sender: Any?) {
        notch.toggleMirror()
    }

    @objc func openBigMirrorAction(_ sender: Any?) {
        MirrorWindowController.shared.open()
    }

    @objc func toggleNotchAutoDragAction(_ sender: Any?) {
        let current = UserDefaults.standard.object(forKey: "notchAutoDrag") == nil || UserDefaults.standard.bool(forKey: "notchAutoDrag")
        UserDefaults.standard.set(!current, forKey: "notchAutoDrag")
        showToast(!current ? "Auto-open AirDrop Tray on drag: ON" : "Auto-open AirDrop Tray on drag: OFF", isError: false)
    }

    @objc func openCategoryAction(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let cat = ToolCategory(rawValue: raw) else { return }
        studioState.category = cat
        if let first = ToolCatalog.tools(in: cat).first { studioState.selectedTool = first.id }
        openStudio()
    }

    @objc func openToolAction(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let id = ToolID(rawValue: raw),
              let desc = ToolCatalog.descriptor(id) else { return }
        switch id {
        case .screenOCR: readScreen(); return
        case .screenColorPicker: pickColorAction(sender); return
        case .dropShelf: toggleShelf(); return
        case .pinFloatingImage:
            if let img = NSImage(pasteboard: .general) {
                pinImage(img, title: "Pinned Image")
                return
            }
        default: break
        }
        studioState.category = desc.category
        studioState.selectedTool = id
        openStudio()
    }

    @objc func setKeepAwakeAction(_ sender: NSMenuItem) {
        let mins = sender.representedObject as? Int ?? -1
        if mins < 0 {
            KeepAwakeService.shared.stop()
            showToast("Keep Awake off", isError: false)
        } else if mins == 0 {
            KeepAwakeService.shared.start(minutes: nil)
            showToast("Keeping Mac awake indefinitely", isError: false)
        } else {
            KeepAwakeService.shared.start(minutes: mins)
            showToast("Keeping Mac awake for \(mins >= 60 ? "\(mins / 60)h" : "\(mins)m")", isError: false)
        }
    }

    @objc func captureShotAction(_ sender: NSMenuItem) {
        // Without the permission macOS hands out a picture of the bare wallpaper.
        guard screenGranted() else { return requestScreen() }
        let mode = (sender.representedObject as? String) ?? "region"
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("Jerox-\(Int(Date().timeIntervalSince1970)).png")
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let res = ScreenQREngine.captureScreenshot(mode: mode, delaySeconds: 0, outputURL: tmp)
            DispatchQueue.main.async {
                defer { try? FileManager.default.removeItem(at: tmp) }
                guard let self else { return }
                switch res {
                case .success(let url):
                    if let data = try? Data(contentsOf: url), let img = NSImage(data: data) {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.writeObjects([img])
                        self.model.add(Captured(clip: Clip(url.lastPathComponent, kind: .image, blobExt: "png", hash: sha256Hex(data)), payload: data, thumb: thumbnailPNG(data)))
                        self.showToast("Screenshot copied", isError: false)
                    }
                case .failure(let err):
                    self.showToast(err.message)
                }
            }
        }
    }

    @objc func pinClipboardImageAction(_ sender: Any?) {
        guard let img = NSImage(pasteboard: .general) else {
            showToast("No image on clipboard")
            return
        }
        pinImage(img, title: "Pinned Image")
    }

    @objc func pasteRecentClipAction(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let id = UUID(uuidString: raw),
              let clip = model.history.items.first(where: { $0.id == id }) else { return }
        paste(clip, plain: false)
    }

    @objc func clipboardCaseAction(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let kind = TextCaseKind(rawValue: raw),
              let text = NSPasteboard.general.string(forType: .string), !text.isEmpty else {
            showToast("Copy text first")
            return
        }
        let converted = convertTextCase(text, to: kind)
        publish(converted)
        model.add(Captured(clip: Clip(converted, kind: classifyText(converted))))
        showToast("Converted → \(kind.rawValue)", isError: false)
    }

    @objc func clipboardCleanAction(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let action = TextCleanAction(rawValue: raw),
              let text = NSPasteboard.general.string(forType: .string), !text.isEmpty else {
            showToast("Copy text first")
            return
        }
        let cleaned = applyTextClean(text, action: action)
        publish(cleaned)
        model.add(Captured(clip: Clip(cleaned, kind: classifyText(cleaned))))
        showToast("Applied \(action.rawValue)", isError: false)
    }

    @objc func clipboardCodecAction(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let text = NSPasteboard.general.string(forType: .string), !text.isEmpty else {
            showToast("Copy text first")
            return
        }
        let parts = raw.split(separator: ":", maxSplits: 1)
        guard parts.count == 2, let codec = CodecKind(rawValue: String(parts[1])) else { return }
        if parts[0] == "enc" {
            let out = encodeCodec(text, kind: codec)
            publish(out)
            showToast("Encoded \(codec.rawValue)", isError: false)
        } else {
            switch decodeCodec(text, kind: codec) {
            case .success(let out):
                publish(out)
                showToast("Decoded \(codec.rawValue)", isError: false)
            case .failure(let err):
                showToast(err.message)
            }
        }
    }

    @objc func quickGenerateAction(_ sender: NSMenuItem) {
        guard let kind = sender.representedObject as? String else { return }
        let value: String
        let label: String
        switch kind {
        case "uuid": value = UUID().uuidString.lowercased(); label = "UUID v4"
        case "nanoid": value = generateNanoID(); label = "NanoID"
        case "password": value = generatePassword(length: 24); label = "Password"
        default: value = "\(Int(Date().timeIntervalSince1970))"; label = "Unix timestamp"
        }
        publish(value)
        showToast("Copied \(label)", isError: false)
    }

    @objc func copyLiteralAction(_ sender: NSMenuItem) {
        guard let value = sender.representedObject as? String else { return }
        publish(value)
        showToast("Copied \(value)", isError: false)
    }

    @objc func copySnippetAction(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String,
              let snip = SnippetStore.load().first(where: { $0.id == id }) else { return }
        let clip = NSPasteboard.general.string(forType: .string) ?? ""
        publish(SnippetStore.expand(snip.body, clipboard: clip))
        showToast("Copied snippet: \(snip.title)", isError: false)
    }
}
