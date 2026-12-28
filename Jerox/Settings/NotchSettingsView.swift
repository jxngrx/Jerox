import SwiftUI

/// Settings → Notch. A preview that follows every change, then five short sections made of pictures to tap.
struct NotchSettingsView: SettingsBlocks {
    enum Section: String, CaseIterable, Identifiable {
        case look = "Look", tabs = "Tabs", alerts = "Alerts", control = "Control", size = "Size"
        var id: String { rawValue }
        var symbol: String {
            switch self {
            case .look: "paintpalette.fill"
            case .tabs: "square.grid.2x2.fill"
            case .alerts: "bell.fill"
            case .control: "hand.draw.fill"
            case .size: "arrow.up.left.and.arrow.down.right"
            }
        }
    }
    private enum Demo: String, CaseIterable { case closed = "Closed", alert = "Alert", open = "Open" }

    #if JEROX_HARNESS
    static var harnessSection = Section.look
    @State private var section = harnessSection
    #else
    @State private var section = Section.look
    #endif
    @State private var demo = Demo.open
    @State private var customColor = NotchPreferences.customBGColor()

    @AppStorage("notchEnabled") private var enabled = true
    // Look
    @AppStorage("notchSilhouette") private var silhouette = "notch"
    @AppStorage("notchTheme") private var theme = NotchThemePreset.obsidian
    @AppStorage("notchSurfaceStyle") private var surface = NotchSurfaceStyle.solid
    @AppStorage("notchBGOpacity") private var opacity = 0.96
    @AppStorage("notchAmbientGlow") private var glow = true
    @AppStorage("notchStandbyMode") private var standby = NotchStandbyMode.minimal
    @AppStorage("notchHUDStyle") private var hudStyle = NotchHUDStyle.minimalPill
    @AppStorage("notchAnimationStyle") private var motion = NotchAnimationStyle.fluid
    @AppStorage("notchAnimationSpeed") private var motionSpeed = 1.0
    // Tabs
    @AppStorage("nookShowMedia") private var nookMedia = true
    @AppStorage("nookShowStats") private var nookStats = true
    @AppStorage("nookShowFocus") private var nookFocus = true
    @AppStorage("nookShowTodos") private var nookTodos = true
    @AppStorage("nookAutoDeleteDoneTodos") private var clearDoneTodos = true
    @AppStorage("notchLyricsEnabled") private var lyrics = false
    @AppStorage("notchAIDockMode") private var aiDock = AISessionsDockMode.notch
    // Alerts
    @AppStorage("notchMacNotifications") private var macAlerts = true
    @AppStorage("notchBatteryPeek") private var batteryAlert = true
    @AppStorage("notchTrackPeek") private var trackAlert = true
    @AppStorage("notchHUD") private var volumeAlert = true
    @AppStorage("notchBrightnessHUD") private var brightnessAlert = true
    @AppStorage("notchUnlockPeek") private var unlockAlert = true
    @AppStorage("notchAIAlerts") private var aiAlert = true
    @AppStorage("notchWaterReminder") private var water = true
    @AppStorage(WidgetNumber.waterEvery.key) private var waterMinutes = WidgetNumber.waterEvery.standard
    @AppStorage(WidgetNumber.eyesEvery.key) private var eyesMinutes = WidgetNumber.eyesEvery.standard
    @AppStorage(WidgetNumber.postureEvery.key) private var postureMinutes = WidgetNumber.postureEvery.standard
    @AppStorage("notchEyeBreak") private var eyes = true
    @AppStorage("notchPostureReminder") private var posture = true
    @AppStorage("notchLockScreenPlayer") private var lockPlayer = true
    // Control
    @AppStorage("notchSwipeGestures") private var swipe = true
    @AppStorage("notchHaptics") private var haptics = true
    @AppStorage("notchFollowCursorScreen") private var followScreen = false
    @AppStorage("notchAutoDrag") private var dragOpens = true
    @AppStorage("notchShakePocket") private var shakeOpens = false
    @AppStorage("notchMenuBarHider") private var hideMenuIcons = false
    @AppStorage("notchFocusSyncKeepAwake") private var focusAwake = true
    // Size. The defaults match NotchPreferences.
    @AppStorage("notchSizePreset") private var sizePreset = NotchSizePreset.auto
    @AppStorage("notchWidthAdjust") private var closedWidth = 0.0
    @AppStorage("notchHeightAdjust") private var closedHeight = 0.0
    @AppStorage("notchOffsetX") private var offsetX = 0.0
    @AppStorage("notchOffsetY") private var offsetY = 0.0
    @AppStorage("notchExpandedWidth") private var openWidth = 780.0
    @AppStorage("notchExpandedHeight") private var openHeight = 196.0
    @AppStorage("notchClosedShowEars") private var closedEars = true
    @AppStorage("notchClosedEarSize") private var closedEarSize = 6.0
    @AppStorage("notchClosedBottomRadius") private var closedBottom = 10.0
    @AppStorage("notchExpandedShowEars") private var openEars = true
    @AppStorage("notchTopRadius") private var openTop = 14.0
    @AppStorage("notchBottomRadius") private var openBottom = 26.0

