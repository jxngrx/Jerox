import AppKit
import SwiftUI

/// The window under the open notch where widgets are switched on and off. The notch stays open, so every tap shows there.
final class NotchWidgetGalleryController: NSObject, NSWindowDelegate {
    static let shared = NotchWidgetGalleryController()
    private var window: NSWindow?
    private weak var notchState: NotchState?

    /// The widget whose options open together with the window.
    fileprivate var customize: NookWidget?

    func open(state: NotchState, customize: NookWidget? = nil) {
        self.customize = customize
        self.notchState = state
        state.isWidgetGalleryOpen = true
        state.activeTab = .nook
        AppDelegate.shared?.notch.open(tab: .nook)

        if let window {
            if customize != nil { window.contentView = gallery() }
            positionBelowExpandedNotch(window)
            AppDelegate.shared?.bringToFront(window)
            return
        }
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 860, height: 620),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        win.title = "Widgets"
        win.appearance = NSAppearance(named: .darkAqua)
        win.titlebarAppearsTransparent = true
        win.titleVisibility = .hidden
        win.backgroundColor = NSColor(JeroxInk.windowBG)
        win.isMovableByWindowBackground = false
        win.isReleasedWhenClosed = false
        win.standardWindowButton(.closeButton)?.isEnabled = true
        win.delegate = self
        win.contentView = gallery()
        positionBelowExpandedNotch(win)
        window = win
        if let app = AppDelegate.shared {
            app.bringToFront(win)
        } else {
            NSApp.setActivationPolicy(.regular)
            NSApp.activate()
            win.makeKeyAndOrderFront(nil)
        }
    }

    private func gallery() -> NSView {
        NSHostingView(rootView: NotchWidgetGalleryView { [weak self] in
            DispatchQueue.main.async { self?.dismiss() }
        })
    }

    #if JEROX_HARNESS
    var harnessIsGone: Bool { window == nil }
    #endif

    func dismiss() {
        notchState?.isWidgetGalleryOpen = false
        guard let window else { return }
        window.orderOut(nil)
        window.close()
        updateActivationPolicy(excluding: window)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        notchState?.isWidgetGalleryOpen = false
        sender.orderOut(nil)
        return true
    }

    private func positionBelowExpandedNotch(_ win: NSWindow) {
        let screen: NSScreen
        if NotchPreferences.followCursorScreen,
           let cursorScreen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) {
            screen = cursorScreen
        } else {
            screen = NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main ?? NSScreen.screens[0]
        }
        let frame = screen.frame
        let expandedH = max(CGFloat(NotchPreferences.expandedHeight), notchState?.showMirror == true ? 224 : 190)
        let dockTotalH: CGFloat = 44 // spacing (6) + NotchDockBar (~38)
        let topEdgeY = frame.maxY - CGFloat(NotchPreferences.offsetY) - expandedH - dockTotalH - 20
        let winW = win.frame.width > 0 ? win.frame.width : 860
        let winH = win.frame.height > 0 ? win.frame.height : 620
        let x = frame.midX - winW / 2 + CGFloat(NotchPreferences.offsetX)
        let y = max(screen.visibleFrame.minY + 12, topEdgeY - winH)
        win.setFrameOrigin(NSPoint(x: x, y: y))
    }

    func windowWillClose(_ notification: Notification) {
        notchState?.isWidgetGalleryOpen = false
        // A closed window that is kept goes on drawing its animated previews.
        window?.contentView = nil
        window = nil
        updateActivationPolicy(excluding: notification.object as? NSWindow)
    }

    private func updateActivationPolicy(excluding closing: NSWindow?) {
        DispatchQueue.main.async {
            let anyVisible = NSApp.windows.contains { $0 !== closing && $0.isVisible && $0.styleMask.contains(.titled) }
            if !anyVisible { NSApp.setActivationPolicy(.accessory) }
        }
    }
}

