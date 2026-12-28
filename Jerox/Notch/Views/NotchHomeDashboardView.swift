import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Image 3-inspired unified Nook dashboard: compact media widget, CPU/Battery live sparkline cards,
/// tactile Focus/Break tick dial timer, and persistent To-dos checklist.
struct NotchHomeDashboardView: View {
    @Bindable var state: NotchState
    var media: NotchMediaMonitor
    var onToggleFocus: (Int) -> Void
    var onFocusTextField: () -> Void
    var onRefreshYouTube: () -> Void

    @State private var addingTask = false
    @State private var newTaskTitle = ""
    @FocusState private var taskFieldFocused: Bool
    @State private var editingYouTube = false
    @State private var youtubeInput = ""
    @FocusState private var youtubeFieldFocused: Bool
    @AppStorage("nookYouTubeChannel") private var youtubeChannel = ""
    @AppStorage("nookQuickNote") private var quickNote = ""
    @State private var pinnedApps: [String] = NotchAppsView.loadPinned()

    private let amber = Color(red: 0.96, green: 0.64, blue: 0.22)
    private let mint = Color(red: 0.36, green: 0.86, blue: 0.62)

    var body: some View {
        let _ = state.themeVersion
        let shown = NookWidget.shown
        let customWidgets = CustomNotchWidgetStore.load().filter(\.enabled)

        VStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .center, spacing: 12) {
                    ForEach(shown) { widget in
                        card(widget).frame(width: widget.width)
                            .contextMenu {
                                if widget.hasOptions { Button("Customize…") { NotchWidgetGalleryController.shared.open(state: state, customize: widget) } }
                                Button("All widgets…") { NotchWidgetGalleryController.shared.open(state: state) }
                            }
                        if widget.isWide && (widget != shown.last || !customWidgets.isEmpty) { verticalDivider }
                    }
                    ForEach(customWidgets) { w in
                        NotchCustomWidgetWebView(html: w.html)
                            .frame(width: CGFloat(w.width), height: 84)
                            .clipShape(RoundedRectangle(cornerRadius: WidgetMetrics.radius, style: .continuous))
                    }
                    if shown.isEmpty && customWidgets.isEmpty {
                        Text("No widgets on. Choose some in the widget gallery.")
                            .font(.system(size: NotchStyle.body))
                            .foregroundStyle(.white.opacity(0.45))
                    }
                }
                .padding(.horizontal, 4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)