    private var isIsland: Bool { silhouette == "island" }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            preview
            Group {
                SectionBar(selection: $section, items: Section.allCases.map { ($0, $0.rawValue, $0.symbol) })
                switch section {
                case .look: look
                case .tabs: tabs
                case .alerts: alerts
                case .control: control
                case .size: size
                }
            }
            .disabled(!enabled)
            .opacity(enabled ? 1 : 0.45)
        }
        .onChange(of: enabled) { _, on in
            if on, let app = AppDelegate.shared { app.notch.start(model: app.model) } else { AppDelegate.shared?.notch.stop() }
        }
        .onChange(of: refreshToken) { _, _ in AppDelegate.shared?.notch.refreshGeometryAndTheme() }
        .onChange(of: lyrics) { _, on in LyricsService.shared.setOn(on) }
        .onChange(of: hideMenuIcons) { _, on in NotchMenuBarHider.shared.setEnabled(on) }
        .onChange(of: customColor) { _, color in
            NotchPreferences.saveCustomBGColor(color)
            theme = .custom
            AppDelegate.shared?.notch.refreshGeometryAndTheme()
        }
        .onChange(of: section, initial: true) { _, section in
            demo = section == .alerts ? .alert : section == .size ? .closed : .open
        }
    }

    /// Everything the running notch has to redraw for.
    private var refreshToken: String {
        let look: [Any] = [silhouette, theme, surface, opacity, glow, standby, hudStyle]
        let content: [Any] = [nookMedia, nookStats, nookFocus, nookTodos, clearDoneTodos, aiDock]
        let reminders: [Any] = [water, Int(waterMinutes), eyes, Int(eyesMinutes), posture, Int(postureMinutes), followScreen, focusAwake]
        let sizes: [Any] = [sizePreset, closedWidth, closedHeight, offsetX, offsetY, openWidth, openHeight]
        let corners: [Any] = [closedEars, closedEarSize, closedBottom, openEars, openTop, openBottom]
        return (look + content + reminders + sizes + corners).map { "\($0)" }.joined(separator: "|")
    }

    // MARK: Preview

    private var preview: some View {
        VStack(spacing: 12) {
            ZStack(alignment: .top) {
                LinearGradient(colors: [JeroxInk.accent.opacity(0.75), JeroxInk.violet.opacity(0.6), JeroxInk.coral.opacity(0.55)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                Rectangle().fill(.black.opacity(0.22)).frame(height: 20)   // the menu bar
                demoNotch
            }
            .frame(height: 150)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Preview of the notch")

            HStack(spacing: 12) {
                Picker("Preview", selection: $demo) {
                    ForEach(Demo.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                Button("Try it") { AppDelegate.shared?.notch.open() }
                    .controlSize(.small)
                    .disabled(!enabled)
                Spacer()
                Toggle("Use the notch", isOn: $enabled).toggleStyle(.switch).controlSize(.small)
            }
        }
        .padding(12)
        .glassCard(radius: 12, padded: false)
    }

    /// The real shell at about half size when open, so shape, theme, glow and size are what you get.
    private var demoNotch: some View {
        let baseWidth: Double = switch sizePreset {
        case .compact: 158
        case .classic: 216
        case .wide: 256
        case .auto, .custom: 190
        }
        let closed = CGSize(width: max(110, baseWidth + closedWidth) + (standby == .minimal ? 0 : 96), height: max(22, 30 + closedHeight))
        let box: CGSize = switch demo {
        case .closed: closed
        case .alert: CGSize(width: closed.width + 90, height: closed.height)
        case .open: CGSize(width: openWidth * 0.42, height: openHeight * 0.42)
        }
        let top: Double = isIsland ? 0 : demo == .open ? (openEars ? openTop * 0.6 : 0) : (closedEars ? closedEarSize : 0)
        let bottom: Double = demo == .open ? openBottom * 0.6 : demo == .alert ? 14 : closedBottom
        return NotchSurfaceBackground(
            shape: NotchShape(topCornerRadius: top, bottomCornerRadius: bottom),
            mode: demo == .open ? .open : demo == .alert ? .hudPeek : .closed,
            style: surface, theme: theme, opacity: opacity, ambientAccent: theme.defaultAccent, isDropHighlighted: false
        )
        .overlay {
            Group {
                switch demo {
                case .closed: standbyPicture(standby)
                case .alert: hudPicture(hudStyle)
                case .open: openPicture
                }
            }
            .padding(.horizontal, 18)
        }
        .frame(width: box.width, height: box.height)
        .offset(x: offsetX * (demo == .open ? 0.42 : 1), y: max(0, offsetY))
        .animation(MotionTokens.open, value: box)
        .id(glow)   // the shell reads the glow setting itself
    }

    private var openPicture: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 7).fill(theme.defaultAccent.opacity(0.35)).frame(width: 38, height: 38)
                .overlay(Image(systemName: "music.note").foregroundStyle(.white))
            VStack(alignment: .leading, spacing: 6) {
                Capsule().fill(.white.opacity(0.85)).frame(width: 74, height: 6)
                Capsule().fill(.white.opacity(0.4)).frame(width: 48, height: 5)
            }
            Spacer(minLength: 0)
            Image(systemName: "backward.fill"); Image(systemName: "play.fill"); Image(systemName: "forward.fill")
        }
        .font(.system(size: 11))
        .foregroundStyle(.white.opacity(0.85))
    }

    // MARK: Sections

    @ViewBuilder private var look: some View {
        part("Shape") {
            picture("Notch", selected: !isIsland, action: { silhouette = "notch" }) { shapePicture(island: false) }
            picture("Island", selected: isIsland, action: { silhouette = "island" }) { shapePicture(island: true) }
        }
        part("Color", minimum: 64) {
            ForEach(NotchThemePreset.allCases.filter { $0 != .custom }) { preset in
                picture(preset == .aurora ? "Aurora" : preset == .emerald ? "Emerald" : preset.rawValue, selected: theme == preset, action: { theme = preset; demo = .open }) {
                    LinearGradient(colors: [preset.baseColor, preset.surfaceGradientEnd], startPoint: .top, endPoint: .bottom)
                        .overlay(alignment: .bottomTrailing) { Circle().fill(preset.defaultAccent).frame(width: 12, height: 12).padding(6) }
                }
            }
            picture("Custom", selected: theme == .custom, action: { theme = .custom; demo = .open }) {
                customColor.overlay { ColorPicker("Custom color", selection: $customColor, supportsOpacity: false).labelsHidden() }
            }
        }
        part("Finish") {
            ForEach(NotchSurfaceStyle.allCases) { style in
                picture(style == .solid ? "Solid" : "Glass", selected: surface == style, action: { surface = style; demo = .open }) {
                    wallpaper.overlay {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(style == .solid ? AnyShapeStyle(.black) : AnyShapeStyle(.ultraThinMaterial))
                            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(.white.opacity(0.35), lineWidth: 0.8))
                            .padding(.horizontal, 22).padding(.vertical, 14)
                    }
                }
            }
            tile("Edge glow", "light.max", $glow)
        }
        card {
            slider("Opacity", "circle.lefthalf.filled", $opacity, 0.65...1, .open) { "\(Int($0 * 100))%" }
        }
        part("When closed, show", minimum: 92) {
            ForEach(NotchStandbyMode.allCases) { mode in
                let name = switch mode { case .minimal: "Nothing"; case .cpu: "Processor"; case .ticker: "Stock"; default: mode.rawValue }
                picture(name, selected: standby == mode, action: { standby = mode; demo = .closed }) {
                    darkStage { standbyPicture(mode).padding(.horizontal, 10).frame(height: 22).background(.black, in: Capsule()).padding(.horizontal, 6) }
                }
            }
        }
        part("Volume and brightness") {
            ForEach(NotchHUDStyle.allCases) { style in
                picture(style.title, selected: hudStyle == style, action: { hudStyle = style; demo = .alert }) {
                    darkStage { hudPicture(style).padding(.horizontal, 10).frame(height: 24).background(.black, in: Capsule()).padding(.horizontal, 6) }
                }
            }
        }
        part("Motion", minimum: 92) {
            ForEach(NotchAnimationStyle.allCases) { style in
                picture(style == .minimal ? "Calm" : style.rawValue, selected: motion == style, action: { motion = style; replay() }) {
                    MotionCurve(style: style).stroke(JeroxInk.accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .padding(.horizontal, 14).padding(.vertical, 14)
                        .background(JeroxInk.controlBG)
                }
            }
        }
        card {
            slider("Speed", "hare.fill", $motionSpeed, 0.5...1.5, nil) { String(format: "%.1fx", $0) }
        }
    }

    @ViewBuilder private var tabs: some View {
        part("Tabs in the notch") {
            ForEach(NotchModuleRegistry.all.filter { $0.id != "jerox" && ($0.id != "finance" || PackStore.shared.isInstalled("finance")) }) { module in
                tile(module.displayName, module.symbol, moduleSwitch(module.id))
            }
        }
        part("On the Jerox tab") {
            tile("Music", "music.note", $nookMedia)
            tile("Mac status", "gauge.with.dots.needle.50percent", $nookStats)
            tile("Focus timer", "timer", $nookFocus)
            tile("To-dos", "checklist", $nookTodos)
            if nookTodos { tile("Clear done to-dos", "trash.fill", $clearDoneTodos) }
        }
        Button("All widgets…", systemImage: "square.grid.2x2") {
            if let notch = AppDelegate.shared?.notch { NotchWidgetGalleryController.shared.open(state: notch.state) }
        }
        .controlSize(.small)
        part("Music") {
            tile("Synced lyrics", "quote.bubble.fill", $lyrics, help: "Gets lyrics from lrclib.net")
            tile("On the lock screen", "lock.display", $lockPlayer, help: "Shows the player over the lock screen while music plays")
        }
        part("AI sessions appear") {
            picture("In the notch", selected: aiDock == .notch, action: { aiDock = .notch }) {
                wallpaper.overlay(alignment: .top) { aiMark.frame(width: 64, height: 18).background(.black, in: UnevenRoundedRectangle(bottomLeadingRadius: 7, bottomTrailingRadius: 7)) }
            }
            picture("At the screen edge", selected: aiDock == .sideEdge, action: { aiDock = .sideEdge }) {
                wallpaper.overlay(alignment: .trailing) { aiMark.frame(width: 18, height: 40).background(.black, in: UnevenRoundedRectangle(topLeadingRadius: 7, bottomLeadingRadius: 7)) }
            }
        }
    }

    @ViewBuilder private var alerts: some View {
        part("From other apps") {
            tile("All notifications", "bell.badge.fill", $macAlerts, note: "Messages, calls, mail",
                 help: "Shown in the notch one by one instead of at the top right. Needs the Accessibility permission. Texts never leave this Mac.")
        }
        part("Show a short message for") {
            tile("Charging", "bolt.fill", $batteryAlert)
            tile("New song", "music.note", $trackAlert)
            tile("Volume", "speaker.wave.2.fill", $volumeAlert)
            tile("Brightness", "sun.max.fill", $brightnessAlert)
            tile("Unlock", "lock.open.fill", $unlockAlert)
            tile("AI sessions", "sparkles", $aiAlert)
        }
        part("Remind me to") {
            tile("Drink water", "drop.fill", $water, note: "Every \(Int(waterMinutes)) min")
            tile("Rest my eyes", "eye.fill", $eyes, note: "Every \(Int(eyesMinutes)) min")
            tile("Sit up straight", "figure.seated.side", $posture, note: "Every \(Int(postureMinutes)) min")
        }
        card {
            slider("Water every", "drop.fill", $waterMinutes, 10...120, nil) { "\(Int($0)) min" }
                .disabled(!water).opacity(water ? 1 : 0.5)
            slider("Eye rest every", "eye.fill", $eyesMinutes, WidgetNumber.eyesEvery.range, nil) { "\(Int($0)) min" }
                .disabled(!eyes).opacity(eyes ? 1 : 0.5)
            slider("Posture every", "figure.seated.side", $postureMinutes, WidgetNumber.postureEvery.range, nil) { "\(Int($0)) min" }
                .disabled(!posture).opacity(posture ? 1 : 0.5)
        }
        Button("Show a sample reminder") { AppDelegate.shared?.notch.previewWaterReminder() }.controlSize(.small)
    }

    @ViewBuilder private var control: some View {
        part("Touch") {
            tile("Swipe between tabs", "hand.draw.fill", $swipe)
            tile("Trackpad feedback", "waveform", $haptics, help: "You feel a small tap when something happens")
        }
        part("Files: open the tray when I") {
            tile("Drag a file", "arrow.up.doc.fill", $dragOpens)
            tile("Shake a file", "cursorarrow.motionlines", $shakeOpens, help: "Shake the pointer while you drag a file")
        }
        part("Mac") {
            tile("Follow my pointer", "display.2", $followScreen, help: "The notch moves to the screen you are using")
            tile("Hide menu bar icons", "menubar.rectangle", $hideMenuIcons)
            tile("Stay awake in focus", "cup.and.saucer.fill", $focusAwake, help: "Keeps the Mac awake while a focus timer runs")
        }
    }

    @ViewBuilder private var size: some View {
        part("Closed size", minimum: 92) {
            ForEach([(NotchSizePreset.auto, "Auto", 0.0), (.compact, "Small", 34), (.classic, "Medium", 48), (.wide, "Wide", 64)], id: \.0) { preset, name, width in
                picture(name, selected: sizePreset == preset || (preset == .auto && sizePreset == .custom), action: { sizePreset = preset; demo = .closed }) {
                    wallpaper.overlay(alignment: preset == .auto ? .center : .top) {
                        if preset == .auto {
                            Image(systemName: "laptopcomputer").font(.system(size: 24)).foregroundStyle(.white)
                        } else {
                            UnevenRoundedRectangle(bottomLeadingRadius: 6, bottomTrailingRadius: 6).fill(.black).frame(width: width, height: 14)
                        }
                    }
                }
            }
        }
        folded("Fine-tune closed", "rectangle.compress.vertical") {
            slider("Width", "arrow.left.and.right", $closedWidth, -80...120, .closed, points)
            slider("Height", "arrow.up.and.down", $closedHeight, -10...20, .closed, points)
            slider("Left or right", "arrow.left.arrow.right", $offsetX, -60...60, .closed, points)
            slider("Up or down", "arrow.up.arrow.down", $offsetY, -10...16, .closed, points)
        }
        folded("Fine-tune open", "rectangle.expand.vertical") {
            slider("Width", "arrow.left.and.right", $openWidth, 480...1200, .open, points)
            slider("Height", "arrow.up.and.down", $openHeight, 190...320, .open, points)
        }
        folded("Fine-tune corners", "rectangle.roundedtop") {
            if !isIsland {   // the island floats, so it has no top corners to curve
                row("Curved top, closed") { switchToggle($closedEars) }
                if closedEars { slider("Top, closed", "rectangle.roundedtop", $closedEarSize, 0...14, .closed, points) }
                row("Curved top, open") { switchToggle($openEars) }
                if openEars { slider("Top, open", "rectangle.roundedtop", $openTop, 0...24, .open, points) }
            }
            slider("Bottom, closed", "rectangle.roundedbottom", $closedBottom, 4...16, .closed, points)
            slider("Bottom, open", "rectangle.roundedbottom", $openBottom, 10...40, .open, points)
        }
        Button("Reset sizes and corners", systemImage: "arrow.counterclockwise") { NotchPreferences.resetAlignment() }.controlSize(.small)
    }

    // MARK: Pictures

    private var wallpaper: some View {
        LinearGradient(colors: [JeroxInk.accent.opacity(0.8), JeroxInk.violet.opacity(0.7)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private var aiMark: some View {
        Image(systemName: "sparkles").font(.system(size: 9, weight: .bold)).foregroundStyle(.white)
    }

    private func darkStage(@ViewBuilder _ content: () -> some View) -> some View {
        ZStack { JeroxInk.graphite; content() }
    }

    private func shapePicture(island: Bool) -> some View {
        wallpaper.overlay(alignment: .top) {
            if island {
                Capsule().fill(.black).frame(width: 74, height: 18).padding(.top, 9)
            } else {
                NotchShape(topCornerRadius: 6, bottomCornerRadius: 8).fill(.black).frame(width: 90, height: 22)
            }
        }
    }

    @ViewBuilder private func standbyPicture(_ mode: NotchStandbyMode) -> some View {
        let sample: (String, String)? = switch mode {
        case .minimal: nil
        case .clock: ("clock", "9:41")
        case .battery: ("battery.75", "82%")
        case .cpu: ("cpu", "12%")
        case .ticker: ("chart.line.uptrend.xyaxis", "+1.2%")
        }
        HStack(spacing: 4) {
            if let sample {
                Image(systemName: sample.0).foregroundStyle(mode == .ticker ? .green : .cyan)
                Spacer(minLength: 0)
                Text(sample.1).foregroundStyle(.white)
            } else {
                Spacer()
            }
        }
        .font(.system(size: 10, weight: .semibold))
        .lineLimit(1)
    }

    private func hudPicture(_ style: NotchHUDStyle) -> some View {
        HStack {
            Image(systemName: "speaker.wave.2.fill")
            Spacer()
            if style == .compactWing {
                Text("60%")
            } else {
                NotchHUDBar(value: 0.6, tint: style == .accentGlow ? theme.defaultAccent : .white).frame(width: 40)
            }
        }
        .font(.system(size: 11, weight: .semibold)).foregroundStyle(.white)
    }

    /// Closes and opens the preview, so the chosen motion can be seen.
    private func replay() {
        demo = .closed
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { demo = .open }
    }

    // MARK: Building blocks

    private func points(_ value: Double) -> String { "\(Int(value)) pt" }

    private func part(_ title: String, minimum: CGFloat = 120, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 13, weight: .semibold)).accessibilityAddTraits(.isHeader).padding(.horizontal, 4)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: minimum, maximum: 200), spacing: 10)], alignment: .leading, spacing: 10, content: content)
        }
    }

    private func card(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(spacing: 0) { content() }.padding(.bottom, -1).clipped().glassCard(radius: 12, padded: false)
    }

    private func folded(_ title: String, _ symbol: String, @ViewBuilder _ content: @escaping () -> some View) -> some View {
        FoldedCard(title: title, symbol: symbol, content: content)
    }

    private func tile(_ title: String, _ symbol: String, _ isOn: Binding<Bool>, note: String? = nil, help: String = "") -> some View {
        Toggle(isOn: isOn) {
            Image(systemName: symbol).font(.system(size: 20, weight: .medium)).frame(height: 26)
            Text(title).font(.system(size: 12, weight: .medium)).multilineTextAlignment(.center)
            if let note { Text(note).font(.system(size: 10)).foregroundStyle(.secondary) }
        }
        .toggleStyle(TileToggleStyle())
        .help(help)
    }

    private func picture(_ title: String, selected: Bool, action: @escaping () -> Void, @ViewBuilder _ content: () -> some View) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                content()
                    .frame(maxWidth: .infinity).frame(height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(JeroxInk.border, lineWidth: 1))
                    .padding(3)
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(selected ? JeroxInk.accent : .clear, lineWidth: 2))
                Text(title)
                    .font(.system(size: 12, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? JeroxInk.textPrimary : JeroxInk.textSecondary)
                    .lineLimit(1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// `show` is the state of the preview that the slider changes.
    private func slider(_ title: String, _ symbol: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, _ show: Demo?,
                        _ format: @escaping (Double) -> String) -> some View {
        line {
            HStack(spacing: 10) {
                Image(systemName: symbol).foregroundStyle(JeroxInk.accent).frame(width: 20)
                Text(title).frame(width: 110, alignment: .leading)
                Slider(value: value, in: range) { Text(title) } onEditingChanged: { editing in
                    if editing, let show { demo = show }
                }
                .labelsHidden()
                Text(format(value.wrappedValue)).font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 52, alignment: .trailing)
            }
        }
    }

    private func moduleSwitch(_ id: String) -> Binding<Bool> {
        Binding { NotchModuleRegistry.isEnabled(id) } set: { on in
            NotchModuleRegistry.setEnabled(id, on)
            AppDelegate.shared?.notch.state.themeVersion += 1
            moduleChanges += 1
        }
    }
    @State private var moduleChanges = 0   // the registry is plain UserDefaults; this redraws the tiles
}