extension NookWidget {
    var hasOptions: Bool { ![.media, .points, .awake, .clock, .day, .calendar, .note, .coin].contains(self) }
}

/// What the gallery says about a widget.
private extension NookWidget {
    var title: String {
        switch self {
        case .media: "Music"; case .stats: "Mac status"; case .focus: "Focus timer"; case .todos: "To-dos"
        case .water: "Water"; case .posture: "Posture"; case .eyes: "Eye rest"; case .breathe: "Breathe"
        case .points: "Points"; case .plant: "Plant"; case .awake: "Stay awake"; case .clock: "Clock"
        case .day: "Day left"; case .calendar: "Next event"; case .youtube: "Subscribers"; case .note: "Note"; case .coin: "Coin"
        }
    }
    var line: String {
        switch self {
        case .media: "What is playing"; case .stats: "Usage with graphs"; case .focus: "Work, then break"; case .todos: "Synced with Reminders"
        case .water: "Tap per glass"; case .posture: "Tall or shrimp?"; case .eyes: "\(WidgetNumber.eyesSeconds.value) seconds far away"; case .breathe: "\(WidgetNumber.breatheMinutes.value) calm min"
        case .points: "Level up on breaks"; case .plant: "Is it thirsty?"; case .awake: "Keeps the Mac on"; case .clock: "Time and date"
        case .day: "One dot per hour"; case .calendar: "From your calendar"; case .youtube: "Of a YouTube channel"; case .note: "Always at hand"; case .coin: "Heads or tails?"
        }
    }
    var colors: [Color] {
        switch self {
        case .media: [JeroxInk.violet, JeroxInk.magenta]
        case .stats, .awake: [JeroxInk.emerald, JeroxInk.accent]
        case .focus, .points, .coin: [JeroxInk.amber, JeroxInk.coral]
        case .todos, .calendar: [JeroxInk.coral, JeroxInk.violet]
        case .water: [JeroxInk.cyan, JeroxInk.accent]
        case .posture: [JeroxInk.magenta, JeroxInk.violet]
        case .eyes, .plant: [JeroxInk.emerald, JeroxInk.cyan]
        case .breathe: [JeroxInk.violet, JeroxInk.cyan]
        case .clock, .day: [JeroxInk.accent, JeroxInk.coral]
        case .youtube: [JeroxInk.danger, JeroxInk.amber]
        case .note: [JeroxInk.amber, JeroxInk.emerald]
        }
    }
}

struct NotchWidgetGalleryView: View {
    enum Section: String, CaseIterable {
        case all = "All", wellness = "Feel good", work = "Work", mac = "Mac", yours = "Your own"
        var symbol: String {
            switch self { case .all: "square.grid.2x2.fill"; case .wellness: "heart.fill"; case .work: "checklist"; case .mac: "laptopcomputer"; case .yours: "wand.and.stars" }
        }
        var widgets: [NookWidget] {
            switch self {
            case .all: NookWidget.allCases
            case .wellness: [.water, .posture, .eyes, .breathe, .points, .plant, .coin]
            case .work: [.focus, .todos, .calendar, .note, .day]
            case .mac: [.media, .stats, .awake, .clock, .youtube]
            case .yours: []
            }
        }
    }

    var onDone: () -> Void
    #if JEROX_HARNESS
    static var harnessSection = Section.all
    @State private var section = harnessSection
    #else
    @State private var section = NotchWidgetGalleryController.shared.customize.flatMap { widget in Section.allCases.last { $0.widgets.contains(widget) } } ?? .all
    #endif
    @State private var customizing: NookWidget?
    @State private var on = Set(NookWidget.allCases.filter(\.isOn))
    @State private var customWidgets = CustomNotchWidgetStore.load()
    @State private var idea = ""
    @State private var made: CustomNotchWidget?
    @State private var status = ""
    @State private var remindersConnected = AppDelegate.shared?.notch.state.remindersConnected ?? false

