import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct NotchView: View {
    @Bindable var state: NotchState
    var media: NotchMediaMonitor
    var calendar: NotchCalendarService
    var ai: AISessionMonitor
    var converter: NotchQuickConverter
    var model: AppModel
    var onHoverChange: (Bool) -> Void
    var onCollapse: () -> Void
    var onExpandTab: (NotchTab) -> Void
    var onToggleFocus: (Int) -> Void
    var onFocusTextField: () -> Void
    var onOpenNotification: (NotchNotificationPeek) -> Void

    private enum ToolsSubpage {
        case grid, mixer, storage
    }

    @State private var toolsSubpage: ToolsSubpage = .grid
    @AppStorage("notchStandbyMode") private var standbyModeRaw = NotchStandbyMode.minimal.rawValue
    @AppStorage("jeroxPinnedTicker") private var pinnedTicker = "AAPL"
    private var standbyMode: NotchStandbyMode {
        _ = state.themeVersion
        return NotchStandbyMode(rawValue: standbyModeRaw) ?? .minimal
    }

    private var openSpring: Animation { MotionTokens.open }
    private var closeSpring: Animation { MotionTokens.close }

    private var theme: NotchThemePreset {
        _ = state.themeVersion
        return NotchPreferences.themePreset
    }

    private var surfaceStyle: NotchSurfaceStyle {
        _ = state.themeVersion
        return NotchPreferences.surfaceStyle
    }

    private var hudStyle: NotchHUDStyle {
        _ = state.themeVersion
        return NotchPreferences.hudStyle
    }

    private var bgOpacity: Double {
        _ = state.themeVersion
        return NotchPreferences.bgOpacity
    }

    private var customExpandedW: CGFloat {
        _ = state.themeVersion
        return CGFloat(NotchPreferences.expandedWidth)
    }

    private var customExpandedH: CGFloat {
        _ = state.themeVersion
        return CGFloat(NotchPreferences.expandedHeight)
    }

    private var topRadius: CGFloat {
        _ = state.themeVersion
        if NotchPreferences.isDynamicIsland { return 0 }
        if state.mode == .open {
            return NotchPreferences.expandedShowEars ? CGFloat(NotchPreferences.topRadius) : 0
        }
        return NotchPreferences.closedShowEars ? CGFloat(NotchPreferences.closedEarSize) : 0
    }

    private var bottomRadius: CGFloat {
        _ = state.themeVersion
        switch state.mode {
        case .closed: return CGFloat(NotchPreferences.closedBottomRadius)
        case .batteryPeek: return 14
        case .hudPeek: return hudStyle == .compactWing ? 14 : 20
        case .notificationPeek: return 18
        case .open: return CGFloat(NotchPreferences.bottomRadius)
        }
    }

    private var isConverting: Bool {
        if case .running = state.conversionState { return true }
        return false
    }

    private var upcomingMeetingMinutes: Int? {
        guard state.calendarAuthorized else { return nil }
        let now = Date()
        for ev in state.events where !ev.isAllDay {
            let mins = Int((ev.startDate.timeIntervalSince(now) / 60.0).rounded(.up))
            if mins >= 0 && mins <= 10 { return mins }
        }
        return nil
    }

    private var wingExtra: CGFloat {
        guard state.mode == .closed else { return 0 }
        if isConverting { return 92 }
        if state.focusRunning { return 96 }
        if state.aiSessions.contains(where: \.isActive) { return 74 }
        if upcomingMeetingMinutes != nil { return 82 }
        if state.nowPlaying.isPlaying { return 84 }
        if !state.shelfItems.isEmpty { return 58 }
        if standbyMode != .minimal { return 96 }
        return 0
    }

    private var targetSize: CGSize {
        switch state.mode {
        case .closed:
            // Ears extend outside the body width so compact content is never squeezed.
            return CGSize(width: state.geometry.notchWidth + wingExtra + topRadius * 2, height: state.geometry.notchHeight)
        case .batteryPeek:
            return CGSize(width: state.geometry.notchWidth + 160, height: state.geometry.notchHeight)
        case .hudPeek:
            if hudStyle == .compactWing {
                return CGSize(width: state.geometry.notchWidth + 174, height: state.geometry.notchHeight)
            }
            return CGSize(width: max(300, state.geometry.notchWidth + 132), height: state.geometry.notchHeight + 36)
        case .notificationPeek:
            return CGSize(width: max(320, state.geometry.notchWidth + 186), height: state.geometry.notchHeight + 48)
        case .open:
            let baseW: CGFloat
            let baseH: CGFloat
            if state.showControlsOverlay {
                baseW = max(customExpandedW, 560)
                baseH = max(customExpandedH, 196)
            } else if state.activeTab == .nook {
                baseW = NotchPreferences.nookContentWidth(maxScreenWidth: state.geometry.screenFrame.width)
                baseH = max(customExpandedH, 190)
            } else if state.activeTab == .home {
                baseW = min(max(customExpandedW, 400), 440)
                baseH = 186
            } else if state.activeTab == .clipboard || (state.activeTab == .shelf && state.trayListMode) {
                baseW = min(max(customExpandedW, 400), 440)
                baseH = 320
            } else if state.activeTab == .typewriter {
                baseW = max(customExpandedW, 580)
                baseH = 264
            } else if state.activeTab == .countdowns || state.activeTab == .more {
                baseW = max(customExpandedW, 620)
                baseH = 232
            } else {
                baseW = max(customExpandedW, 680)
                baseH = max(customExpandedH, 212)
            }
            return CGSize(width: baseW, height: state.showMirror ? max(baseH, 224) : baseH)
        }
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color.clear
            VStack(spacing: 6) {
                HStack(spacing: 8) {
                    if state.mode == .closed, let mins = upcomingMeetingMinutes {
                        satelliteBubble(symbol: "calendar", tint: Color(red: 0.98, green: 0.42, blue: 0.38), progress: max(0.1, Double(10 - mins) / 10.0))
                    }

                    ZStack(alignment: .top) {
                        let shape = NotchShape(topCornerRadius: topRadius, bottomCornerRadius: bottomRadius)
                        NotchSurfaceBackground(
                            shape: shape,
                            mode: state.mode,
                            style: surfaceStyle,
                            theme: theme,
                            opacity: bgOpacity,
                            ambientAccent: (state.activeTab == .home || state.activeTab == .nook) && state.nowPlaying.hasTrack
                                ? state.artworkAccent
                                : theme.defaultAccent,
                            isDropHighlighted: state.isFileDragHovering || state.isDropTargeted || state.isAirDropTargeted
                        )

                        Group {
                            switch state.mode {
                            case .closed:
                                closedContent
                            case .batteryPeek:
                                batteryPeekContent
                            case .hudPeek:
                                hudPeekContent
                            case .notificationPeek:
                                notificationPeekContent
                            case .open:
                                openContent
                                    .transition(.opacity.combined(with: .scale(scale: 0.86, anchor: .top)))
                            }
                        }
                        .clipShape(shape)
                    }
                    .frame(width: targetSize.width, height: targetSize.height)

                    if state.mode == .closed && state.focusRunning {
                        let total = max(1, state.focusTotal)
                        satelliteBubble(symbol: "timer", tint: Color(red: 0.96, green: 0.64, blue: 0.22), progress: 1.0 - Double(state.focusRemaining) / Double(total))
                    }
                }

                // Detached floating pill dock (Images 3, 4, 5)
                if state.mode == .open {
                    NotchDockBar(
                        state: state,
                        surfaceStyle: surfaceStyle,
                        onSelectTab: { tab in
                            withAnimation(openSpring) {
                                state.showControlsOverlay = false
                                state.activeTab = tab
                                if tab == .calendar { calendar.refresh(dayOffset: state.selectedDayOffset) }
                                if tab == .ai { ai.refresh() }
                            }
                            NotchSharePicker.performHaptic()
                        },
                        onToggleControls: {
                            withAnimation(openSpring) {
                                state.volumeLevel = SystemAudioControl.getVolume()
                                state.isMuted = SystemAudioControl.isMuted()
                                state.brightnessLevel = SystemBrightnessControl.getBrightness()
                                state.showControlsOverlay.toggle()
                            }
                            NotchSharePicker.performHaptic()
                        }
                    )
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .onHover { hovering in
                state.isHovered = hovering
                onHoverChange(hovering)
            }
            .onDrop(of: [.fileURL], isTargeted: $state.isDropTargeted) { providers in
                loadDroppedURLs(providers) { urls in
                    for u in urls where !state.shelfItems.contains(u) { state.shelfItems.insert(u, at: 0) }
                    state.activeTab = .shelf
                    state.showControlsOverlay = false
                    state.isFileDragHovering = false
                    NotchSharePicker.performHaptic()
                }
                return true
            }
            .animation(state.mode == .open ? MotionTokens.open : MotionTokens.close, value: state.mode)
            .animation(MotionTokens.switchModule, value: state.activeTab)
            .animation(MotionTokens.switchModule, value: state.showControlsOverlay)
            .animation(MotionTokens.compactActivity, value: state.nowPlaying.isPlaying)
            .animation(MotionTokens.compactActivity, value: state.focusRunning)
            .onChange(of: state.mode) { _, next in
                if next != .open { state.showControlsOverlay = false }
            }
            .onChange(of: state.activeTab) { _, _ in
                if state.mode == .open { AppDelegate.shared?.notch.syncPanelFrame() }
            }
            .onChange(of: state.trayListMode) { _, _ in
                if state.mode == .open { AppDelegate.shared?.notch.syncPanelFrame() }
            }
            .onChange(of: state.showMirror) { _, _ in
                if state.mode == .open { AppDelegate.shared?.notch.syncPanelFrame() }
            }
            .onChange(of: state.showControlsOverlay) { _, _ in
                if state.mode == .open { AppDelegate.shared?.notch.syncPanelFrame() }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    // MARK: - Satellite Live Activity Bubble (Image 14)

    private func satelliteBubble(symbol: String, tint: Color, progress: Double) -> some View {
        ZStack {
            Circle().fill(Color.black)
            Circle()
                .stroke(tint.opacity(0.28), lineWidth: 2.2)
            Circle()
                .trim(from: 0, to: min(1, max(0.05, progress)))
                .stroke(tint, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(tint)
        }
        .frame(width: state.geometry.notchHeight - 4, height: state.geometry.notchHeight - 4)
        .shadow(color: .black.opacity(0.45), radius: 4, y: 2)
    }

    // MARK: - Closed Live Activities Wings

    private var closedContent: some View {
        HStack(spacing: 0) {
            if case .running(_, _, let progress) = state.conversionState {
                ProgressView(value: progress)
                    .progressViewStyle(.circular)
                    .controlSize(.mini)
                    .tint(.cyan)
                    .padding(.leading, 14)
                Spacer(minLength: max(40, state.geometry.notchWidth - 22))
                Text("\(Int((progress * 100).rounded()))%")
                    .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.cyan)
                    .padding(.trailing, 14)
            } else if state.focusRunning {
                let total = max(1, state.focusTotal)
                let progress = 1.0 - Double(state.focusRemaining) / Double(total)
                ZStack {
                    Circle().stroke(Color(red: 0.96, green: 0.64, blue: 0.22).opacity(0.28), lineWidth: 2)
                    Circle()
                        .trim(from: 0, to: min(1, max(0.04, progress)))
                        .stroke(Color(red: 0.96, green: 0.64, blue: 0.22), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: 14, height: 14)
                .padding(.leading, 14)
                Spacer(minLength: max(40, state.geometry.notchWidth - 22))
                Text(formatClock(Double(state.focusRemaining)))
                    .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.trailing, 14)
            } else if state.aiSessions.contains(where: \.isActive) {
                Circle()
                    .fill(Color.green)
                    .frame(width: 7, height: 7)
                    .padding(.leading, 16)
                Spacer(minLength: max(40, state.geometry.notchWidth - 22))
                Text("AI")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(.green)
                    .padding(.trailing, 16)
            } else if let mins = upcomingMeetingMinutes {
                Image(systemName: "video.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.green)
                    .padding(.leading, 14)
                Spacer(minLength: max(40, state.geometry.notchWidth - 22))
                Text(mins == 0 ? "NOW" : "\(mins)m")
                    .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.green)
                    .padding(.trailing, 14)
            } else if state.nowPlaying.isPlaying {
                Group {
                    if let art = state.artwork {
                        Image(nsImage: art)
                            .resizable().scaledToFill()
                            .frame(width: 18, height: 18)
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    } else {
                        Image(systemName: "waveform")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(state.artworkAccent)
                    }
                }
                .frame(width: 34, alignment: .leading)
                .padding(.leading, 14)

                Spacer(minLength: max(40, state.geometry.notchWidth - 22))

                CuteWaveformBars(active: true, color: state.artworkAccent)
                    .frame(width: 24, height: 13)
                    .padding(.trailing, 14)
            } else if !state.shelfItems.isEmpty {
                Image(systemName: "tray.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(.leading, 14)
                Spacer(minLength: max(40, state.geometry.notchWidth - 22))
                Text("\(state.shelfItems.count)")
                    .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.black)
                    .padding(.horizontal, 5).padding(.vertical, 1)
                    .background(Color.white.opacity(0.92), in: Capsule())
                    .padding(.trailing, 14)
            } else if standbyMode != .minimal {
                standbyWingContent
            } else {
                Spacer()
            }
        }
        .frame(height: state.geometry.notchHeight)
    }

    @ViewBuilder
    private var standbyWingContent: some View {
        switch standbyMode {
        case .minimal:
            Spacer()
        case .clock:
            TimelineView(.periodic(from: .now, by: 30)) { ctx in
                Image(systemName: "clock")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.cyan)
                    .padding(.leading, 14)
                Spacer(minLength: max(40, state.geometry.notchWidth - 22))
                Text(ctx.date, format: .dateTime.hour().minute())
                    .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.trailing, 14)
            }
        case .battery:
            Image(systemName: state.battery.isCharging ? "bolt.fill" : "battery.75")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(state.battery.isCharging ? .green : .white.opacity(0.85))
                .padding(.leading, 14)
            Spacer(minLength: max(40, state.geometry.notchWidth - 22))
            Text("\(state.battery.percent)%")
                .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(.white)
                .padding(.trailing, 14)
        case .cpu:
            Image(systemName: "cpu")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.cyan)
                .padding(.leading, 14)
            Spacer(minLength: max(40, state.geometry.notchWidth - 22))
            Text("\(Int(state.telemetry.cpuPercent))%")
                .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(.white)
                .padding(.trailing, 14)
        case .ticker:
            Image(systemName: "chart.line.uptrend.xyaxis")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.green)
                .padding(.leading, 14)
            Spacer(minLength: max(40, state.geometry.notchWidth - 22))
            Text(pinnedTicker)
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .foregroundStyle(.white)
                .lineLimit(1)
                .padding(.trailing, 14)
        }
    }

    // MARK: - Battery Charging Peek

    private var batteryPeekContent: some View {
        HStack {
            HStack(spacing: 5) {
                Image(systemName: state.battery.isPluggedIn ? "bolt.fill" : "battery.50")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(state.battery.isPluggedIn ? .green : .orange)
                Text(state.battery.isPluggedIn ? "CHARGING" : "BATTERY")
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.9))
            }
            .padding(.leading, 18)
            Spacer()
            Text("\(state.battery.percent)%")
                .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(state.battery.isPluggedIn ? .green : .white)
                .padding(.trailing, 18)
        }
        .frame(height: state.geometry.notchHeight)
    }

    // MARK: - Instant Notification Peek (Track change, AI finished, Unlock greeting)

    @ViewBuilder
    private var notificationPeekContent: some View {
        if let peek = state.notificationPeek {
            Button {
                onOpenNotification(peek)
            } label: {
                HStack(spacing: 10) {
                    if let art = peek.artwork {
                        Image(nsImage: art)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 26, height: 26)
                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    } else if peek.symbol == "drop.fill" || peek.symbol == "eye.fill" || peek.symbol == "figure.mind.and.body" {
                        let emoji = peek.symbol == "drop.fill" ? "💧" : (peek.symbol == "eye.fill" ? "👀" : "🧘")
                        Text(emoji)
                            .font(.system(size: 16))
                            .frame(width: 26, height: 26)
                            .background(peek.tint.opacity(0.18), in: Circle())
                            .phaseAnimator([false, true]) { view, up in
                                view.offset(y: up ? -2.5 : 1.5).scaleEffect(up ? 1.12 : 0.96)
                            } animation: { _ in .spring(response: 0.45, dampingFraction: 0.55) }
                    } else {
                        Image(systemName: peek.symbol)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(peek.tint)
                            .frame(width: 24, height: 24)
                            .background(peek.tint.opacity(0.18), in: Circle())
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        if peek.title == "hello" {
                            Text("hello")
                                .font(.system(size: 22, weight: .semibold, design: .serif))
                                .italic()
                                .foregroundStyle(
                                    LinearGradient(
                                        colors: [.white, Color(red: 0.62, green: 0.72, blue: 1.0)],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                        } else {
                            HStack(spacing: 5) {
                                Text(peek.title)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                if peek.aiSessionID != nil {
                                    HStack(spacing: 3) {
                                        Circle().fill(Color(red: 1.0, green: 0.24, blue: 0.50)).frame(width: 5, height: 5)
                                        Text("Needs you")
                                            .font(.system(size: 8.5, weight: .bold))
                                            .foregroundStyle(Color(red: 1.0, green: 0.36, blue: 0.58))
                                    }
                                    .padding(.horizontal, 5).padding(.vertical, 1.5)
                                    .background(Color(red: 1.0, green: 0.24, blue: 0.50).opacity(0.16), in: Capsule())
                                }
                            }
                        }
                        if !peek.subtitle.isEmpty {
                            Text(peek.subtitle)
                                .font(.system(size: 9.5))
                                .foregroundStyle(.white.opacity(0.60))
                                .lineLimit(1)
                        }
                    }
                    Spacer()
                    if let badge = peek.badgeValue {
                        ZStack {
                            Circle().stroke(peek.tint.opacity(0.24), lineWidth: 2.8)
                            Circle()
                                .trim(from: 0, to: min(1, max(0.05, Double(badge) / 100.0)))
                                .stroke(peek.tint, style: StrokeStyle(lineWidth: 2.8, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                            Text("\(badge)")
                                .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(peek.tint)
                        }
                        .frame(width: 28, height: 28)
                    } else {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white.opacity(0.38))
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, state.geometry.notchHeight + 4)
                .padding(.bottom, 10)
                .frame(maxHeight: .infinity, alignment: .center)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Customizable Volume & Brightness HUD Peek

    private var hudPeekContent: some View {
        let barColor: Color = hudStyle == .accentGlow ? theme.defaultAccent : .white
        let percent = Int((state.hud.value * 100).rounded())

        return Group {
            if hudStyle == .compactWing {
                HStack {
                    Image(systemName: state.hud.symbol)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(barColor)
                        .padding(.leading, 16)
                    Spacer()
                    Text("\(percent)%")
                        .font(.system(size: 10.5, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.9))
                        .padding(.trailing, 16)
                }
                .frame(height: state.geometry.notchHeight)
            } else {
                // NotchView-inspired segmented vertical tick-bar level meter
                let barCount = 24
                let filledCount = Int((min(1, max(0, state.hud.value)) * Double(barCount)).rounded())
                VStack(spacing: 5) {
                    Spacer().frame(height: state.geometry.notchHeight - 2)
                    HStack {
                        Image(systemName: state.hud.symbol)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.white)
                        Spacer()
                        Text("\(percent)%")
                            .font(.system(size: 10.5, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(.white.opacity(0.92))
                    }
                    HStack(spacing: 3) {
                        ForEach(0..<barCount, id: \.self) { i in
                            let filled = i < filledCount
                            let t = Double(i) / Double(max(1, barCount - 1))
                            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                .fill(
                                    filled
                                    ? (hudStyle == .accentGlow ? barColor : Color(red: 1.0, green: 0.98 - t * 0.25, blue: 0.95 - t * 0.65))
                                    : Color.white.opacity(0.16)
                                )
                                .frame(maxWidth: .infinity)
                                .frame(height: filled ? 11 : 9)
                        }
                    }
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 10)
            }
        }
    }

    // MARK: - Expanded Surface Content

    private var openContent: some View {
        VStack(spacing: 0) {
            // Subtle top utility strip (kept ultra-minimal because navigation moved to the floating bottom dock!)
            HStack(spacing: 6) {
                if state.activeTab != .home && !state.showControlsOverlay {
                    HStack(spacing: 6) {
                        Image(systemName: state.activeTab.symbol)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.55))
                        Text(state.activeTab.rawValue)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.68))
                    }
                }
                Spacer()
                HStack(spacing: 5) {
                    // Circle-to-Ask (HeyPebble-style screen lasso)
                    Button {
                        NotchCircleAskController.shared.start()
                        NotchSharePicker.performHaptic()
                    } label: {
                        Image(systemName: "circle.dashed")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.cyan.opacity(0.88))
                            .frame(width: 22, height: 22)
                            .background(Color.cyan.opacity(0.10), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Circle to Ask")

                    // Quick Solid / Liquid Glass toggle
                    Button {
                        let next: NotchSurfaceStyle = surfaceStyle == .solid ? .liquidGlass : .solid
                        UserDefaults.standard.set(next.rawValue, forKey: "notchSurfaceStyle")
                        state.themeVersion += 1
                        NotchSharePicker.performHaptic()
                    } label: {
                        Image(systemName: surfaceStyle == .liquidGlass ? "drop.fill" : "drop")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(surfaceStyle == .liquidGlass ? .cyan : .white.opacity(0.55))
                            .frame(width: 22, height: 22)
                            .background(Color.white.opacity(0.06), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help(surfaceStyle == .liquidGlass ? "Switch to Solid" : "Switch to Liquid Glass")

                    Button {
                        withAnimation(openSpring) { state.showMirror.toggle() }
                    } label: {
                        Image(systemName: state.showMirror ? "video.fill" : "video")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(state.showMirror ? .green : .white.opacity(0.55))
                            .frame(width: 22, height: 22)
                            .background(state.showMirror ? Color.green.opacity(0.16) : Color.white.opacity(0.06), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Toggle Mirror")

                    Button {
                        state.activeTab = .nook
                        NotchWidgetGalleryController.shared.open(state: state)
                    } label: {
                        Image(systemName: "square.grid.2x2")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.55))
                            .frame(width: 22, height: 22)
                            .background(Color.white.opacity(0.06), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Widget Gallery")

                    Button {
                        onCollapse()
                        AppDelegate.shared?.showSettings(nil)
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.55))
                            .frame(width: 22, height: 22)
                            .background(Color.white.opacity(0.06), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Notch settings")
                }
            }
            .padding(.horizontal, max(28, topRadius + 14))
            .padding(.top, max(8, state.geometry.notchHeight - 20))
            .frame(height: max(32, state.geometry.notchHeight + 4))

            // Main content area + optional Mirror preview
            HStack(spacing: 14) {
                Group {
                    if state.showControlsOverlay {
                        quickControlsOverlayView
                            .transition(.opacity.combined(with: .scale(scale: 0.98)))
                    } else {
                        switch state.activeTab {
                        case .nook:
                            NotchHomeDashboardView(
                                state: state,
                                media: media,
                                onToggleFocus: onToggleFocus,
                                onFocusTextField: onFocusTextField
                            )
                        case .home:
                            NotchMediaPlayerView(state: state, media: media)
                        case .ai:
                            NotchAISessionsView(
                                state: state,
                                monitor: ai,
                                onFocusTextField: onFocusTextField
                            )
                        case .calendar:
                            NotchCalendarView(state: state, calendar: calendar)
                        case .countdowns:
                            NotchCountdownsView(onFocusTextField: onFocusTextField)
                        case .finance:
                            NotchFinanceView(onFocusTextField: onFocusTextField)
                        case .shelf:
                            NotchTrayView(state: state, converter: converter, onCollapse: onCollapse)
                        case .clipboard:
                            clipboardTabView
                        case .typewriter:
                            NotchTypewriterView(onFocusTextField: onFocusTextField)
                        case .tools:
                            quickToolsTabView
                        case .more:
                            NotchNotchPlusToolsView(onFocusTextField: onFocusTextField)
                        case .system:
                            pulseSystemTabView
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if state.showMirror {
                    MirrorTileButton(onPopOut: {
                        state.showMirror = false
                        onCollapse()
                        MirrorWindowController.shared.open()
                    })
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            .padding(.horizontal, max(28, topRadius + 14))
            .padding(.bottom, 14)
            .padding(.top, 4)
            .frame(maxHeight: .infinity)
        }
        .foregroundStyle(.white)
    }

    // MARK: - Sound & Display Quick Overlay

    private var quickControlsOverlayView: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("SOUND & DISPLAY")
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.45))
                Spacer()
                Button {
                    withAnimation(openSpring) { state.showControlsOverlay = false }
                } label: {
                    Text("Done")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.75))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.white.opacity(0.08), in: Capsule())
                }
                .buttonStyle(.plain)
            }

            VStack(spacing: 6) {
                volumeControlBar
                brightnessControlBar
            }
            .frame(maxHeight: .infinity, alignment: .center)
        }
    }

    // MARK: - Clipboard Tab

    private var clipboardTabView: some View {
        Group {
            if model.history.items.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 22))
                        .foregroundStyle(.white.opacity(0.35))
                    Text("Clipboard is empty")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.55))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 6) {
                    HStack {
                        Text("\(model.history.items.count) items")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.45))
                        Spacer()
                        Button {
                            model.clearHistory()
                            NotchSharePicker.performHaptic()
                            AppDelegate.shared?.showToast("Clipboard history cleared", isError: false)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "trash")
                                    .font(.system(size: 9.5, weight: .semibold))
                                Text("Clear All")
                                    .font(.system(size: 10, weight: .semibold))
                            }
                            .foregroundStyle(.red.opacity(0.88))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(Color.red.opacity(0.12), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .help("Delete all clipboard history")
                    }
                    .padding(.horizontal, 2)

                    ScrollView(.vertical, showsIndicators: false) {
                        let pinned = NotchPreferences.pinnedClipIDs
                        let sortedClips = Array(model.history.items.prefix(30)).sorted { a, b in
                            let pa = pinned.contains(a.id.uuidString)
                            let pb = pinned.contains(b.id.uuidString)
                            return pa && !pb
                        }
                        VStack(spacing: 6) {
                            ForEach(sortedClips) { clip in
                                let isPinned = pinned.contains(clip.id.uuidString)
                                Button {
                                    AppDelegate.shared?.writeClipboard(clip, plain: false)
                                    AppDelegate.shared?.showToast("Copied to clipboard", isError: false)
                                    NotchSharePicker.performHaptic()
                                } label: {
                                    HStack(spacing: 10) {
                                        if clip.kind == .image {
                                            BlobThumb(clip: clip)
                                                .scaledToFill()
                                                .frame(width: 34, height: 34)
                                                .background(Color.white.opacity(0.08))
                                                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                        } else {
                                            Image(systemName: kindSymbol(clip.kind))
                                                .font(.system(size: 11, weight: .semibold))
                                                .foregroundStyle(.white.opacity(0.65))
                                                .frame(width: 24, height: 24)
                                                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                        }
                                        VStack(alignment: .leading, spacing: 1.5) {
                                            Text(displayTitle(clip))
                                                .font(.system(size: 11.5, weight: .medium))
                                                .foregroundStyle(.white.opacity(0.92))
                                                .lineLimit(2)
                                            Text(clip.kind.rawValue.capitalized)
                                                .font(.system(size: 9.5))
                                                .foregroundStyle(.white.opacity(0.42))
                                        }
                                        Spacer(minLength: 4)
                                        Button {
                                            NotchPreferences.togglePinClip(clip.id.uuidString)
                                            state.themeVersion += 1
                                            NotchSharePicker.performHaptic()
                                        } label: {
                                            Image(systemName: isPinned ? "pin.fill" : "pin")
                                                .font(.system(size: 9.5))
                                                .foregroundStyle(isPinned ? .orange : .white.opacity(0.32))
                                        }
                                        .buttonStyle(.plain)

                                        Button {
                                            model.removeClip(id: clip.id)
                                            NotchSharePicker.performHaptic()
                                        } label: {
                                            Image(systemName: "trash")
                                                .font(.system(size: 9.5))
                                                .foregroundStyle(.white.opacity(0.32))
                                        }
                                        .buttonStyle(.plain)
                                        .help("Delete clip")
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .background(Color.white.opacity(isPinned ? 0.09 : 0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(isPinned ? 0.16 : 0.07), lineWidth: 0.6))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Quick Tools Hub (Images 3, 7, 11, 12)

    private var quickToolsTabView: some View {
        Group {
            switch toolsSubpage {
            case .grid:
                NotchAppGridView(
                    onSelectTab: { tab in
                        toolsSubpage = .grid
                        onExpandTab(tab)
                    },
                    onOpenMixer: {
                        withAnimation(openSpring) { toolsSubpage = .mixer }
                    },
                    onOpenStorage: {
                        withAnimation(openSpring) { toolsSubpage = .storage }
                    },
                    onToggleMirror: {
                        withAnimation(openSpring) { state.showMirror.toggle() }
                    },
                    onOpenPalette: {
                        onCollapse()
                        NotchCommandPaletteController.shared.show()
                    }
                )
            case .mixer:
                NotchMixerView(state: state) {
                    withAnimation(openSpring) { toolsSubpage = .grid }
                }
            case .storage:
                NotchStorageView {
                    withAnimation(openSpring) { toolsSubpage = .grid }
                }
            }
        }
    }

    // MARK: - Pulse (System Analytics — Image 2)

    private var pulseSystemTabView: some View {
        NotchSystemAnalyticsView(state: state)
    }

    // MARK: - Shared Controls

    private var volumeSymbol: String {
        if state.isMuted || state.volumeLevel <= 0.01 { return "speaker.slash.fill" }
        if state.volumeLevel < 0.45 { return "speaker.wave.1.fill" }
        return "speaker.wave.2.fill"
    }

    private var brightnessSymbol: String {
        state.brightnessLevel < 0.35 ? "sun.min.fill" : "sun.max.fill"
    }

    private var volumeControlBar: some View {
        NotchLevelBar(
            icon: volumeSymbol,
            label: "Mute / Unmute",
            value: Binding(
                get: { state.volumeLevel },
                set: { val in
                    state.volumeLevel = val
                    state.isMuted = (val <= 0.01)
                    SystemAudioControl.setVolume(val)
                }
            ),
            isDimmed: state.isMuted || state.volumeLevel <= 0.01,
            onIconTap: {
                let muted = SystemAudioControl.toggleMute()
                state.isMuted = muted
                if !muted { state.volumeLevel = SystemAudioControl.getVolume() }
            }
        )
    }

    @ViewBuilder
    private var brightnessControlBar: some View {
        if SystemBrightnessControl.isSliderAvailable {
            NotchLevelBar(
                icon: brightnessSymbol,
                label: "Brightness",
                value: Binding(
                    get: { state.brightnessLevel },
                    set: { val in
                        state.brightnessLevel = val
                        SystemBrightnessControl.setBrightness(val)
                    }
                )
            )
        } else {
            HStack(spacing: 8) {
                Image(systemName: brightnessSymbol)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.82))
                Spacer()
                Button { SystemBrightnessControl.stepDown() } label: {
                    Image(systemName: "minus").font(.system(size: 10, weight: .semibold))
                        .frame(width: 24, height: 20).background(Color.white.opacity(0.08), in: Capsule())
                }.buttonStyle(.plain)
                Button { SystemBrightnessControl.stepUp() } label: {
                    Image(systemName: "plus").font(.system(size: 10, weight: .semibold))
                        .frame(width: 24, height: 20).background(Color.white.opacity(0.08), in: Capsule())
                }.buttonStyle(.plain)
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.07), lineWidth: 0.6))
        }
    }

    private func telemetryCard(_ title: String, value: String, frac: Double, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.system(size: 8.5, weight: .bold, design: .monospaced)).foregroundStyle(.white.opacity(0.45))
            Text(value).font(.system(size: 13.5, weight: .bold, design: .rounded).monospacedDigit())
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.12))
                    Capsule().fill(tint).frame(width: max(4, geo.size.width * min(1, max(0, frac))))
                }
            }.frame(height: 4)
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6))
    }

    private func notchToolTile(_ title: String, _ symbol: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 15, weight: .semibold)).foregroundStyle(color)
                Text(title).font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.9))
            }
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.07), lineWidth: 0.6))
        }
        .buttonStyle(.plain)
    }

    private func formatClock(_ sec: Double) -> String {
        let s = max(0, Int(sec))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

private struct MirrorTileButton: View {
    var onPopOut: () -> Void
    @State private var hover = false

    var body: some View {
        VStack(spacing: 4) {
            ZStack(alignment: .topTrailing) {
                NotchMirrorView()
                    .frame(width: 136, height: 118)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(hover ? Color.cyan : Color.white.opacity(0.18), lineWidth: hover ? 1.4 : 0.8))
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(5)
                    .background(.black.opacity(0.65), in: Circle())
                    .padding(6)
                    .opacity(hover ? 1 : 0.55)
            }
            Text(hover ? "Click to expand" : "Mirror")
                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(hover ? .cyan : .white.opacity(0.5))
        }
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture(perform: onPopOut)
    }
}