/// A tile that is on or off: colored with a check mark when on.
private struct TileToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        let on = configuration.isOn
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        Button { configuration.isOn.toggle() } label: {
            VStack(spacing: 5) { configuration.label }
                .foregroundStyle(on ? JeroxInk.textPrimary : JeroxInk.textSecondary)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: 84)
                .background(on ? JeroxInk.accent.opacity(0.16) : JeroxInk.surface, in: shape)
                .overlay(shape.strokeBorder(on ? JeroxInk.accent.opacity(0.7) : JeroxInk.border, lineWidth: 1))
                .overlay(alignment: .topTrailing) {
                    Image(systemName: on ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 13))
                        .foregroundStyle(on ? AnyShapeStyle(JeroxInk.accent) : AnyShapeStyle(.tertiary))
                        .padding(7)
                }
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityValue(on ? "On" : "Off")
    }
}

private struct FoldedCard<Content: View>: View {
    let title: String
    let symbol: String
    @ViewBuilder let content: () -> Content
    #if JEROX_HARNESS
    @State private var isOpen = true
    #else
    @State private var isOpen = false
    #endif

    var body: some View {
        VStack(spacing: 0) {
            Button { withAnimation(.easeOut(duration: 0.2)) { isOpen.toggle() } } label: {
                HStack(spacing: 10) {
                    Image(systemName: symbol).foregroundStyle(JeroxInk.accent).frame(width: 20)
                    Text(title).fontWeight(.medium)
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isOpen ? 90 : 0))
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
            if isOpen { VStack(spacing: 0) { content() }.padding(.bottom, -1) }
        }
        .clipped()
        .glassCard(radius: 12, padded: false)
    }
}

/// How each motion style travels: time to the right, distance upward.
private struct MotionCurve: Shape {
    let style: NotchAnimationStyle
    func path(in rect: CGRect) -> Path {
        let (decay, waves) = switch style {
        case .fluid: (6.0, 0.0)
        case .snappy: (14.0, 0.0)
        case .bouncy: (5.0, 15.0)
        case .minimal: (2.6, 0.0)
        }
        return Path { path in
            for step in 0...60 {
                let t = Double(step) / 60
                let travelled = 1 - exp(-decay * t) * cos(waves * t)
                let point = CGPoint(x: rect.minX + rect.width * t, y: rect.maxY - rect.height * 0.75 * travelled)
                if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
        }
    }
}