            pinnedAppsStrip
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }

    @ViewBuilder private func card(_ widget: NookWidget) -> some View {
        switch widget {
        case .media: miniMediaCard
        case .stats: systemMonitorGroup
        case .focus: focusDialCard
        case .todos: todosCard
        case .water: LiveBreakTile(kind: .water, state: state)
        case .posture: LiveBreakTile(kind: .posture, state: state)
        case .eyes: LiveBreakTile(kind: .eyes, state: state)
        case .breathe: LiveBreakTile(kind: .breathe, state: state)
        case .points: PointsTile(wellness: state.wellness)
        case .plant: waterPlantCard
        case .awake: stayAwakeCard
        case .clock: WidgetClockTile()
        case .day: DayTile()
        case .calendar: miniCalendarCard
        case .youtube: youtubeSubsCard
        case .note: quickNoteCard
        case .coin: CoinTile()
        }
    }

    private var pinnedAppsStrip: some View {
        HStack(spacing: 6) {
            Image(systemName: "square.grid.2x2.fill")
                .font(.system(size: NotchStyle.caption, weight: .semibold))
                .foregroundStyle(.white.opacity(0.42))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(pinnedApps, id: \.self) { path in
                        let url = URL(fileURLWithPath: path)
                        let name = url.deletingPathExtension().lastPathComponent
                        Button {
                            NSWorkspace.shared.open(url)
                            NotchSharePicker.performHaptic()
                        } label: {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                                .resizable()
                                .scaledToFit()
                                .frame(width: 22, height: 22)
                                .padding(3)
                                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .help(name)
                        .contextMenu {
                            Button("Unpin \(name)", role: .destructive) {
                                pinnedApps.removeAll { $0 == path }
                                UserDefaults.standard.set(pinnedApps, forKey: "notchPinnedAppsV1")
                            }
                        }
                    }
                }
            }
            Spacer(minLength: 4)
            Button {
                let panel = NSOpenPanel()
                panel.allowedContentTypes = [.application]
                panel.allowsMultipleSelection = true
                panel.canChooseDirectories = false
                panel.directoryURL = URL(fileURLWithPath: "/Applications")
                panel.prompt = "Pin"
                NSApp.activate(ignoringOtherApps: true)
                if panel.runModal() == .OK {
                    for url in panel.urls where !pinnedApps.contains(url.path) {
                        pinnedApps.append(url.path)
                    }
                    UserDefaults.standard.set(pinnedApps, forKey: "notchPinnedAppsV1")
                    NotchSharePicker.performHaptic()
                }
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: NotchStyle.caption, weight: .bold))
                    .foregroundStyle(.white.opacity(0.72))
                    .frame(width: 22, height: 22)
                    .background(Color.white.opacity(0.09), in: Circle())
            }
            .buttonStyle(.plain)
            .help("Pin an app")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.white.opacity(0.04), in: Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 0.7))
        .padding(.horizontal, 4)
    }

    private var systemMonitorGroup: some View {
        let style = NotchPreferences.nookStatsStyle
        let ramPct = (state.telemetry.memoryUsedGB / max(1, state.telemetry.memoryTotalGB)) * 100.0
        let diskPct = (state.telemetry.diskUsedGB / max(1, state.telemetry.diskTotalGB)) * 100.0
        let isRing = style == .ring

        return HStack(spacing: 8) {
            if NotchPreferences.nookStatsShowCPU {
                meter("cpu", "CPU", percent: state.telemetry.cpuPercent, tint: mint, style: style, history: state.history.cpu)
            }
            if NotchPreferences.nookStatsShowRAM {
                meter("memorychip", "RAM", percent: ramPct, tint: JeroxInk.coral, style: style, history: state.history.memory)
            }
            if NotchPreferences.nookStatsShowBattery {
                WidgetMeterTile(
                    icon: state.battery.isPluggedIn ? "battery.100.bolt" : "battery.75",
                    label: "Battery",
                    value: state.battery.hasBattery ? "\(state.battery.percent)%" : "AC",
                    fraction: state.battery.hasBattery ? Double(state.battery.percent) / 100.0 : 1,
                    tint: amber,
                    style: style,
                    history: state.battery.hasBattery ? state.history.battery : nil
                )
                .frame(width: 70)
            }
            if NotchPreferences.nookStatsShowStorage {
                meter("internaldrive", isRing ? "Disk" : String(format: "%.0fG free", max(0, state.telemetry.diskFreeGB)), percent: diskPct, tint: JeroxInk.violet, style: style, history: state.history.disk)
            }
            if NotchPreferences.nookStatsShowNetwork {
                miniNetworkCard.frame(width: 70)
            }
        }
    }

    private func meter(_ icon: String, _ label: String, percent: Double, tint: Color, style: NookStatsStyle, history: [Double]? = nil) -> some View {
        WidgetMeterTile(icon: icon, label: label, value: "\(Int(percent.rounded()))%", fraction: percent / 100.0, tint: tint, style: style, history: history)
            .frame(width: 70)
    }

    private var miniNetworkCard: some View {
        let spd = state.telemetry.netSpeedKBs
        return WidgetNetworkTile(
            icon: state.telemetry.netConnected ? (state.telemetry.netName == "Wi-Fi" ? "wifi" : "network") : "wifi.slash",
            name: state.telemetry.netName,
            speed: spd >= 1024 ? String(format: "%.1fM/s", spd / 1024.0) : String(format: "%.0fK/s", max(0, spd)),
            tint: state.telemetry.netConnected ? JeroxInk.cyan : amber
        )
    }

    private var miniCalendarCard: some View {
        let next = state.events.first
        return WidgetEventTile(
            title: next?.title,
            time: next.map { $0.isAllDay ? "All day" : $0.startDate.formatted(date: .omitted, time: .shortened) } ?? ""
        )
    }

    // MARK: - Mini Widgets (Water Drink, Water Plant, Stay Awake, Clock, Quick Note)

    private var waterPlantCard: some View {
        let daysAgo = NotchPreferences.plantWateredDaysAgo, plantWatered = daysAgo != nil
        return Button {
            NotchPreferences.togglePlantWatered()
            state.themeVersion += 1
            NotchSharePicker.performHaptic()
        } label: {
            WidgetGlyphTile(
                symbol: plantWatered ? "leaf.fill" : "leaf",
                title: plantWatered ? "Watered" : "Dry",
                caption: daysAgo.map { $0 == 0 ? "Today" : $0 == 1 ? "Yesterday" : "\($0) days ago" } ?? "Water me",
                tint: plantWatered ? mint : amber
            )
        }
        .buttonStyle(WidgetPressStyle())
        .help("Tap when you watered the plant")
    }

    private var stayAwakeCard: some View {
        let active = KeepAwakeService.shared.isActive
        return Button {
            KeepAwakeService.shared.toggle()
            state.themeVersion += 1
            NotchSharePicker.performHaptic()
        } label: {
            WidgetGlyphTile(
                symbol: active ? "cup.and.saucer.fill" : "moon.fill",
                title: active ? "Awake" : "Can sleep",
                caption: "This Mac",
                tint: amber,
                active: active
            )
        }
        .buttonStyle(WidgetPressStyle())
        .help("Toggle Keep Awake")
    }

    private var quickNoteCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("Note", systemImage: "note.text")
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(.yellow.opacity(0.85))
            TextEditor(text: $quickNote)
                .font(.system(size: NotchStyle.body))
                .scrollContentBackground(.hidden)
                .background(Color.clear)
                .foregroundStyle(.white.opacity(0.9))
                .onTapGesture { onFocusTextField() }
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: 84)
        .widgetSurface(tint: .yellow)
    }

    private var youtubeSubsCard: some View {
        let ytRed = Color(red: 1.0, green: 0.22, blue: 0.20)
        let snap = state.youtubeSubs
        let trimmedChannel = youtubeChannel.trimmingCharacters(in: .whitespacesAndNewlines)
        let isConfigured = !trimmedChannel.isEmpty

        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                    .fill(ytRed)
                    .frame(width: 15, height: 11)
                    .overlay(
                        Image(systemName: "play.fill")
                            .font(.system(size: 5.5, weight: .bold))
                            .foregroundStyle(.white)
                    )
                Text(isConfigured ? (snap.channelName.isEmpty ? trimmedChannel : snap.channelName) : "YouTube")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1)
                Spacer(minLength: 0)
                if isConfigured && !editingYouTube {
                    Button {
                        youtubeInput = youtubeChannel
                        onFocusTextField()
                        editingYouTube = true
                        youtubeFieldFocused = true
                    } label: {
                        Image(systemName: "pencil")
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.45))
                    }
                    .buttonStyle(.plain)
                    .help("Change YouTube channel")
                }
            }

            Spacer(minLength: 0)

            if editingYouTube {
                HStack(spacing: 4) {
                    TextField("@handle or URL", text: $youtubeInput)
                        .textFieldStyle(.plain)
                        .font(.system(size: 9.5))
                        .foregroundStyle(.white)
                        .focused($youtubeFieldFocused)
                        .onSubmit(commitYouTubeChannel)
                    Button("Save", action: commitYouTubeChannel)
                        .buttonStyle(.plain)
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(ytRed)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            } else if !isConfigured {
                Button {
                    youtubeInput = ""
                    onFocusTextField()
                    editingYouTube = true
                    youtubeFieldFocused = true
                } label: {
                    Label("Set channel", systemImage: "plus")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(ytRed)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(ytRed.opacity(0.16), in: Capsule())
                }
                .buttonStyle(.plain)
                Spacer(minLength: 0)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    if !snap.subscriberText.isEmpty {
                        Text(snap.subscriberText)
                            .font(.system(size: 16, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                            .contentTransition(.numericText())
                    } else if snap.isLoading {
                        Text("Loading…")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.55))
                    } else {
                        Text(snap.errorMessage ?? "—")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.orange.opacity(0.9))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }

                HStack(spacing: 4) {
                    if let updated = snap.lastUpdated {
                        Text("subs · \(updated.formatted(.dateTime.hour().minute()))")
                            .font(.system(size: 8.5, weight: .medium, design: .rounded).monospacedDigit())
                            .foregroundStyle(.white.opacity(0.45))
                    } else if let err = snap.errorMessage, !snap.subscriberText.isEmpty {
                        Text(err)
                            .font(.system(size: 8.5, weight: .medium))
                            .foregroundStyle(.orange.opacity(0.85))
                            .lineLimit(1)
                    } else {
                        Text("updates 1m")
                            .font(.system(size: 8.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.42))
                    }
                    Spacer(minLength: 0)
                    Button {
                        onRefreshYouTube()
                        NotchSharePicker.performHaptic()
                    } label: {
                        Image(systemName: snap.isLoading ? "ellipsis" : "arrow.clockwise")
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.52))
                    }
                    .buttonStyle(.plain)
                    .help("Refresh subscriber count now")
                }
            }
        }
        .padding(9)
        .frame(maxWidth: .infinity, maxHeight: 84, alignment: .leading)
        .background(ytRed.opacity(0.09), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(ytRed.opacity(0.24), lineWidth: 0.6))
        .onTapGesture(count: 2) {
            guard let url = YouTubeChannelRef.parse(trimmedChannel)?.pageURL else { return }
            NSWorkspace.shared.open(url)
        }
        .help(isConfigured ? "Double-click to open channel · refreshes every 1 min" : "Track a YouTube channel's subscriber count")
    }

    private func commitYouTubeChannel() {
        let trimmed = youtubeInput.trimmingCharacters(in: .whitespacesAndNewlines)
        youtubeChannel = trimmed
        editingYouTube = false
        onRefreshYouTube()
        NotchSharePicker.performHaptic()
    }

    private var verticalDivider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.08))
            .frame(width: 0.8, height: 78)
    }

    // MARK: - 1. Mini Media Card

    private var miniMediaCard: some View {
        HStack(spacing: 10) {
            ZStack(alignment: .bottomTrailing) {
                Group {
                    if let art = state.artwork {
                        Image(nsImage: art)
                            .resizable()
                            .scaledToFill()
                    } else {
                        LinearGradient(
                            colors: [state.artworkAccent.opacity(0.45), Color.white.opacity(0.06)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        Image(systemName: "music.note")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.8))
                    }
                }
                .frame(width: 66, height: 66)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.14), lineWidth: 0.6))

                if !state.nowPlaying.bundleIdentifier.isEmpty,
                   let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: state.nowPlaying.bundleIdentifier) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: appURL.path))
                        .resizable()
                        .frame(width: 19, height: 19)
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                        .offset(x: 4, y: 4)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { openPlayingApp() }
            .help("Click to switch to playing app")

            VStack(alignment: .leading, spacing: 2) {
                Text(state.nowPlaying.hasTrack ? state.nowPlaying.title : "Nothing playing")
                    .font(.system(size: NotchStyle.body, weight: .semibold))
                    .lineLimit(1)
                Text(state.nowPlaying.hasTrack ? (state.nowPlaying.artist.isEmpty ? state.nowPlaying.source : state.nowPlaying.artist) : "Music shows here")
                    .font(.system(size: NotchStyle.body))
                    .foregroundStyle(.white.opacity(0.58))
                    .lineLimit(1)
                if state.nowPlaying.hasTrack {
                    Text(state.nowPlaying.source)
                        .font(.system(size: NotchStyle.caption))
                        .foregroundStyle(.white.opacity(0.38))
                        .lineLimit(1)
                }

                HStack(spacing: 12) {
                    Button { media.previousTrack() } label: {
                        Image(systemName: "backward.fill").font(.system(size: NotchStyle.body))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.white.opacity(0.82))

                    Button { media.playPause() } label: {
                        Image(systemName: state.nowPlaying.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: NotchStyle.title, weight: .bold))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.white)

                    Button { media.nextTrack() } label: {
                        Image(systemName: "forward.fill").font(.system(size: NotchStyle.body))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.white.opacity(0.82))
                }
                .padding(.top, 5)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: 84, alignment: .center)
    }

    // MARK: - 3. Tactile Focus / Break Tick Dial

    private var focusDialCard: some View {
        VStack(spacing: 7) {
            HStack(spacing: 4) {
                dialModePill("Focus", selected: state.focusMode == 0) {
                    state.focusMode = 0
                    if !state.focusRunning { state.focusSelectedMinutes = WidgetNumber.focusMinutes.value }
                }
                dialModePill("Break", selected: state.focusMode == 1) {
                    state.focusMode = 1
                    if !state.focusRunning { state.focusSelectedMinutes = WidgetNumber.breakMinutes.value }
                }
                let mins = NotchPreferences.focusMinutesToday
                let streak = NotchPreferences.focusStreakDays
                if mins > 0 || streak > 0 {
                    Label("\(streak)d · \(mins)m", systemImage: "flame.fill")
                        .labelStyle(.titleAndIcon)
                        .font(.system(size: 8.5, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(amber.opacity(0.9))
                        .padding(.leading, 2)
                }
            }

            // Interactive tick ruler, up to 25 minutes or the longest time chosen
            GeometryReader { geo in
                let width = max(1, geo.size.width)
                let tickCount = 21
                let longest = max(25, WidgetNumber.focusMinutes.value, WidgetNumber.breakMinutes.value)
                ZStack(alignment: .bottom) {
                    HStack(alignment: .bottom, spacing: 0) {
                        ForEach(0..<tickCount, id: \.self) { idx in
                            let selectedIdx = max(0, min(tickCount - 1, Int((Double(state.focusSelectedMinutes) / Double(longest) * Double(tickCount - 1)).rounded())))
                            let isMajor = idx % 5 == 0
                            let isSelected = idx == selectedIdx
                            let isFilled = idx < selectedIdx
                            RoundedRectangle(cornerRadius: 1)
                                .fill(isSelected ? .white : (isFilled ? amber : Color.white.opacity(0.18)))
                                .frame(width: isSelected ? 2.2 : 1.5, height: isSelected ? 20 : (isMajor ? 15 : 10))
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { gesture in
                            guard !state.focusRunning else { return }
                            let frac = min(1, max(0, gesture.location.x / width))
                            let mins = max(1, min(longest, Int((frac * Double(longest - 1) + 1).rounded())))
                            if mins != state.focusSelectedMinutes {
                                state.focusSelectedMinutes = mins
                                NotchSharePicker.performHaptic()
                            }
                        }
                )
            }
            .frame(height: 22)

            HStack(spacing: 6) {
                Button {
                    NotchSharePicker.performHaptic()
                    if state.focusRunning {
                        onToggleFocus(0)
                    } else {
                        onToggleFocus(state.focusSelectedMinutes)
                    }
                } label: {
                    Text(state.focusRunning ? "Stop" : "Start")
                        .font(.system(size: NotchStyle.body, weight: .semibold))
                        .foregroundStyle(state.focusRunning ? .white : amber)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(
                            (state.focusRunning ? Color.white.opacity(0.14) : amber.opacity(0.18)),
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)

                Button {
                    state.focusSoundMuted.toggle()
                } label: {
                    Image(systemName: state.focusSoundMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.system(size: NotchStyle.caption, weight: .semibold))
                        .foregroundStyle(amber.opacity(state.focusSoundMuted ? 0.45 : 0.9))
                        .frame(width: 24, height: 24)
                        .background(amber.opacity(0.14), in: Circle())
                }
                .buttonStyle(.plain)

                Spacer(minLength: 2)

                Text(formatClock(Double(state.focusRunning ? state.focusRemaining : state.focusSelectedMinutes * 60)))
                    .font(.system(size: NotchStyle.title, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(amber)
            }
        }
    }

    private func dialModePill(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(MotionTokens.switchModule) { action() }
            NotchSharePicker.performHaptic()
        } label: {
            Text(title)
                .font(.system(size: NotchStyle.caption, weight: .semibold))
                .foregroundStyle(selected ? amber : .white.opacity(0.55))
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .background(selected ? amber.opacity(0.18) : Color.white.opacity(0.06), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: - 4. To-dos Card

    private var todosCard: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("To-dos")
                    .font(.system(size: NotchStyle.caption, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.55))
                if !state.remindersConnected {
                    Button("Sync Reminders") { AppDelegate.shared?.notch.reminders.requestAccess() }
                        .buttonStyle(.plain)
                        .font(.system(size: NotchStyle.caption, weight: .semibold))
                        .foregroundStyle(NotchStyle.accent)
                        .help("Show the tasks from Apple Reminders, also the ones from your iPhone")
                }
                Spacer()
                Text("\(state.todos.filter { !$0.isDone }.count)")
                    .font(.system(size: NotchStyle.caption, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.55))
                Button {
                    onFocusTextField()
                    addingTask = true
                    taskFieldFocused = true
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: NotchStyle.caption, weight: .bold))
                        .foregroundStyle(amber)
                        .frame(width: 20, height: 20)
                        .background(amber.opacity(0.18), in: Circle())
                }
                .buttonStyle(.plain)
                .help("Add a task")
                .accessibilityLabel("Add a task")
            }

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(state.todos) { item in
                        HStack(spacing: 6) {
                            Button {
                                toggleTodo(item.id)
                            } label: {
                                Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: NotchStyle.body))
                                    .foregroundStyle(item.isDone ? amber : amber.opacity(0.8))
                            }
                            .buttonStyle(.plain)

                            Text(item.title)
                                .font(.system(size: NotchStyle.body, weight: .medium))
                                .foregroundStyle(.white.opacity(item.isDone ? 0.35 : 0.88))
                                .strikethrough(item.isDone)
                                .lineLimit(1)

                                .help(item.title)

                            Spacer(minLength: 0)

                            // A reminder can only be completed here; deleting it on every device belongs in Reminders.
                            if item.reminderID == nil {
                                Button {
                                    deleteTodo(item.id)
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: NotchStyle.caption, weight: .bold))
                                        .foregroundStyle(.white.opacity(0.32))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Delete \(item.title)")
                            } else if let due = item.due {
                                Text(Calendar.current.isDateInToday(due) ? "Today" : due.formatted(.dateTime.day().month(.abbreviated)))
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(item.isOverdue && !Calendar.current.isDateInToday(due) ? JeroxInk.coral : .white.opacity(0.45))
                                    .fixedSize()
                            }
                        }
                    }
                }
            }
            .frame(maxHeight: .infinity)

            if addingTask {
                HStack(spacing: 4) {
                    TextField("New task…", text: $newTaskTitle)
                        .textFieldStyle(.plain)
                        .font(.system(size: NotchStyle.body))
                        .focused($taskFieldFocused)
                        .onSubmit(commitTask)
                    Button("Add", action: commitTask)
                        .buttonStyle(.plain)
                        .font(.system(size: NotchStyle.caption, weight: .bold))
                        .foregroundStyle(amber)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.white.opacity(0.08), in: Capsule())
            }
        }
        .frame(height: 88, alignment: .top)
    }

    private func toggleTodo(_ id: UUID) {
        guard let idx = state.todos.firstIndex(where: { $0.id == id }) else { return }
        if let reminder = state.todos[idx].reminderID,
           AppDelegate.shared?.notch.reminders.setDone(reminder, !state.todos[idx].isDone) != true {
            NSSound.beep()   // Reminders refused, so the check mark would be a lie
            return
        }
        if !state.todos[idx].isDone && NotchPreferences.nookAutoDeleteDoneTodos {
            state.todos.remove(at: idx)
        } else {
            state.todos[idx].isDone.toggle()
        }
        NotchTodoStore.save(state.todos)
        NotchSharePicker.performHaptic()
    }

    private func deleteTodo(_ id: UUID) {
        state.todos.removeAll { $0.id == id }
        NotchTodoStore.save(state.todos)
        NotchSharePicker.performHaptic()
    }

    private func commitTask() {
        let trimmed = newTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            state.todos.insert(NotchTodoItem(title: trimmed, reminderID: AppDelegate.shared?.notch.reminders.create(trimmed)), at: 0)
            NotchTodoStore.save(state.todos)
            NotchSharePicker.performHaptic()
        }
        newTaskTitle = ""
        addingTask = false
    }

    private func openPlayingApp() {
        let bid = state.nowPlaying.bundleIdentifier
        guard !bid.isEmpty, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bid) else { return }
        NSWorkspace.shared.open(url)
    }

    private func formatClock(_ sec: Double) -> String {
        let s = max(0, Int(sec))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

struct SparklineView: View {
    let values: [Double]
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let samples = values.count > 1 ? values : Array(repeating: values.first ?? 0, count: 2)
            let step = w / CGFloat(max(1, samples.count - 1))

            Path { path in
                for (i, val) in samples.enumerated() {
                    let x = CGFloat(i) * step
                    let y = h - CGFloat(min(100, max(0, val)) / 100.0) * (h - 4) - 2
                    if i == 0 { path.move(to: CGPoint(x: x, y: y)) }
                    else { path.addLine(to: CGPoint(x: x, y: y)) }
                }
                path.addLine(to: CGPoint(x: w, y: h))
                path.addLine(to: CGPoint(x: 0, y: h))
                path.closeSubpath()
            }
            .fill(LinearGradient(colors: [color.opacity(0.28), color.opacity(0.02)], startPoint: .top, endPoint: .bottom))

            Path { path in
                for (i, val) in samples.enumerated() {
                    let x = CGFloat(i) * step
                    let y = h - CGFloat(min(100, max(0, val)) / 100.0) * (h - 4) - 2
                    if i == 0 { path.move(to: CGPoint(x: x, y: y)) }
                    else { path.addLine(to: CGPoint(x: x, y: y)) }
                }
            }
            .stroke(color, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        }
    }
}
