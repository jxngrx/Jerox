import AppKit
import SwiftUI

/// Visual Widget Gallery Editor: keeps the expanded Notch open while editing,
/// previews actual widget UI directly, and includes an AI Custom Widget (JSON/HTML) builder.
final class NotchWidgetGalleryController: NSObject, NSWindowDelegate {
    static let shared = NotchWidgetGalleryController()
    private var window: NSWindow?
    private weak var notchState: NotchState?

    func open(state: NotchState) {
        self.notchState = state
        state.isWidgetGalleryOpen = true
        state.activeTab = .nook
        AppDelegate.shared?.notch.open(tab: .nook)

        if let window {
            positionBelowExpandedNotch(window)
            AppDelegate.shared?.bringToFront(window)
            return
        }
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 780, height: 540),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        win.title = "Jerox Widget Gallery"
        win.appearance = NSAppearance(named: .darkAqua)
        win.backgroundColor = NSColor(red: 0.055, green: 0.06, blue: 0.085, alpha: 1)
        win.isMovableByWindowBackground = false
        win.isReleasedWhenClosed = false
        win.standardWindowButton(.closeButton)?.isEnabled = true
        win.delegate = self
        win.contentView = NSHostingView(rootView: NotchWidgetGalleryView { [weak self] in
            DispatchQueue.main.async {
                self?.dismiss()
            }
        })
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
        let winW = win.frame.width > 0 ? win.frame.width : 780
        let winH = win.frame.height > 0 ? win.frame.height : 540
        let x = frame.midX - winW / 2 + CGFloat(NotchPreferences.offsetX)
        let y = max(screen.visibleFrame.minY + 12, topEdgeY - winH)
        win.setFrameOrigin(NSPoint(x: x, y: y))
    }

    func windowWillClose(_ notification: Notification) {
        notchState?.isWidgetGalleryOpen = false
        updateActivationPolicy(excluding: notification.object as? NSWindow)
    }

    private func updateActivationPolicy(excluding closing: NSWindow?) {
        DispatchQueue.main.async {
            let anyVisible = NSApp.windows.contains { $0 !== closing && $0.isVisible && $0.styleMask.contains(.titled) }
            if !anyVisible { NSApp.setActivationPolicy(.accessory) }
        }
    }
}

private struct NotchWidgetGalleryView: View {
    var onDone: () -> Void

    @AppStorage("nookShowMedia") private var showMedia = true
    @AppStorage("nookShowStats") private var showStats = true
    @AppStorage("nookShowFocus") private var showFocus = true
    @AppStorage("nookShowTodos") private var showTodos = false
    @AppStorage("nookShowWater") private var showWater = false
    @AppStorage("nookShowPlant") private var showPlant = false
    @AppStorage("nookShowStayAwake") private var showStayAwake = false
    @AppStorage("nookShowClock") private var showClock = false
    @AppStorage("nookShowCalendar") private var showCalendar = false
    @AppStorage("nookShowYouTubeSubs") private var showYouTubeSubs = false
    @AppStorage("nookYouTubeChannel") private var youtubeChannel = ""
    @AppStorage("nookYouTubeAPIKey") private var youtubeAPIKey = ""
    @AppStorage("nookStatsStyle") private var statsStyle = NookStatsStyle.graph.rawValue
    @AppStorage("nookStatsShowCPU") private var statsShowCPU = true
    @AppStorage("nookStatsShowBattery") private var statsShowBattery = true
    @AppStorage("nookStatsShowStorage") private var statsShowStorage = true
    @AppStorage("nookStatsShowRAM") private var statsShowRAM = false
    @AppStorage("nookStatsShowNetwork") private var statsShowNetwork = false
    @AppStorage("nookShowNote") private var showNote = false
    @AppStorage("nookAutoDeleteDoneTodos") private var autoDelete = true

    @State private var category = "All"
    @State private var customWidgets: [CustomNotchWidget] = CustomNotchWidgetStore.load()
    @State private var pasteCode = ""
    @State private var statusMessage = ""

    private let categories = ["All", "Media", "System", "Productivity", "Custom AI"]