    @AppStorage("nookYouTubeChannel") private var youtubeChannel = ""
    @AppStorage("nookYouTubeAPIKey") private var youtubeAPIKey = ""
    @AppStorage("nookStatsStyle") private var statsStyle = NookStatsStyle.graph
    @AppStorage("nookStatsShowCPU") private var cpu = true
    @AppStorage("nookStatsShowRAM") private var ram = true
    @AppStorage("nookStatsShowBattery") private var battery = true
    @AppStorage("nookStatsShowStorage") private var storage = true
    @AppStorage("nookStatsShowNetwork") private var network = false
    @AppStorage("nookAutoDeleteDoneTodos") private var clearDone = true

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                Text("Widgets").font(.system(size: 24, weight: .bold, design: .rounded))
                Text("Tap one and it lands in the notch").font(.system(size: 13)).foregroundStyle(JeroxInk.textSecondary)
                Spacer()
                Button("Reset", action: reset)
                Button("Done", action: onDone).buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }
            SectionBar(selection: $section, items: Section.allCases.map { ($0, $0.rawValue, $0.symbol) })
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    if section == .yours { maker }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 12) {
                        ForEach(section.widgets) { widget in
                            GalleryTile(title: widget.title, line: widget.line, colors: widget.colors, isOn: on.contains(widget), action: { toggle(widget) }) {
                                preview(widget)
                            }
                            .overlay(alignment: .topTrailing) { if widget.hasOptions && on.contains(widget) { customizeButton(widget) } }
                        }
                        if section == .all || section == .yours { ownTiles }
                    }
                }
                .padding(4)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .padding(.bottom, 16)
        .frame(width: 860, height: 620)
        .background(JeroxInk.windowBG)
        .preferredColorScheme(.dark)
        .onChange(of: "\(cpu)\(ram)\(battery)\(storage)\(network)\(statsStyle)\(youtubeChannel)\(youtubeAPIKey)\(clearDone)") { _, _ in sync() }
        .task {   // a popover needs its window on screen first
            guard let widget = NotchWidgetGalleryController.shared.customize else { return }
            NotchWidgetGalleryController.shared.customize = nil
            on.insert(widget)
            try? await Task.sleep(for: .seconds(0.4))
            customizing = widget
        }
    }

    // MARK: Pictures: the same views the notch uses, with sample values

    @ViewBuilder private func preview(_ widget: NookWidget) -> some View {
        switch widget {
        case .media:
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 11, style: .continuous).fill(LinearGradient(colors: widget.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 48, height: 48).overlay(Image(systemName: "music.note").font(.system(size: 18, weight: .semibold)))
                VStack(alignment: .leading, spacing: 7) {
                    CuteWaveformBars(active: true, color: .white).frame(height: 16)
                    HStack(spacing: 9) { Image(systemName: "backward.fill"); Image(systemName: "pause.fill"); Image(systemName: "forward.fill") }.font(.system(size: 11))
                }
            }
            .padding(10).frame(height: WidgetMetrics.height).widgetSurface()
        case .stats:
            HStack(spacing: 6) {
                WidgetMeterTile(icon: "cpu", label: "CPU", value: "23%", fraction: 0.23, tint: JeroxInk.emerald, style: statsStyle, history: [12, 30, 22, 48, 35, 60, 41, 23])
                WidgetMeterTile(icon: "memorychip", label: "RAM", value: "61%", fraction: 0.61, tint: JeroxInk.coral, style: statsStyle, history: [50, 52, 58, 55, 63, 66, 60, 61])
            }
            .frame(width: 146)
        case .focus:
            VStack(spacing: 8) {
                HStack(alignment: .bottom, spacing: 4) {
                    ForEach(0..<15, id: \.self) { i in
                        Capsule().fill(i == 9 ? .white : i < 9 ? JeroxInk.amber : .white.opacity(0.2)).frame(width: 2.5, height: i == 9 ? 24 : i % 5 == 0 ? 17 : 12)
                    }
                }
                Text("15:00").font(.system(size: 17, weight: .bold, design: .rounded)).foregroundStyle(JeroxInk.amber)
            }
            .padding(12).frame(height: WidgetMetrics.height).widgetSurface()
        case .todos:
            VStack(alignment: .leading, spacing: 9) {
                ForEach([("Call the dentist", true), ("Book the train", false), ("Water plants", false)], id: \.0) { title, done in
                    Label { Text(title).strikethrough(done).opacity(done ? 0.45 : 1) } icon: { Image(systemName: done ? "checkmark.circle.fill" : "circle").foregroundStyle(JeroxInk.amber) }
                }
            }
            .font(.system(size: 11, weight: .medium)).padding(11).frame(height: WidgetMetrics.height).widgetSurface()
        case .water: BreakTile(kind: .water, title: "\(max(1, WidgetNumber.waterGoal.value * 5 / 8)) of \(WidgetNumber.waterGoal.value)", mood: 0.62, progress: 0.62).frame(width: 84)
        case .posture: BreakTile(kind: .posture, title: on.contains(.posture) ? "Tall" : "Shrimp", mood: on.contains(.posture) ? 1 : 0).frame(width: 84)
        case .eyes: BreakTile(kind: .eyes, title: "Rested", mood: 0.8).frame(width: 84)
        case .breathe: BreakTile(kind: .breathe, title: "Breathe", mood: 1).frame(width: 84)
        case .points: PointsTile(wellness: Self.sampleWellness).frame(width: 104)
        case .plant: WidgetGlyphTile(symbol: "leaf.fill", title: "Watered", caption: "Today", tint: JeroxInk.emerald).frame(width: 84)
        case .awake: WidgetGlyphTile(symbol: "cup.and.saucer.fill", title: "Awake", caption: "This Mac", tint: JeroxInk.amber).frame(width: 84)
        case .clock: WidgetClockTile().frame(width: 96)
        case .day: DayTile().frame(width: 96)
        case .calendar: WidgetEventTile(title: "Design sync", time: "10:00").frame(width: 120)
        case .youtube:
            VStack(alignment: .leading, spacing: 5) {
                Image(systemName: "play.rectangle.fill").font(.system(size: 17)).foregroundStyle(JeroxInk.danger)
                Text("1.23M").font(.system(size: 20, weight: .bold, design: .rounded))
                Text("subscribers").font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.6))
            }
            .padding(11).frame(height: WidgetMetrics.height).widgetSurface(tint: JeroxInk.danger)
        case .coin: CoinView().frame(width: 84, height: WidgetMetrics.height).allowsHitTesting(false)
        case .note:
            Text("Idea: a notch\nfor my notch").font(.system(size: 12, weight: .medium, design: .rounded)).padding(14)
                .frame(height: WidgetMetrics.height).widgetSurface(tint: JeroxInk.amber).rotationEffect(.degrees(-3))
        }
    }

    private static let sampleWellness: Wellness = {
        var w = Wellness()
        for day in [3.0, 2, 1, 0] { _ = w.earn(.water, at: Date() - day * 86_400) }
        w.total = 370
        return w
    }()

    // MARK: Options of the widgets that have some

    private func customizeButton(_ widget: NookWidget) -> some View {
        Button { customizing = widget } label: {
            Image(systemName: "slider.horizontal.3").font(.system(size: 11, weight: .bold)).foregroundStyle(.white).frame(width: 26, height: 26).background(.black.opacity(0.55), in: Circle())
        }
        .buttonStyle(.plain).padding(8).help("Customize").accessibilityLabel("Customize \(widget.title)")
        .popover(isPresented: Binding(get: { customizing == widget }, set: { if !$0 && customizing == widget { customizing = nil } }), arrowEdge: .bottom) { options(widget) }
    }

    func options(_ widget: NookWidget) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(widget.title).font(.system(size: 15, weight: .bold, design: .rounded))
            switch widget {
            case .water:
                NumberOption("Daily goal", "drop.fill", .waterGoal) { $0 == 1 ? "1 glass" : "\($0) glasses" }
                ReminderOption(key: "notchWaterReminder", every: .waterEvery)
            case .posture:
                ReminderOption(key: "notchPostureReminder", every: .postureEvery)
                Text("The little friend slumps in the same time.").foregroundStyle(JeroxInk.textSecondary)
            case .eyes:
                NumberOption("Look away for", "eye.fill", .eyesSeconds) { "\($0) s" }
                ReminderOption(key: "notchEyeBreak", every: .eyesEvery)
            case .breathe:
                NumberOption("Breathe for", "wind", .breatheMinutes) { "\($0) min" }
            case .plant:
                NumberOption("Water every", "leaf.fill", .plantDays) { $0 == 1 ? "1 day" : "\($0) days" }
            case .focus:
                NumberOption("Focus", "timer", .focusMinutes, changed: { setDial(0, $0) }) { "\($0) min" }
                NumberOption("Break", "cup.and.saucer.fill", .breakMinutes, changed: { setDial(1, $0) }) { "\($0) min" }
            case .stats:
                HStack(spacing: 8) { chip("CPU", "cpu", $cpu); chip("RAM", "memorychip", $ram); chip("Battery", "battery.75", $battery) }
                HStack(spacing: 8) { chip("Storage", "internaldrive", $storage); chip("Network", "wifi", $network) }
                Picker("Style", selection: $statsStyle) { ForEach(NookStatsStyle.allCases) { Text($0.rawValue).tag($0) } }
                    .pickerStyle(.segmented).labelsHidden()
            case .todos:
                if remindersConnected {
                    Label("Synced with Apple Reminders", systemImage: "checkmark.circle.fill").foregroundStyle(JeroxInk.emerald)
                } else {
                    Button("Sync with Apple Reminders") { AppDelegate.shared?.notch.reminders.requestAccess() }
                }
                chip("Hide when done", "checkmark", $clearDone)
            case .youtube:
                TextField("@handle or link", text: $youtubeChannel).textFieldStyle(.roundedBorder)
                SecureField("Data API key for the exact count, optional", text: $youtubeAPIKey).textFieldStyle(.roundedBorder)
            case .media, .points, .awake, .clock, .day, .calendar, .note, .coin: EmptyView()
            }
        }
        .font(.system(size: 12))
        .padding(16)
        .frame(width: 340, alignment: .leading)
        .task(id: widget) {   // the permission question is answered in another window
            while widget == .todos, !remindersConnected, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                remindersConnected = AppDelegate.shared?.notch.state.remindersConnected ?? false
            }
        }
    }

    /// The dial shows the new time at once, unless it is counting or on the other side.
    private func setDial(_ mode: Int, _ minutes: Int) {
        guard let state = AppDelegate.shared?.notch.state, !state.focusRunning, state.focusMode == mode else { return }
        state.focusSelectedMinutes = minutes
    }

    private func card(_ number: String, _ symbol: String, _ title: String, _ line: String, @ViewBuilder _ action: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: symbol).font(.system(size: 20, weight: .medium)).foregroundStyle(JeroxInk.violet)
                Spacer()
                Text(number).font(.system(size: 12, weight: .heavy, design: .rounded)).frame(width: 22, height: 22).background(.white.opacity(0.1), in: Circle())
            }
            .frame(height: 24)
            Text(title).font(.system(size: 13, weight: .semibold))
            Text(line).font(.system(size: 11)).foregroundStyle(JeroxInk.textSecondary).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            action()
        }
        .padding(13)
        .frame(maxWidth: .infinity, minHeight: 148, alignment: .leading)
        .background(JeroxInk.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func chip(_ title: String, _ symbol: String, _ isOn: Binding<Bool>) -> some View {
        Toggle(title, systemImage: symbol, isOn: isOn).toggleStyle(ChipToggleStyle())
    }

    // MARK: Your own

    @ViewBuilder private var ownTiles: some View {
        ForEach(customWidgets) { widget in
            GalleryTile(title: widget.name, line: "Made by you", colors: [JeroxInk.violet, JeroxInk.accent], isOn: widget.enabled, action: {
                guard let i = customWidgets.firstIndex(of: widget) else { return }
                customWidgets[i].enabled.toggle()
                saveCustom()
            }) {
                webTile(widget)
            }
            .overlay(alignment: .topTrailing) {
                Button {
                    withAnimation { customWidgets.removeAll { $0.id == widget.id } }
                    saveCustom()
                } label: {
                    Image(systemName: "trash.fill").font(.system(size: 11)).foregroundStyle(.white).frame(width: 26, height: 26).background(.black.opacity(0.55), in: Circle())
                }
                .buttonStyle(.plain).padding(8).help("Delete").accessibilityLabel("Delete \(widget.name)")
            }
        }
    }

    private static let ideas = [("gift.fill", "Days to my birthday"), ("hourglass", "How many days old I am"), ("quote.opening", "A quote for each day"), ("cat.fill", "A cat that blinks")]
    private static let assistants = [("Claude", "https://claude.ai/new"), ("ChatGPT", "https://chatgpt.com"), ("Gemini", "https://gemini.google.com/app")]

    private var maker: some View {
        VStack(alignment: .leading, spacing: 12) {
            stage
            HStack(alignment: .top, spacing: 10) {
                card("1", "lightbulb.fill", "Say what you want", "Type it, or tap an idea.") {
                    TextField("A countdown to my holiday", text: $idea).textFieldStyle(.roundedBorder)
                    HStack(spacing: 6) {
                        ForEach(Self.ideas, id: \.1) { icon, text in
                            Button { idea = text } label: {
                                Image(systemName: icon).font(.system(size: 13)).foregroundStyle(idea == text ? .white : JeroxInk.textSecondary)
                                    .frame(width: 34, height: 28).background(idea == text ? JeroxInk.violet : JeroxInk.controlBG, in: Capsule())
                            }
                            .buttonStyle(.plain).help(text).accessibilityLabel(text)
                        }
                    }
                }
                card("2", "sparkles", "Ask an AI", "Jerox copies the question. Paste it there.") {
                    HStack(spacing: 6) {
                        ForEach(Self.assistants, id: \.0) { name, link in
                            Button(name) { copyQuestion(); NSWorkspace.shared.open(URL(string: link)!) }
                        }
                    }
                    .controlSize(.small)
                    Button("Only copy", systemImage: "doc.on.doc", action: copyQuestion).controlSize(.small)
                }
                card("3", "doc.on.clipboard.fill", "Bring the answer", "Copy the whole answer, then press Paste.") {
                    HStack(spacing: 6) {
                        Button("Paste", systemImage: "arrow.down.doc", action: paste)
                        Button("Add", systemImage: "plus") {
                            guard let widget = made else { return }
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { customWidgets.append(widget); made = nil }
                            saveCustom()
                            status = "\(widget.name) is in the notch."
                        }
                        .buttonStyle(.borderedProminent).disabled(made == nil)
                    }
                }
            }
            Text("Ready to use").font(.system(size: 13, weight: .semibold)).padding(.top, 4)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 12) {
                ForEach(CustomNotchWidgetStore.starters.filter { starter in !customWidgets.contains { $0.name == starter.widget.name } }, id: \.widget.name) { widget, line in
                    GalleryTile(title: widget.name, line: line, colors: [JeroxInk.cyan, JeroxInk.violet], isOn: false, action: {
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { customWidgets.append(widget) }
                        saveCustom()
                    }) { webTile(widget) }
                }
            }
            if !customWidgets.isEmpty { Text("Yours").font(.system(size: 13, weight: .semibold)).padding(.top, 4) }
        }
    }

    /// A small notch in which the pasted widget already runs.
    private var stage: some View {
        ZStack(alignment: .top) {
            LinearGradient(colors: [JeroxInk.accent.opacity(0.75), JeroxInk.violet.opacity(0.65), JeroxInk.coral.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing)
            HStack(spacing: 12) {
                ghost
                if let made { webTile(made).id(made.id).transition(.scale(scale: 0.5).combined(with: .opacity)) } else {
                    VStack(spacing: 5) {
                        Image(systemName: "wand.and.stars").font(.system(size: 20)).foregroundStyle(JeroxInk.violet)
                        Text("Yours lands here").font(.system(size: 11, weight: .semibold))
                    }
                    .frame(width: 140, height: WidgetMetrics.height)
                    .overlay(RoundedRectangle(cornerRadius: WidgetMetrics.radius, style: .continuous).strokeBorder(.white.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
                }
                ghost
            }
            .padding(.horizontal, 18).padding(.top, 20).padding(.bottom, 14)
            .background(.black, in: UnevenRoundedRectangle(bottomLeadingRadius: 24, bottomTrailingRadius: 24, style: .continuous))
            if !status.isEmpty {
                Text(status).font(.system(size: 12, weight: .semibold)).padding(.horizontal, 12).padding(.vertical, 5).background(.black.opacity(0.55), in: Capsule())
                    .frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 8)
            }
        }
        .foregroundStyle(.white)
        .frame(height: 164)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var ghost: some View { RoundedRectangle(cornerRadius: WidgetMetrics.radius, style: .continuous).fill(.white.opacity(0.07)).frame(width: 84, height: WidgetMetrics.height) }

    private func webTile(_ widget: CustomNotchWidget) -> some View {
        NotchCustomWidgetWebView(html: widget.html).frame(width: min(160, widget.width), height: WidgetMetrics.height).widgetSurface().allowsHitTesting(false)
    }

    private func copyQuestion() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(CustomNotchWidgetStore.aiPrompt(idea: idea), forType: .string)
        status = "Copied. Paste it into the chat."
    }

    private func paste() {
        let widget = CustomNotchWidgetStore.parse(from: NSPasteboard.general.string(forType: .string) ?? "")
        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { made = widget }
        status = widget.map { "\($0.name): this is how it looks" } ?? "That is not a widget. Copy the whole answer."
    }

    // MARK: Changes

    private func toggle(_ widget: NookWidget) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) {
            if on.remove(widget) == nil { on.insert(widget) }
        }
        UserDefaults.standard.set(on.contains(widget), forKey: widget.key)
        NotchSharePicker.performHaptic()
        sync()
        // These two show nothing until they are set up.
        if on.contains(widget), (widget == .youtube && youtubeChannel.isEmpty) || (widget == .todos && !remindersConnected) { customizing = widget }
    }

    private func reset() {
        for number in WidgetNumber.all { UserDefaults.standard.removeObject(forKey: number.key) }
        for widget in NookWidget.allCases { UserDefaults.standard.removeObject(forKey: widget.key) }
        withAnimation { on = NookWidget.standard }
        (cpu, ram, battery, storage, network, statsStyle, clearDone) = (true, true, true, true, false, .graph, true)
        sync()
    }

    private func saveCustom() {
        CustomNotchWidgetStore.save(customWidgets)
        sync()
    }

    private func sync() { AppDelegate.shared?.notch.refreshGeometryAndTheme() }
}

