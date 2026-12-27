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
    @State private var waterCups = NotchPreferences.waterCupsToday
    @State private var plantWatered = NotchPreferences.plantWateredToday
    @State private var pinnedApps: [String] = NotchAppsView.loadPinned()

    private let amber = Color(red: 0.96, green: 0.64, blue: 0.22)
    private let mint = Color(red: 0.36, green: 0.86, blue: 0.62)

    var body: some View {
        let _ = state.themeVersion
        let showMedia = NotchPreferences.nookShowMedia
        let showStats = NotchPreferences.nookShowStats && NotchPreferences.nookStatsTileCount > 0
        let showFocus = NotchPreferences.nookShowFocus
        let showTodos = NotchPreferences.nookShowTodos
        let showWater = NotchPreferences.nookShowWater
        let showPlant = NotchPreferences.nookShowPlant
        let showAwake = NotchPreferences.nookShowStayAwake
        let showClock = NotchPreferences.nookShowClock
        let showNote = NotchPreferences.nookShowNote
        let showCalendar = NotchPreferences.nookShowCalendar
        let showYouTubeSubs = NotchPreferences.nookShowYouTubeSubs
        let customWidgets = CustomNotchWidgetStore.load().filter(\.enabled)
        let anyVisible = showMedia || showStats || showFocus || showTodos || showWater || showPlant || showAwake || showClock || showNote || showCalendar || showYouTubeSubs || !customWidgets.isEmpty

        VStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .center, spacing: 12) {
                    if showMedia {
                        miniMediaCard.frame(width: 192, alignment: .leading)
                        if showStats || showFocus || showTodos || showWater || showPlant || showAwake || showClock || showNote || showCalendar || showYouTubeSubs || !customWidgets.isEmpty { verticalDivider }
                    }
                    if showStats {
                        systemMonitorGroup.frame(width: NotchPreferences.nookStatsWidth)
                        if showFocus || showTodos || showWater || showPlant || showAwake || showClock || showNote || showCalendar || showYouTubeSubs || !customWidgets.isEmpty { verticalDivider }
                    }
                    if showFocus {
                        focusDialCard.frame(width: 178)
                        if showTodos || showWater || showPlant || showAwake || showClock || showNote || showCalendar || showYouTubeSubs || !customWidgets.isEmpty { verticalDivider }
                    }
                    if showTodos {
                        todosCard.frame(width: 176, alignment: .leading)
                        if showWater || showPlant || showAwake || showClock || showNote || showCalendar || showYouTubeSubs || !customWidgets.isEmpty { verticalDivider }
                    }
                    if showWater { waterDrinkCard.frame(width: 82) }
                    if showPlant { waterPlantCard.frame(width: 82) }
                    if showAwake { stayAwakeCard.frame(width: 82) }
                    if showClock { clockCard.frame(width: 96) }
                    if showCalendar { miniCalendarCard.frame(width: 120) }
                    if showYouTubeSubs { youtubeSubsCard.frame(width: 142) }
                    if showNote { quickNoteCard.frame(width: 150) }
                    ForEach(customWidgets) { w in
                        NotchCustomWidgetWebView(html: w.html)
                            .frame(width: CGFloat(w.width), height: 84)
                            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                    }
                    if !anyVisible {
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
        func text(_ v: Double?) -> String { v.map { "\(Int($0.rounded()))%" } ?? "—" }
        let ram = state.telemetry.memory, disk = state.telemetry.disk
        let ramPct = ram ?? 0, diskPct = disk ?? 0
        let batPct = Double(state.battery.percent)
        let red = Color(red: 0.98, green: 0.34, blue: 0.28)
        let green = Color(red: 0.28, green: 0.86, blue: 0.44)

        return HStack(spacing: 8) {
            if NotchPreferences.nookStatsShowCPU {
                if style == .ring {
                    miniRingWidget(value: state.telemetry.cpu ?? 0, valueText: text(state.telemetry.cpu), label: "CPU", icon: "cpu", tint: green)
                        .frame(width: 70)
                } else {
                    cpuSparklineCard.frame(width: 70)
                }
            }
            if NotchPreferences.nookStatsShowBattery {
                if style == .ring {
                    miniRingWidget(
                        value: state.battery.hasBattery ? batPct : 0,
                        valueText: state.battery.hasBattery ? "\(state.battery.percent)%" : "—",
                        label: "Battery",
                        icon: state.battery.isPluggedIn ? "battery.100.bolt" : "battery.75",
                        tint: amber
                    )
                    .frame(width: 70)
                } else {
                    batteryLevelCard.frame(width: 70)
                }
            }
            if NotchPreferences.nookStatsShowStorage {
                if style == .ring {
                    miniRingWidget(value: diskPct, valueText: text(disk), label: "Disk", icon: "internaldrive", tint: .orange)
                        .frame(width: 70)
                } else {
                    levelBarCard(
                        icon: "internaldrive",
                        percentText: text(disk),
                        fraction: diskPct / 100.0,
                        color: .orange,
                        subtext: disk == nil ? nil : String(format: "%.0f GB free", state.telemetry.diskFreeGB)
                    )
                    .frame(width: 70)
                }
            }
            if NotchPreferences.nookStatsShowRAM {
                if style == .ring {
                    miniRingWidget(value: ramPct, valueText: text(ram), label: "Memory", icon: "memorychip", tint: red)
                        .frame(width: 70)
                } else {
                    levelBarCard(
                        icon: "memorychip",
                        percentText: text(ram),
                        fraction: ramPct / 100.0,
                        color: red,
                        subtext: ram == nil ? nil : String(format: "%.0f GB", state.telemetry.memoryUsedGB)
                    )
                    .frame(width: 70)
                }
            }
            if NotchPreferences.nookStatsShowNetwork {
                miniNetworkCard.frame(width: 70)
            }
        }
    }

    private func levelBarCard(icon: String, percentText: String, fraction: Double, color: Color, subtext: String? = nil) -> some View {
        let frac = min(1, max(0, fraction))
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: icon)
                    .font(.system(size: NotchStyle.caption, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.55))
                Spacer()
                Text(percentText)
                    .font(.system(size: NotchStyle.body, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(color)
            }
            Spacer(minLength: 0)
            GeometryReader { geo in
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(Color.white.opacity(0.05))
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(LinearGradient(colors: [color.opacity(0.32), color.opacity(0.04)], startPoint: .top, endPoint: .bottom))
                        .frame(height: max(4, geo.size.height * frac))
                        .overlay(alignment: .top) {
                            Rectangle().fill(color).frame(height: 1.4)
                        }
                    if let subtext {
                        Text(subtext)
                            .font(.system(size: NotchStyle.caption, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(.white.opacity(0.75))
                            .padding(.bottom, 3)
                    }
                }
            }
            .frame(height: 36)
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: 84)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6))
    }

    private func miniRingWidget(value: Double, valueText: String? = nil, label: String, icon: String, tint: Color) -> some View {
        let frac = min(1, max(0, value / 100.0))
        return VStack(spacing: 4) {
            ZStack {
                Circle().stroke(tint.opacity(0.18), lineWidth: 3.2)
                Circle()
                    .trim(from: 0, to: max(0.03, frac))
                    .stroke(tint, style: StrokeStyle(lineWidth: 3.2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(valueText ?? "\(Int(value.rounded()))%")
                    .font(.system(size: NotchStyle.caption, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
            }
            .frame(width: 42, height: 42)
            HStack(spacing: 2.5) {
                Image(systemName: icon).font(.system(size: NotchStyle.caption)).foregroundStyle(tint)
                Text(label).font(.system(size: NotchStyle.caption, weight: .semibold)).foregroundStyle(.white.opacity(0.75))
            }
        }
        .padding(6)
        .frame(maxWidth: .infinity, maxHeight: 84)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6))
    }

    private var miniNetworkCard: some View {
        let spd = state.telemetry.netSpeedKBs
        let text = spd >= 1024 ? String(format: "%.1fM/s", spd / 1024.0) : String(format: "%.0fK/s", max(0, spd))
        return VStack(spacing: 4) {
            Image(systemName: state.telemetry.netSymbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(state.telemetry.netConnected ? .green : .orange)
            Text(state.telemetry.netName.isEmpty ? "—" : state.telemetry.netName)
                .font(.system(size: NotchStyle.body, weight: .bold))
                .foregroundStyle(.white)
            Text(text)
                .font(.system(size: NotchStyle.caption, weight: .medium, design: .rounded).monospacedDigit())
                .foregroundStyle(.white.opacity(0.55))
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: 84)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6))
    }

    private var miniCalendarCard: some View {
        let next = state.events.first
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(Date().formatted(.dateTime.weekday(.abbreviated)).uppercased())
                    .font(.system(size: NotchStyle.caption, weight: .bold))
                    .foregroundStyle(Color(red: 0.98, green: 0.42, blue: 0.38))
                Text(Date().formatted(.dateTime.day()))
                    .font(.system(size: NotchStyle.caption, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }
            if let next {
                Text(next.title)
                    .font(.system(size: NotchStyle.body, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(2)
                Text(next.isAllDay ? "All day" : next.startDate.formatted(date: .omitted, time: .shortened))
                    .font(.system(size: NotchStyle.caption))
                    .foregroundStyle(.white.opacity(0.5))
            } else {
                Text("Clear day")
                    .font(.system(size: NotchStyle.body))
                    .foregroundStyle(.white.opacity(0.45))
            }
            Spacer(minLength: 0)
        }
        .padding(9)
        .frame(maxWidth: .infinity, maxHeight: 84, alignment: .leading)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6))
    }

    // MARK: - Aesthetic Mini Widgets (Water Drink, Water Plant, Stay Awake, Clock, Quick Note)

    private var waterDrinkCard: some View {
        let cyan = Color(red: 0.24, green: 0.78, blue: 0.98)
        let frac = min(1.0, Double(waterCups) / 8.0)
        return Button {
            NotchPreferences.addWaterCup()
            waterCups = NotchPreferences.waterCupsToday
            NotchSharePicker.performHaptic()
        } label: {
            VStack(spacing: 5) {
                Text("💧").font(.system(size: 18))
                Text("\(waterCups)/8")
                    .font(.system(size: NotchStyle.body, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(cyan)
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.12))
                        Capsule().fill(cyan).frame(width: max(4, g.size.width * frac))
                    }
                }.frame(height: 4)
                Text("+1 cup").font(.system(size: NotchStyle.caption, weight: .medium)).foregroundStyle(.white.opacity(0.5))
            }
            .padding(9)
            .frame(maxWidth: .infinity, maxHeight: 84)
            .background(cyan.opacity(0.10), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(cyan.opacity(0.24), lineWidth: 0.6))
        }
        .buttonStyle(.plain)
        .help("Tap to log a glass of water")
    }

    private var waterPlantCard: some View {
        let green = Color(red: 0.34, green: 0.86, blue: 0.56)
        return Button {
            NotchPreferences.togglePlantWatered()
            plantWatered = NotchPreferences.plantWateredToday
            NotchSharePicker.performHaptic()
        } label: {
            VStack(spacing: 5) {
                Text(plantWatered ? "🌿" : "🪴").font(.system(size: 18))
                Text(plantWatered ? "Done" : "Dry")
                    .font(.system(size: NotchStyle.body, weight: .bold, design: .rounded))
                    .foregroundStyle(plantWatered ? green : .orange)
                Text(plantWatered ? "Watered" : "Water me")
                    .font(.system(size: NotchStyle.caption, weight: .medium))
                    .foregroundStyle(.white.opacity(0.52))
            }
            .padding(9)
            .frame(maxWidth: .infinity, maxHeight: 84)
            .background((plantWatered ? green : Color.orange).opacity(0.10), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder((plantWatered ? green : Color.orange).opacity(0.24), lineWidth: 0.6))
        }
        .buttonStyle(.plain)
        .help("Tap to toggle today's plant watering")
    }

    private var stayAwakeCard: some View {
        let active = KeepAwakeService.shared.isActive
        return Button {
            KeepAwakeService.shared.toggle()
            state.themeVersion += 1
            NotchSharePicker.performHaptic()
        } label: {
            VStack(spacing: 5) {
                Text(active ? "☕️" : "🌙").font(.system(size: 18))
                Text(active ? "Awake" : "Sleep")
                    .font(.system(size: NotchStyle.body, weight: .bold, design: .rounded))
                    .foregroundStyle(active ? amber : .white.opacity(0.7))
                Text("Mac").font(.system(size: NotchStyle.caption, weight: .medium)).foregroundStyle(.white.opacity(0.48))
            }
            .padding(9)
            .frame(maxWidth: .infinity, maxHeight: 84)
            .background((active ? amber : Color.white).opacity(active ? 0.14 : 0.05), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder((active ? amber : Color.white).opacity(0.18), lineWidth: 0.6))
        }
        .buttonStyle(.plain)
        .help("Toggle Keep Awake")
    }

    private var clockCard: some View {
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            VStack(spacing: 3) {
                Text(ctx.date.formatted(.dateTime.weekday(.abbreviated)).uppercased())
                    .font(.system(size: NotchStyle.caption, weight: .bold))
                    .foregroundStyle(Color(red: 0.98, green: 0.42, blue: 0.38))
                Text(ctx.date.formatted(.dateTime.hour().minute()))
                    .font(.system(size: 18, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
                Text(ctx.date.formatted(.dateTime.day().month(.abbreviated)))
                    .font(.system(size: NotchStyle.caption, weight: .medium))
                    .foregroundStyle(.white.opacity(0.55))
            }
            .padding(8)
            .frame(maxWidth: .infinity, maxHeight: 84)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6))
        }
    }

    private var quickNoteCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("NOTE")
                .font(.system(size: NotchStyle.caption, weight: .bold, design: .monospaced))
                .foregroundStyle(.yellow.opacity(0.8))
            TextEditor(text: $quickNote)
                .font(.system(size: NotchStyle.body))
                .scrollContentBackground(.hidden)
                .background(Color.clear)
                .foregroundStyle(.white.opacity(0.9))
                .onTapGesture { onFocusTextField() }
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: 84)
        .background(Color.yellow.opacity(0.08), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Color.yellow.opacity(0.20), lineWidth: 0.6))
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

    // MARK: - 2. Sparkline Cards

    private var cpuSparklineCard: some View {
        let pct = state.telemetry.cpu.map { "\(Int($0.rounded()))%" } ?? "—"
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "cpu")
                    .font(.system(size: NotchStyle.caption, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.55))
                Spacer()
                Text(pct)
                    .font(.system(size: NotchStyle.body, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(mint)
            }
            Spacer(minLength: 0)
            SparklineView(values: state.cpuHistory, color: mint)
                .frame(height: 36)
        }
        .padding(9)
        .frame(maxWidth: .infinity, maxHeight: 84)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6))
    }

    private var batteryLevelCard: some View {
        let frac = state.battery.hasBattery ? min(1, max(0, Double(state.battery.percent) / 100.0)) : 0
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: state.battery.isPluggedIn ? "battery.100.bolt" : "battery.75")
                    .font(.system(size: NotchStyle.caption, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.55))
                Spacer()
                Text(state.battery.hasBattery ? "\(state.battery.percent)%" : "—")
                    .font(.system(size: NotchStyle.body, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(amber)
            }
            Spacer(minLength: 0)
            GeometryReader { geo in
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(Color.white.opacity(0.05))
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(LinearGradient(colors: [amber.opacity(0.32), amber.opacity(0.04)], startPoint: .top, endPoint: .bottom))
                        .frame(height: max(4, geo.size.height * frac))
                        .overlay(alignment: .top) {
                            Rectangle().fill(amber).frame(height: 1.4)
                        }
                }
            }
            .frame(height: 36)
        }
        .padding(9)
        .frame(maxWidth: .infinity, maxHeight: 84)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6))
    }

    // MARK: - 3. Tactile Focus / Break Tick Dial

    private var focusDialCard: some View {
        VStack(spacing: 7) {
            HStack(spacing: 4) {
                dialModePill("Focus", selected: state.focusMode == 0) {
                    state.focusMode = 0
                    if !state.focusRunning { state.focusSelectedMinutes = 10 }
                }
                dialModePill("Break", selected: state.focusMode == 1) {
                    state.focusMode = 1
                    if !state.focusRunning { state.focusSelectedMinutes = 5 }
                }
                let mins = NotchPreferences.focusMinutesToday
                let streak = NotchPreferences.focusStreakDays
                if mins > 0 || streak > 0 {
                    Text("\(mins)m today")
                        .font(.system(size: NotchStyle.caption, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(amber.opacity(0.9))
                        .padding(.leading, 2)
                }
            }

            // Interactive tick ruler (0–25m)
            GeometryReader { geo in
                let width = max(1, geo.size.width)
                let tickCount = 21
                ZStack(alignment: .bottom) {
                    HStack(alignment: .bottom, spacing: 0) {
                        ForEach(0..<tickCount, id: \.self) { idx in
                            let selectedIdx = max(0, min(tickCount - 1, Int((Double(state.focusSelectedMinutes) / 25.0 * Double(tickCount - 1)).rounded())))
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
                            let mins = max(1, min(25, Int((frac * 24 + 1).rounded())))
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
                Spacer()
                Text("\(state.todos.filter { !$0.isDone }.count)")
                    .font(.system(size: NotchStyle.caption, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.55))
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

                            Spacer(minLength: 0)

                            Button {
                                deleteTodo(item.id)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: NotchStyle.caption, weight: .bold))
                                    .foregroundStyle(.white.opacity(0.32))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .frame(maxHeight: 54)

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
            } else {
                Button {
                    onFocusTextField()
                    addingTask = true
                    taskFieldFocused = true
                } label: {
                    Label("Add a task", systemImage: "plus")
                        .font(.system(size: NotchStyle.caption, weight: .semibold))
                        .foregroundStyle(amber)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4.5)
                        .background(amber.opacity(0.15), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(height: 84, alignment: .center)
    }

    private func toggleTodo(_ id: UUID) {
        guard let idx = state.todos.firstIndex(where: { $0.id == id }) else { return }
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
            state.todos.insert(NotchTodoItem(title: trimmed), at: 0)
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

private struct SparklineView: View {
    let values: [Double]
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let samples = values.count > 1 ? values : [0, 0]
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