    var body: some View {
        VStack(spacing: 14) {
            // Header
            HStack {
                Text("Jerox Widget Gallery")
                    .font(.system(size: 16, weight: .bold))
                Spacer()

                Button("Reset") {
                    showMedia = true; showStats = true; showFocus = true; showTodos = true
                    showWater = true; showPlant = true; showStayAwake = false; showClock = false
                    showCalendar = false; showNote = false; showYouTubeSubs = true; autoDelete = true
                    statsStyle = NookStatsStyle.graph.rawValue
                    statsShowCPU = true; statsShowBattery = true; statsShowStorage = true
                    statsShowRAM = false; statsShowNetwork = false
                    sync()
                }
                .controlSize(.small)

                Button("Done") {
                    onDone()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }

            // Category chips
            HStack(spacing: 8) {
                ForEach(categories, id: \.self) { cat in
                    Button {
                        category = cat
                    } label: {
                        Text(cat)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(category == cat ? .black : .white.opacity(0.72))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(category == cat ? Color.white : Color.white.opacity(0.08), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                Toggle("Auto-delete done tasks", isOn: $autoDelete)
                    .font(.system(size: 11.5))
                    .toggleStyle(.switch)
                    .controlSize(.mini)
            }

            if category == "Custom AI" {
                customAIBuilderView
            } else {
                galleryGridView
                if category == "All" || category == "System" {
                    systemMonitorControlsBar
                }
                if (category == "All" || category == "Media") && showYouTubeSubs {
                    youtubeControlsBar
                }
            }
        }
        .padding(22)
        .frame(width: 780, height: 540)
        .background(Color(red: 0.055, green: 0.06, blue: 0.085))
        .preferredColorScheme(.dark)
        .onChange(of: syncSignature) { _, _ in sync() }
    }

    private var syncSignature: String {
        "\(showMedia)|\(showStats)|\(showFocus)|\(showTodos)|\(showWater)|\(showPlant)|\(showStayAwake)|\(showClock)|\(showCalendar)|\(showYouTubeSubs)|\(youtubeChannel)|\(youtubeAPIKey)|\(statsStyle)|\(statsShowCPU)|\(statsShowBattery)|\(statsShowStorage)|\(statsShowRAM)|\(statsShowNetwork)|\(showNote)"
    }

    private var galleryGridView: some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                if category == "All" || category == "Media" {
                    liveTile(isOn: $showMedia) {
                        HStack(spacing: 8) {
                            RoundedRectangle(cornerRadius: 8).fill(Color.purple.opacity(0.45)).frame(width: 38, height: 38)
                                .overlay(Image(systemName: "music.note").foregroundStyle(.white))
                            VStack(alignment: .leading, spacing: 3) {
                                RoundedRectangle(cornerRadius: 2).fill(Color.white.opacity(0.8)).frame(width: 68, height: 6)
                                RoundedRectangle(cornerRadius: 2).fill(Color.white.opacity(0.35)).frame(width: 44, height: 5)
                                HStack(spacing: 8) {
                                    Image(systemName: "backward.fill")
                                    Image(systemName: "play.fill")
                                    Image(systemName: "forward.fill")
                                }.font(.system(size: 9)).foregroundStyle(.white.opacity(0.85)).padding(.top, 2)
                            }
                        }
                    }
                    liveTile(isOn: $showYouTubeSubs) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 5) {
                                RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                                    .fill(Color(red: 1.0, green: 0.22, blue: 0.20))
                                    .frame(width: 15, height: 11)
                                    .overlay(Image(systemName: "play.fill").font(.system(size: 5.5, weight: .bold)).foregroundStyle(.white))
                                Text(youtubeChannel.isEmpty ? "YouTube" : youtubeChannel)
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.75))
                                    .lineLimit(1)
                            }
                            Text("1.23M")
                                .font(.system(size: 16, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                            Text("subs · updates 1m")
                                .font(.system(size: 8.5))
                                .foregroundStyle(.white.opacity(0.5))
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                if category == "All" || category == "System" {
                    liveTile(isOn: $showStats) {
                        systemMonitorPreview
                    }
                    liveTile(isOn: $showStayAwake) {
                        VStack(spacing: 4) {
                            Text("☕️").font(.system(size: 20))
                            Text("Awake").font(.system(size: 11, weight: .bold)).foregroundStyle(.orange)
                        }
                    }
                    liveTile(isOn: $showClock) {
                        VStack(spacing: 2) {
                            Text("SAT").font(.system(size: 9, weight: .bold)).foregroundStyle(.red)
                            Text(Date().formatted(.dateTime.hour().minute())).font(.system(size: 18, weight: .bold, design: .rounded))
                            Text(Date().formatted(.dateTime.day().month(.abbreviated))).font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.55))
                        }
                    }
                }
                if category == "All" || category == "Productivity" {
                    liveTile(isOn: $showFocus) {
                        VStack(spacing: 6) {
                            HStack(spacing: 4) {
                                ForEach(0..<10, id: \.self) { i in
                                    RoundedRectangle(cornerRadius: 1).fill(i == 4 ? .white : (i < 4 ? .orange : .white.opacity(0.2))).frame(width: 2.5, height: i == 4 ? 18 : 11)
                                }
                            }
                            Text("10:00").font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(.orange)
                        }
                    }
                    liveTile(isOn: $showTodos) {
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(spacing: 5) { Image(systemName: "circle").foregroundStyle(.orange); Text("Review PR").font(.system(size: 10.5)) }
                            HStack(spacing: 5) { Image(systemName: "circle").foregroundStyle(.orange); Text("Ship build").font(.system(size: 10.5)) }
                        }
                    }
                    liveTile(isOn: $showCalendar) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("TODAY").font(.system(size: 8.5, weight: .bold)).foregroundStyle(.red)
                            Text("Design Sync").font(.system(size: 11, weight: .semibold))
                            Text("10:00 AM").font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.5))
                        }
                    }
                    liveTile(isOn: $showWater) {
                        VStack(spacing: 4) {
                            Text("💧").font(.system(size: 20))
                            Text("3/8").font(.system(size: 12, weight: .bold)).foregroundStyle(.cyan)
                        }
                    }
                    liveTile(isOn: $showPlant) {
                        VStack(spacing: 4) {
                            Text("🌿").font(.system(size: 20))
                            Text("Watered").font(.system(size: 10.5, weight: .bold)).foregroundStyle(.green)
                        }
                    }
                    liveTile(isOn: $showNote) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("NOTE").font(.system(size: 8.5, weight: .bold)).foregroundStyle(.yellow)
                            Text("Quick ideas…").font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.6))
                        }
                    }
                }

                // Installed Custom AI Widgets
                ForEach(customWidgets) { cw in
                    ZStack(alignment: .topTrailing) {
                        NotchCustomWidgetWebView(html: cw.html)
                            .frame(height: 88)
                            .frame(maxWidth: .infinity)
                            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(cw.enabled ? Color.cyan.opacity(0.6) : Color.white.opacity(0.1), lineWidth: cw.enabled ? 1.5 : 0.7))
                            .contentShape(Rectangle())
                            .onTapGesture {
                                if let idx = customWidgets.firstIndex(where: { $0.id == cw.id }) {
                                    customWidgets[idx].enabled.toggle()
                                    CustomNotchWidgetStore.save(customWidgets)
                                    sync()
                                }
                            }
                        Button {
                            customWidgets.removeAll { $0.id == cw.id }
                            CustomNotchWidgetStore.save(customWidgets)
                            sync()
                        } label: {
                            Image(systemName: "trash.circle.fill")
                                .font(.system(size: 16))
                                .foregroundStyle(.red, .black)
                        }
                        .buttonStyle(.plain)
                        .padding(6)
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var systemMonitorPreview: some View {
        let isRing = statsStyle == NookStatsStyle.ring.rawValue
        return HStack(spacing: 6) {
            if statsShowCPU { previewMetric("CPU", color: .green, icon: "cpu", isRing: isRing) }
            if statsShowBattery { previewMetric("BAT", color: .orange, icon: "battery.100", isRing: isRing) }
            if statsShowStorage { previewMetric("DSK", color: .yellow, icon: "internaldrive", isRing: isRing) }
            if statsShowRAM { previewMetric("RAM", color: .red, icon: "memorychip", isRing: isRing) }
            if statsShowNetwork { previewMetric("NET", color: .cyan, icon: "wifi", isRing: isRing) }
            if !statsShowCPU && !statsShowBattery && !statsShowStorage && !statsShowRAM && !statsShowNetwork {
                Text("Select metrics below")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.white.opacity(0.45))
            }
        }
    }

    private func previewMetric(_ label: String, color: Color, icon: String, isRing: Bool) -> some View {
        VStack(spacing: 3) {
            if isRing {
                Circle()
                    .trim(from: 0, to: 0.72)
                    .stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 22, height: 22)
            } else {
                Image(systemName: icon)
                    .font(.system(size: 13))
                    .foregroundStyle(color)
            }
            Text(label)
                .font(.system(size: 8.5, weight: .bold))
                .foregroundStyle(color)
        }
        .frame(width: 34, height: 48)
        .background(color.opacity(0.11), in: RoundedRectangle(cornerRadius: 8))
    }

    private var systemMonitorControlsBar: some View {
        HStack(spacing: 8) {
            Label("System Monitor", systemImage: "waveform.path.ecg")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.8))

            statChip("CPU", isOn: $statsShowCPU, tint: .green)
            statChip("Battery", isOn: $statsShowBattery, tint: .orange)
            statChip("Storage", isOn: $statsShowStorage, tint: .yellow)
            statChip("RAM", isOn: $statsShowRAM, tint: .red)
            statChip("Network", isOn: $statsShowNetwork, tint: .cyan)

            Spacer()

            Picker("", selection: $statsStyle) {
                ForEach(NookStatsStyle.allCases) { s in
                    Text(s.rawValue).tag(s.rawValue)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 120)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 0.7))
    }

    private var youtubeControlsBar: some View {
        HStack(spacing: 8) {
            Label("YouTube Subs", systemImage: "play.rectangle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color(red: 1.0, green: 0.34, blue: 0.32))

            TextField("@handle, channel ID, or URL", text: $youtubeChannel)
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)
                .frame(maxWidth: 260)

            SecureField("Optional Data API v3 key (exact count)", text: $youtubeAPIKey)
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)
                .frame(maxWidth: 220)

            Spacer()

            Text("1m refresh")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.5))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 0.7))
    }

    private func statChip(_ title: String, isOn: Binding<Bool>, tint: Color) -> some View {
        Button {
            isOn.wrappedValue.toggle()
            NotchSharePicker.performHaptic()
        } label: {
            Text(title)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(isOn.wrappedValue ? .black : .white.opacity(0.65))
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(isOn.wrappedValue ? tint : Color.white.opacity(0.08), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private var customAIBuilderView: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Create a Custom Widget with Any AI")
                        .font(.system(size: 13.5, weight: .bold))
                    Text("1. Copy the prompt → 2. Ask Claude/ChatGPT/Gemini → 3. Paste JSON or HTML below.")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.55))
                }
                Spacer()
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(CustomNotchWidgetStore.aiPromptTemplate, forType: .string)
                    statusMessage = "Prompt copied! Paste it into your AI."
                } label: {
                    Label("Copy AI Prompt", systemImage: "doc.on.doc")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }

            TextEditor(text: $pasteCode)
                .font(.system(size: 11.5, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(8)
                .background(Color.black.opacity(0.5), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 0.7))
                .frame(maxHeight: .infinity)

            HStack {
                Text(statusMessage)
                    .font(.system(size: 11))
                    .foregroundStyle(.cyan)
                Spacer()
                Button("Add Widget to Notch") {
                    if let parsed = CustomNotchWidgetStore.parse(from: pasteCode) {
                        customWidgets.append(parsed)
                        CustomNotchWidgetStore.save(customWidgets)
                        pasteCode = ""
                        statusMessage = "Added '\(parsed.name)' to Nook!"
                        category = "All"
                        sync()
                    } else {
                        statusMessage = "Could not parse JSON or HTML snippet."
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(pasteCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    private func liveTile<Content: View>(isOn: Binding<Bool>, @ViewBuilder content: () -> Content) -> some View {
        Button {
            isOn.wrappedValue.toggle()
            NotchSharePicker.performHaptic()
        } label: {
            ZStack(alignment: .topTrailing) {
                content()
                    .frame(maxWidth: .infinity, minHeight: 88, maxHeight: 88)
                    .padding(10)
                    .background(Color.white.opacity(isOn.wrappedValue ? 0.09 : 0.04), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(isOn.wrappedValue ? Color.white.opacity(0.45) : Color.white.opacity(0.08), lineWidth: isOn.wrappedValue ? 1.5 : 0.7)
                    )
                Image(systemName: isOn.wrappedValue ? "checkmark.circle.fill" : "plus.circle")
                    .font(.system(size: 15))
                    .foregroundStyle(isOn.wrappedValue ? .green : .white.opacity(0.35))
                    .padding(8)
            }
        }
        .buttonStyle(.plain)
    }

    private func sync() {
        AppDelegate.shared?.notch.refreshGeometryAndTheme()
    }
}