private struct NumberOption: View {
    let title: String
    let symbol: String
    let number: WidgetNumber
    var changed: (Int) -> Void
    let text: (Int) -> String
    @AppStorage private var value: Double

    init(_ title: String, _ symbol: String, _ number: WidgetNumber, changed: @escaping (Int) -> Void = { _ in }, text: @escaping (Int) -> String) {
        (self.title, self.symbol, self.number, self.changed, self.text) = (title, symbol, number, changed, text)
        _value = AppStorage(wrappedValue: number.standard, number.key)
    }

    var body: some View {
        HStack(spacing: 10) {
            Label(title, systemImage: symbol).frame(width: 112, alignment: .leading)
            Slider(value: Binding(get: { number.clamp(value) }, set: { value = number.clamp($0) }), in: number.range)
                .accessibilityLabel(title).accessibilityValue(text(number.value))
            Text(text(Int(number.clamp(value)))).font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                .frame(width: 66, alignment: .trailing)
        }
        .onChange(of: value) { _, new in
            changed(Int(number.clamp(new)))
            AppDelegate.shared?.notch.refreshGeometryAndTheme()
        }
    }
}

private struct ReminderOption: View {
    let every: WidgetNumber
    @AppStorage private var isOn: Bool

    init(key: String, every: WidgetNumber) {
        self.every = every
        _isOn = AppStorage(wrappedValue: true, key)
    }

