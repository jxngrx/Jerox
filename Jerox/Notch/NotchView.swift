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
    var onRefreshYouTube: () -> Void
    var onOpenNotification: (NotchNotificationPeek) -> Void

    private enum ToolsSubpage {
        case grid, mixer, storage
    }

    @State private var toolsSubpage: ToolsSubpage = .grid
    @AppStorage("jeroxPinnedTicker") private var pinnedTicker = "AAPL"
    private var standbyMode: NotchStandbyMode {
        _ = state.themeVersion
        return NotchPreferences.standbyMode
    }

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

    /// With Reduce Motion nothing changes size on screen: each new shell fades in over the old one.
    private var fadeIdentity: String {
        guard MotionTokens.shouldReduceMotion else { return "moving" }
        return state.mode == .open ? "open-\(state.activeTab)-\(state.showControlsOverlay)" : "\(state.mode)"
    }

    private var contentTransition: AnyTransition {
        MotionTokens.shouldReduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.94, anchor: .top))
    }

    var body: some View {
        let layout = state.layout
        ZStack(alignment: .top) {
            Color.clear
            ZStack(alignment: .top) {
                VStack(spacing: NotchLayout.dockGap) {
                    shell(layout)
                    if state.mode == .open {
                        dock
                            .transition(MotionTokens.shouldReduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                    }
                }
                .id(fadeIdentity)
                .transition(.opacity)
            }
            .onHover { hovering in
                state.isHovered = hovering
                onHoverChange(hovering)
            }
            .onDrop(of: [.fileURL], isTargeted: $state.isDropTargeted) { providers in
                loadDroppedURLs(providers) { urls in
                    for u in urls where !state.shelfItems.contains(u) { state.shelfItems.insert(u, at: 0) }
                    withAnimation(MotionTokens.switchModule) {
                        state.activeTab = .shelf
                        state.showControlsOverlay = false
                    }
                    state.isFileDragHovering = false
                    NotchSharePicker.performHaptic()
                }
                return true
            }
            // Mode and tab changes are animated where they happen, with one spring from MotionTokens.
            // Activities arrive from several monitors, so their one spring lives here.
            .animation(MotionTokens.compactActivity, value: state.closedWing)
            .onChange(of: state.mode) { _, next in
                if next != .open { state.showControlsOverlay = false }
            }
            .onChange(of: layout) { _, _ in AppDelegate.shared?.notch.updateMousePassthrough() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// The shell and its mask animate. The content inside is laid out once, at its final size, and only fades and scales.
    private func shell(_ layout: NotchLayout) -> some View {
        let shape = NotchShape(topCornerRadius: topRadius, bottomCornerRadius: bottomRadius)
        let size = layout.size
        return ZStack(alignment: .top) {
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

            ZStack(alignment: .top) {
                switch state.mode {
                case .closed:
                    closedContent.frame(width: size.width, height: size.height)
                case .batteryPeek:
                    batteryPeekContent.frame(width: size.width, height: size.height)
                case .hudPeek:
                    hudPeekContent.frame(width: size.width, height: size.height)
                case .notificationPeek:
                    notificationPeekContent.frame(width: size.width, height: size.height)
                case .open:
                    EmptyView()
                }
                ForEach(state.mountedPages, id: \.self) { page in
                    let shown = state.mode == .open && page == state.page
                    let pageSize = state.size(of: page)
                    openContent(page)
                        .frame(width: pageSize.width, height: pageSize.height)
                        // Not 0: SwiftUI skips drawing fully transparent views, and drawing early is the point.
                        .opacity(shown ? 1 : 0.01)
                        .scaleEffect(shown || MotionTokens.shouldReduceMotion ? 1 : 0.94, anchor: .top)
                        .allowsHitTesting(shown)
                        .accessibilityHidden(!shown)
                        .transition(.asymmetric(insertion: .identity, removal: contentTransition))
                }
            }
            .frame(width: size.width, height: size.height, alignment: .top)
            .clipShape(shape)
        }
        .frame(width: size.width, height: size.height)
        .overlay(alignment: .trailing) {
            if state.mode == .closed {
                VStack(spacing: 3) { privacyDots }.padding(.trailing, layout.ear + 5)
            }
        }
        // Beside the shell, not in a row with it, so the shell stays centred on the camera housing.
        .overlay(alignment: .leading) {
            if state.mode == .closed, let mins = state.upcomingMeetingMinutes {
                satelliteBubble(symbol: "calendar", tint: Color(red: 0.98, green: 0.42, blue: 0.38), progress: max(0.1, Double(10 - mins) / 10.0))
                    .offset(x: -layout.bubbleSize - NotchLayout.bubbleGap)
            }
        }
        .overlay(alignment: .trailing) {
            if state.mode == .closed && state.focusRunning {
                let total = max(1, state.focusTotal)
                satelliteBubble(symbol: "timer", tint: Color(red: 0.96, green: 0.64, blue: 0.22), progress: 1.0 - Double(state.focusRemaining) / Double(total))
                    .offset(x: layout.bubbleSize + NotchLayout.bubbleGap)
            }
        }
    }

    /// The colours macOS uses: green for the camera, orange for the microphone.
    @ViewBuilder
    private var privacyDots: some View {
        if state.cameraInUse {
            Circle().fill(Color.green).frame(width: 5, height: 5).help("Camera in use").accessibilityLabel("Camera in use")
        }
        if state.micInUse {
            Circle().fill(Color.orange).frame(width: 5, height: 5).help("Microphone in use").accessibilityLabel("Microphone in use")
        }
    }

    private var dock: some View {
        NotchDockBar(
            state: state,
            surfaceStyle: surfaceStyle,
            onSelectTab: { tab in
                AppDelegate.shared?.notch.select(tab)
                NotchSharePicker.performHaptic()
            },
            onToggleControls: {
                state.volumeLevel = SystemAudioControl.getVolume()
                state.isMuted = SystemAudioControl.isMuted()
                state.brightnessLevel = SystemBrightnessControl.getBrightness()
                AppDelegate.shared?.notch.showControls(!state.showControlsOverlay)
                NotchSharePicker.performHaptic()
            }
        )
        .onGeometryChange(for: CGSize.self) { $0.size } action: { state.dockSize = $0 }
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
            } else if let mins = state.upcomingMeetingMinutes {
                Image(systemName: "video.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.green)
                    .padding(.leading, 14)
                Spacer(minLength: max(40, state.geometry.notchWidth - 22))
                Text(mins == 0 ? "Now" : "\(mins)m")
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
            Text(state.battery.hasBattery ? "\(state.battery.percent)%" : "—")
                .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(.white)
                .padding(.trailing, 14)
        case .cpu:
            Image(systemName: "cpu")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.cyan)
                .padding(.leading, 14)
            Spacer(minLength: max(40, state.geometry.notchWidth - 22))
            Text(state.telemetry.cpu.map { "\(Int($0))%" } ?? "—")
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
                Text(state.battery.statusText)
                    .font(.system(size: NotchStyle.caption, weight: .semibold))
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
                            .phaseAnimator(MotionTokens.shouldReduceMotion ? [false] : [false, true]) { view, up in
                                view.offset(y: up ? -2.5 : 1.5).scaleEffect(up ? 1.12 : 0.96)
                            } animation: { _ in MotionTokens.switchModule }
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

    private func openContent(_ page: NotchPage) -> some View {
        VStack(spacing: 0) {
            // Subtle top utility strip (kept ultra-minimal because navigation moved to the floating bottom dock!)
            HStack(spacing: 6) {
                if case .tab(let tab) = page, tab != .home {
                    HStack(spacing: 6) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.55))
                        Text(tab.title)
                            .font(.system(size: NotchStyle.body, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.68))
                    }
                }
                Spacer()
                HStack(spacing: 5) {
                    privacyDots
                    // Circle-to-Ask (HeyPebble-style screen lasso)
                    Button {
                        NotchCircleAskController.shared.start()
                        NotchSharePicker.performHaptic()
                    } label: {
                        Image(systemName: "circle.dashed")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.62))
                            .frame(width: 22, height: 22)
                            .background(Color.white.opacity(0.06), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Circle to ask")
                    .accessibilityLabel("Circle to ask")

                    // Quick Solid / Liquid Glass toggle
                    Button {
                        let next: NotchSurfaceStyle = surfaceStyle == .solid ? .liquidGlass : .solid
                        UserDefaults.standard.set(next.rawValue, forKey: "notchSurfaceStyle")
                        state.themeVersion += 1
                        NotchSharePicker.performHaptic()
                    } label: {
                        Image(systemName: surfaceStyle == .liquidGlass ? "drop.fill" : "drop")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(surfaceStyle == .liquidGlass ? NotchStyle.accent : .white.opacity(0.62))
                            .frame(width: 22, height: 22)
                            .background(Color.white.opacity(0.06), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help(surfaceStyle == .liquidGlass ? "Switch to solid" : "Switch to glass")
                    .accessibilityLabel(surfaceStyle == .liquidGlass ? "Switch to solid" : "Switch to glass")

                    Button {
                        withAnimation(MotionTokens.switchModule) { state.showMirror.toggle() }
                    } label: {
                        Image(systemName: state.showMirror ? "video.fill" : "video")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(state.showMirror ? .green : .white.opacity(0.55))
                            .frame(width: 22, height: 22)
                            .background(state.showMirror ? Color.green.opacity(0.16) : Color.white.opacity(0.06), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Mirror")
                    .accessibilityLabel("Mirror")

                    Button {
                        AppDelegate.shared?.notch.select(.nook)
                        NotchWidgetGalleryController.shared.open(state: state)
                    } label: {
                        Image(systemName: "square.grid.2x2")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.55))
                            .frame(width: 22, height: 22)
                            .background(Color.white.opacity(0.06), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Widget gallery")
                    .accessibilityLabel("Widget gallery")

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
                    .accessibilityLabel("Notch settings")
                }
            }
            .padding(.horizontal, max(28, topRadius + 14))
            .padding(.top, max(8, state.geometry.notchHeight - 20))
            .frame(height: max(32, state.geometry.notchHeight + 4))

            // Main content area + optional Mirror preview
            HStack(spacing: 14) {
                Group {
                    switch page {
                    case .controls:
                        quickControlsOverlayView
                    case .tab(let tab):
                        switch tab {
                        case .nook:
                            NotchHomeDashboardView(
                                state: state,
                                media: media,
                                onToggleFocus: onToggleFocus,
                                onFocusTextField: onFocusTextField,
                                onRefreshYouTube: onRefreshYouTube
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
                Text("Sound and display")
                    .font(.system(size: NotchStyle.title, weight: .semibold))
                    .foregroundStyle(NotchStyle.primary)
                Spacer()
                Button {
                    AppDelegate.shared?.notch.showControls(false)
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
                NotchMessage(symbol: "doc.on.clipboard", title: "Clipboard is empty", detail: "Things you copy appear here.")
            } else {
                VStack(spacing: 6) {
                    HStack {
                        Text(model.history.items.count == 1 ? "1 item" : "\(model.history.items.count) items")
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
                                Text("Clear all")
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
        #if JEROX_HARNESS
        toolsPages.onAppear { toolsSubpage = ["Mixer": .mixer, "Storage": .storage][NotchHarness.page] ?? .grid }
        #else
        toolsPages
        #endif
    }

    private var toolsPages: some View {
        Group {
            switch toolsSubpage {
            case .grid:
                NotchAppGridView(
                    onSelectTab: { tab in
                        toolsSubpage = .grid
                        onExpandTab(tab)
                    },
                    onOpenMixer: {
                        withAnimation(MotionTokens.switchModule) { toolsSubpage = .mixer }
                    },
                    onOpenStorage: {
                        withAnimation(MotionTokens.switchModule) { toolsSubpage = .storage }
                    },
                    onToggleMirror: {
                        withAnimation(MotionTokens.switchModule) { state.showMirror.toggle() }
                    },
                    onOpenPalette: {
                        onCollapse()
                        NotchCommandPaletteController.shared.show()
                    }
                )
            case .mixer:
                NotchMixerView(state: state) {
                    withAnimation(MotionTokens.switchModule) { toolsSubpage = .grid }
                }
            case .storage:
                NotchStorageView {
                    withAnimation(MotionTokens.switchModule) { toolsSubpage = .grid }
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