    var body: some View {
        Toggle("Remind me", systemImage: "bell.fill", isOn: $isOn).toggleStyle(.switch).controlSize(.small)
            .onChange(of: isOn) { _, _ in AppDelegate.shared?.notch.refreshGeometryAndTheme() }
        NumberOption("Every", "clock", every) { "\($0) min" }.disabled(!isOn).opacity(isOn ? 1 : 0.5)
    }
}

/// A widget on a colored stage; it leans in under the pointer and gets a ring when it is on.
private struct GalleryTile<Preview: View>: View {
    var title: String
    var line: String
    var colors: [Color]
    var isOn: Bool
    var action: () -> Void
    @ViewBuilder var preview: Preview
    @State private var isHovered = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                preview
                    .foregroundStyle(.white)
                    .scaleEffect(isHovered && !MotionTokens.shouldReduceMotion ? 1.06 : 1)
                    .rotationEffect(.degrees(isHovered && !MotionTokens.shouldReduceMotion ? -2 : 0))
                    .frame(maxWidth: .infinity).frame(height: 112)
                    .background {
                        ZStack {
                            Color(white: 0.07)
                            LinearGradient(colors: colors.map { $0.opacity(isOn ? 0.55 : 0.2) }, startPoint: .topLeading, endPoint: .bottomTrailing)
                        }
                    }
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(JeroxInk.textPrimary)
                        Text(line).font(.system(size: 11)).foregroundStyle(JeroxInk.textSecondary)
                    }
                    .lineLimit(1)
                    Spacer(minLength: 0)
                    Image(systemName: isOn ? "checkmark.circle.fill" : "plus.circle")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(isOn ? AnyShapeStyle(colors[0]) : AnyShapeStyle(.tertiary))
                        .contentTransition(.symbolEffect(.replace))
                }
                .padding(.horizontal, 12).padding(.vertical, 9)
            }
            .background(JeroxInk.surface)
            .clipShape(shape)
            .overlay(shape.strokeBorder(isOn ? AnyShapeStyle(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)) : AnyShapeStyle(JeroxInk.border), lineWidth: isOn ? 2 : 1))
            .contentShape(shape)
        }
        .buttonStyle(WidgetPressStyle())
        .onHover { hovering in withAnimation(.spring(response: 0.3, dampingFraction: 0.55)) { isHovered = hovering } }
        .accessibilityLabel(title)
        .accessibilityHint(line)
        .accessibilityValue(isOn ? "On" : "Off")
    }
}

private struct ChipToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            configuration.label
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(configuration.isOn ? .white : JeroxInk.textSecondary)
                .padding(.horizontal, 10).frame(height: 26)
                .background(configuration.isOn ? JeroxInk.accent.opacity(0.35) : JeroxInk.controlBG, in: Capsule())
                .overlay(Capsule().strokeBorder(configuration.isOn ? JeroxInk.accent.opacity(0.8) : .clear, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityValue(configuration.isOn ? "On" : "Off")
    }
}
