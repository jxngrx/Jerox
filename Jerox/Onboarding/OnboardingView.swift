import ApplicationServices
import AVFoundation
import CoreGraphics
import Speech
import SwiftUI

/// Native SwiftUI recreation of `jerox-onboarding.html` — obsidian glass aesthetic,
/// 7 interactive animated slides with spring physics, plus a dedicated Update Slides mode.
struct OnboardingView: View {
    static let pageCount = 7

    var onDone: () -> Void
    var start: Int = 0
    var still: Bool = false
    var isUpdateMode: Bool = false
    var version: String = ""

    @State private var index: Int
    @State private var replayKey: Int = 0
    @State private var axGranted: Bool = AXIsProcessTrusted()
    @State private var micGranted: Bool = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    @State private var speechGranted: Bool = SFSpeechRecognizer.authorizationStatus() == .authorized
    @State private var screenGranted: Bool = CGPreflightScreenCaptureAccess()
    @State private var keyMonitor: Any?

    // Interactive slide states
    @State private var welcomeExpanded = false
    @State private var mediaPlaying = true
    @State private var hudPreview: String? = nil // "vol" | "bri"
    @State private var nookStyle = 0 // 0 graph, 1 ring
    @State private var nookCPU = true
    @State private var nookBat = true
    @State private var nookDisk = true
    @State private var nookRAM = false
    @State private var nookNet = false
    @State private var aiReply = ""
    @State private var aiSentMessage: String? = nil
    @State private var trayConverted: String? = nil
    @State private var showWaterPeek = false

    private struct SlideMeta {
        let id: String
        let eyebrow: String
        let title: String
        let desc: String
        let accent: Color
    }

    private let onboardingSlides: [SlideMeta] = [
        SlideMeta(
            id: "welcome",
            eyebrow: "macOS 26 Tahoe · Menu Bar & Notch",
            title: "Welcome to Jerox",
            desc: "A native command hub sculpted into your MacBook notch—instant media, widgets, AI replies, and clipboard tools without leaving your flow.",
            accent: Color(hex: 0x0A84FF)
        ),
        SlideMeta(
            id: "media",
            eyebrow: "Now Playing & HUD",
            title: "Live Media & Fullscreen Player",
            desc: "Album art glides straight from the notch with real-time waveform bars. Click Volume or Brightness to preview the notch-only HUD pill.",
            accent: Color(hex: 0xFF375F)
        ),
        SlideMeta(
            id: "nook",
            eyebrow: "Modular Telemetry",
            title: "Nook Dashboard & Widgets",
            desc: "Toggle live system chips and switch between sparkline Graph and circular Ring views—watch the notch adapt its width with spring physics.",
            accent: Color(hex: 0x64D2FF)
        ),
        SlideMeta(
            id: "ai",
            eyebrow: "Agentic Bridge",
            title: "AI Sessions & Instant Replies",
            desc: "Keep Claude, Codex, and Antigravity sessions alive inside a single notch pill. Read status updates and send inline replies on the spot.",
            accent: Color(hex: 0x7C6CFF)
        ),
        SlideMeta(
            id: "clipboard",
            eyebrow: "Smart Shelf",
            title: "Clipboard & Smart Tray",
            desc: "Drag a file onto the notch tray to fan out instant format converters, or skim image-rich clipboard history with one keypress.",
            accent: Color(hex: 0xFF9F0A)
        ),
        SlideMeta(
            id: "analytics",
            eyebrow: "Health & Wellness",
            title: "System Analytics & Wellness",
            desc: "Monitor CPU, RAM, and Storage rings alongside a live Wi-Fi ticker—balanced by gentle, non-intrusive peek reminders like hydration.",
            accent: Color(hex: 0x30D158)
        ),
        SlideMeta(
            id: "launch",
            eyebrow: "Final Step",
            title: "Ready to Launch",
            desc: "Grant the native macOS permissions Jerox needs to stay fast and local. Automatic OTA updates keep every release effortless.",
            accent: Color(hex: 0x0A84FF)
        ),
    ]

    private var updateSlides: [SlideMeta] {
        let ver = version.isEmpty ? "New Release" : "v\(version)"
        return [
            SlideMeta(
                id: "nook",
                eyebrow: "Updated · \(ver)",
                title: "Unified Nook System Monitor",
                desc: "CPU, Battery, Storage, RAM, and Network now live in one customizable widget with live Graph & Ring styles and auto-sizing width.",
                accent: Color(hex: 0x64D2FF)
            ),
            SlideMeta(
                id: "analytics",
                eyebrow: "What's New · \(ver)",
                title: "System Analytics & Live Peeks",
                desc: "Redesigned Pulse tab with 3-column CPU/RAM/Storage rings, live Wi-Fi speed, and Bluetooth/Wi-Fi connect notifications.",
                accent: Color(hex: 0x30D158)
            ),
            SlideMeta(
                id: "media",
                eyebrow: "What's New · \(ver)",
                title: "Notch-Only Volume & Brightness HUD",
                desc: "Hardware volume, mute, and brightness keys now drive Jerox's Notch HUD instead of the macOS overlay.",
                accent: Color(hex: 0xFF375F)
            ),
            SlideMeta(
                id: "launch",
                eyebrow: "Automatic OTA · \(ver)",
                title: "You're All Up to Date",
                desc: "Jerox is powered by signed Sparkle 2 updates. Check anytime from Settings → Advanced or the menu bar.",
                accent: Color(hex: 0x0A84FF)
            ),
        ]
    }

    private var activeSlides: [SlideMeta] { isUpdateMode ? updateSlides : onboardingSlides }
    private var current: SlideMeta { activeSlides[max(0, min(activeSlides.count - 1, index))] }
    private var isLast: Bool { index >= activeSlides.count - 1 }

    init(onDone: @escaping () -> Void, start: Int = 0, still: Bool = false, isUpdateMode: Bool = false, version: String = "") {
        self.onDone = onDone
        self.start = start
        self.still = still
        self.isUpdateMode = isUpdateMode
        self.version = version
        _index = State(initialValue: start)
        _welcomeExpanded = State(initialValue: still)
    }

    var body: some View {
        ZStack {
            // Obsidian glass background + per-slide ambient radial glow
            Color(hex: 0x080A0F)
            RadialGradient(
                colors: [current.accent.opacity(0.22), .clear],
                center: .top,
                startRadius: 20,
                endRadius: 420
            )
            .animation(.spring(response: 0.55, dampingFraction: 0.85), value: index)

            VStack(spacing: 0) {
                // Top bar
                HStack {
                    HStack(spacing: 8) {
                        jeroxMark
                        Text(isUpdateMode ? "What's New" : "Jerox")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.9))
                        if isUpdateMode && !version.isEmpty {
                            Text("v\(version)")
                                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                .foregroundStyle(current.accent)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(current.accent.opacity(0.16), in: Capsule())
                        }
                    }
                    Spacer()
                    Button {
                        replayKey += 1
                        triggerSlideIntro()
                    } label: {
                        Label("Replay", systemImage: "arrow.counterclockwise")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white.opacity(0.58))
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, 10)

                    if !isLast {
                        Button("Skip", action: onDone)
                            .buttonStyle(.plain)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.45))
                    }
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 14)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(Color.white.opacity(0.08)).frame(height: 0.7)
                }

                // Live interactive preview stage
                ZStack {
                    previewFor(current.id)
                        .id("\(current.id)-\(replayKey)")
                        .transition(.asymmetric(
                            insertion: .opacity.combined(with: .scale(scale: 0.96)).combined(with: .offset(y: 8)),
                            removal: .opacity.combined(with: .scale(scale: 0.98))
                        ))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 24)
                .animation(.spring(response: 0.42, dampingFraction: 0.80), value: index)

                // Copy area
                VStack(spacing: 8) {
                    Text(current.eyebrow.uppercased())
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(current.accent)
                        .tracking(0.8)
                    Text(current.title)
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(.white)
                    Text(current.desc)
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.62))
                        .multilineTextAlignment(.center)
                        .lineSpacing(2)
                        .frame(maxWidth: 520)
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 18)
                .animation(.easeOut(duration: 0.25), value: index)

                // Bottom nav bar
                HStack {
                    Button {
                        go(index - 1)
                    } label: {
                        Label("Back", systemImage: "arrow.left")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(index == 0 ? .white.opacity(0.22) : .white.opacity(0.75))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Color.white.opacity(index == 0 ? 0.02 : 0.06), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(index == 0)

                    Spacer()

                    // Morphing progress dots
                    HStack(spacing: 6) {
                        ForEach(0..<activeSlides.count, id: \.self) { i in
                            Capsule()
                                .fill(i == index ? current.accent : Color.white.opacity(0.2))
                                .frame(width: i == index ? 22 : 6, height: 6)
                                .animation(.spring(response: 0.34, dampingFraction: 0.78), value: index)
                                .onTapGesture { go(i) }
                        }
                    }

                    Spacer()

                    Button {
                        if isLast { onDone() } else { go(index + 1) }
                    } label: {
                        HStack(spacing: 6) {
                            Text(isLast ? (isUpdateMode ? "Got It" : "Start Using Jerox") : "Next")
                            Image(systemName: isLast ? "checkmark" : "arrow.right")
                        }
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(current.accent, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .shadow(color: current.accent.opacity(0.45), radius: 14, y: 4)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 14)
                .overlay(alignment: .top) {
                    Rectangle().fill(Color.white.opacity(0.08)).frame(height: 0.7)
                }
            }
        }
        .frame(width: 720, height: 560)
        .preferredColorScheme(.dark)
        .onAppear {
            refreshPermissions()
            triggerSlideIntro()
            installKeys()
        }
        .onDisappear {
            if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
            keyMonitor = nil
        }
    }

    private func go(_ next: Int) {
        let clamped = max(0, min(activeSlides.count - 1, next))
        guard clamped != index else { return }
        withAnimation(.spring(response: 0.42, dampingFraction: 0.80)) {
            index = clamped
        }
        triggerSlideIntro()
    }

    private func triggerSlideIntro() {
        hudPreview = nil
        trayConverted = nil
        showWaterPeek = false
        if current.id == "welcome" {
            welcomeExpanded = still
            if !still {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                    withAnimation(.spring(response: 0.46, dampingFraction: 0.78)) {
                        welcomeExpanded = true
                    }
                }
            }
        }
        if current.id == "analytics" && !still {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) {
                withAnimation(.spring(response: 0.38, dampingFraction: 0.78)) {
                    showWaterPeek = true
                }
            }
        }
    }

    private func installKeys() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { ev in
            switch ev.keyCode {
            case 123: go(index - 1); return nil // Left
            case 124: go(index + 1); return nil // Right
            case 36: // Return
                if isLast { onDone() } else { go(index + 1) }
                return nil
            default:
                return ev
            }
        }
    }

    private func refreshPermissions() {
        axGranted = AXIsProcessTrusted()
        micGranted = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        speechGranted = SFSpeechRecognizer.authorizationStatus() == .authorized
        screenGranted = CGPreflightScreenCaptureAccess()
    }

    private var jeroxMark: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Color(hex: 0x23262F))
                .frame(width: 15, height: 11)
                .offset(x: 2, y: 2)
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0xF5F7FB), Color(hex: 0xA2AAB8)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 15, height: 11)
                .overlay(alignment: .trailing) {
                    Circle().fill(Color(hex: 0x0A84FF)).frame(width: 3.5, height: 3.5).padding(.trailing, 3)
                }
                .offset(x: -1, y: -1)
        }
        .frame(width: 22, height: 22)
    }

    // MARK: - Slide Previews

    @ViewBuilder
    private func previewFor(_ id: String) -> some View {
        switch id {
        case "welcome": welcomePreview
        case "media": mediaPreview
        case "nook": nookPreview
        case "ai": aiPreview
        case "clipboard": clipboardPreview
        case "analytics": analyticsPreview
        default: launchPreview
        }
    }

    private var welcomePreview: some View {
        ZStack {
            // Subtle mock menu bar + morphing notch at top
            VStack(spacing: 0) {
                HStack {
                    Text("  Finder").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.white.opacity(0.65))
                    Spacer()
                    Text("Wi-Fi · 98%").font(.system(size: 10, design: .monospaced)).foregroundStyle(.white.opacity(0.45))
                }
                .padding(.horizontal, 16)
                .frame(height: 26)
                .background(Color.black.opacity(0.4))
                .overlay(alignment: .bottom) { Rectangle().fill(.white.opacity(0.08)).frame(height: 0.7) }

                Button {
                    withAnimation(.spring(response: 0.46, dampingFraction: 0.78)) {
                        welcomeExpanded.toggle()
                    }
                } label: {
                    ZStack {
                        if welcomeExpanded {
                            HStack(spacing: 12) {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(Color.white.opacity(0.07))
                                    .frame(width: 38, height: 38)
                                    .overlay(jeroxMark)
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text("Jerox Hub").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                                        Circle().fill(Color(hex: 0x0A84FF)).frame(width: 6, height: 6)
                                    }
                                    Text("Ready · ⌘⌥⌃J").font(.system(size: 10, design: .monospaced)).foregroundStyle(.white.opacity(0.5))
                                }
                                Spacer()
                                Text("Live")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(Color(hex: 0x5DB0FF))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Color(hex: 0x0A84FF).opacity(0.16), in: Capsule())
                            }
                            .padding(.horizontal, 16)
                            .transition(.opacity.combined(with: .scale(scale: 0.92)))
                        } else {
                            Circle()
                                .fill(Color(hex: 0x151A26))
                                .frame(width: 8, height: 8)
                                .overlay(Circle().strokeBorder(.white.opacity(0.12), lineWidth: 0.6))
                        }
                    }
                    .frame(width: welcomeExpanded ? 310 : 138, height: welcomeExpanded ? 86 : 28)
                    .background(Color(hex: 0x020305), in: UnevenRoundedRectangle(bottomLeadingRadius: welcomeExpanded ? 24 : 14, bottomTrailingRadius: welcomeExpanded ? 24 : 14))
                    .overlay(
                        UnevenRoundedRectangle(bottomLeadingRadius: welcomeExpanded ? 24 : 14, bottomTrailingRadius: welcomeExpanded ? 24 : 14)
                            .strokeBorder(welcomeExpanded ? Color(hex: 0x0A84FF).opacity(0.45) : Color.white.opacity(0.10), lineWidth: 0.9)
                    )
                    .shadow(color: welcomeExpanded ? Color(hex: 0x0A84FF).opacity(0.32) : .black.opacity(0.7), radius: 24, y: 10)
                }
                .buttonStyle(.plain)

                Spacer()
            }

            // Orbiting satellites
            satelliteChip("Media", icon: "music.note", tint: Color(hex: 0xFF375F), x: -190, y: 16)
            satelliteChip("AI Bridge", icon: "sparkles", tint: Color(hex: 0x7C6CFF), x: 190, y: 12)
            satelliteChip("Tray", icon: "tray.fill", tint: Color(hex: 0xFF9F0A), x: -145, y: 86)
            satelliteChip("Nook", icon: "cpu", tint: Color(hex: 0x64D2FF), x: 145, y: 82)
        }
        .frame(maxWidth: .infinity, maxHeight: 250)
        .background(Color.white.opacity(0.025), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.08), lineWidth: 0.7))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func satelliteChip(_ title: String, icon: String, tint: Color, x: CGFloat, y: CGFloat) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 10, weight: .semibold)).foregroundStyle(tint)
            Text(title).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.82))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color(hex: 0x121620).opacity(0.9), in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.10), lineWidth: 0.7))
        .offset(x: welcomeExpanded ? x : 0, y: welcomeExpanded ? y : -24)
        .scaleEffect(welcomeExpanded ? 1 : 0.6)
        .opacity(welcomeExpanded ? 1 : 0)
        .animation(.spring(response: 0.52, dampingFraction: 0.76), value: welcomeExpanded)
    }

    private var mediaPreview: some View {
        VStack(spacing: 14) {
            HStack(spacing: 14) {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: 0xFF375F), Color(hex: 0x7C6CFF)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 64, height: 64)
                    .overlay(Image(systemName: "music.note").font(.system(size: 24, weight: .semibold)).foregroundStyle(.white))
                VStack(alignment: .leading, spacing: 4) {
                    Text("Midnight City").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                    Text("M83 · Apple Music").font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.55))
                    HStack(spacing: 3) {
                        ForEach(0..<10, id: \.self) { i in
                            Capsule()
                                .fill(Color(hex: 0xFF375F))
                                .frame(width: 3, height: mediaPlaying ? CGFloat([8, 16, 12, 20, 10, 18, 14, 9, 15, 7][i]) : 4)
                                .animation(.spring(response: 0.35, dampingFraction: 0.7), value: mediaPlaying)
                        }
                    }
                    .padding(.top, 2)
                }
                Spacer()
                Button { mediaPlaying.toggle() } label: {
                    Image(systemName: mediaPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 36, height: 36)
                        .background(Color.white.opacity(0.12), in: Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(16)
            .frame(width: 400)
            .background(Color(hex: 0x05070C), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.10), lineWidth: 0.8))

            HStack(spacing: 10) {
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) { hudPreview = "vol" }
                } label: {
                    Label("Preview Volume HUD", systemImage: "speaker.wave.2.fill")
                        .font(.system(size: 11.5, weight: .medium))
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Color.white.opacity(0.08), in: Capsule())
                }.buttonStyle(.plain)
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) { hudPreview = "bri" }
                } label: {
                    Label("Preview Brightness HUD", systemImage: "sun.max.fill")
                        .font(.system(size: 11.5, weight: .medium))
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Color.white.opacity(0.08), in: Capsule())
                }.buttonStyle(.plain)
            }
            .foregroundStyle(.white.opacity(0.82))

            if let hudPreview {
                HStack(spacing: 10) {
                    Image(systemName: hudPreview == "vol" ? "speaker.wave.3.fill" : "sun.max.fill")
                        .foregroundStyle(hudPreview == "vol" ? Color(hex: 0xFF375F) : Color(hex: 0xFF9F0A))
                    Capsule().fill(.white.opacity(0.15)).frame(width: 140, height: 5)
                        .overlay(alignment: .leading) {
                            Capsule().fill(hudPreview == "vol" ? Color(hex: 0xFF375F) : Color(hex: 0xFF9F0A))
                                .frame(width: hudPreview == "vol" ? 96 : 112, height: 5)
                        }
                    Text(hudPreview == "vol" ? "68%" : "80%")
                        .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(Color(hex: 0x05070C), in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 0.7))
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
    }

    private var nookPreview: some View {
        VStack(spacing: 14) {
            HStack(spacing: 8) {
                if nookCPU { nookMetric("CPU", 22, .green, "cpu") }
                if nookBat { nookMetric("BAT", 88, .orange, "battery.100") }
                if nookDisk { nookMetric("DISK", 64, .yellow, "internaldrive") }
                if nookRAM { nookMetric("RAM", 58, .red, "memorychip") }
                if nookNet { nookMetric("NET", 100, .cyan, "wifi", text: "14K/s") }
            }
            .padding(14)
            .background(Color(hex: 0x05070C), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: 0.8))
            .animation(.spring(response: 0.36, dampingFraction: 0.78), value: "\(nookStyle)\(nookCPU)\(nookBat)\(nookDisk)\(nookRAM)\(nookNet)")

            HStack(spacing: 6) {
                toggleChip("CPU", isOn: $nookCPU, tint: .green)
                toggleChip("Battery", isOn: $nookBat, tint: .orange)
                toggleChip("Storage", isOn: $nookDisk, tint: .yellow)
                toggleChip("RAM", isOn: $nookRAM, tint: .red)
                toggleChip("Net", isOn: $nookNet, tint: .cyan)
                Picker("", selection: $nookStyle) {
                    Text("Graph").tag(0)
                    Text("Ring").tag(1)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 112)
            }
        }
    }

    private func nookMetric(_ label: String, _ pct: Double, _ tint: Color, _ icon: String, text: String? = nil) -> some View {
        VStack(spacing: 5) {
            if nookStyle == 1 {
                ZStack {
                    Circle().stroke(tint.opacity(0.2), lineWidth: 3)
                    Circle().trim(from: 0, to: pct / 100).stroke(tint, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90))
                    Text(text ?? "\(Int(pct))%").font(.system(size: 9.5, weight: .bold, design: .rounded).monospacedDigit()).foregroundStyle(.white)
                }
                .frame(width: 40, height: 40)
            } else {
                Image(systemName: icon).font(.system(size: 16)).foregroundStyle(tint)
                Text(text ?? "\(Int(pct))%").font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit()).foregroundStyle(tint)
            }
            Text(label).font(.system(size: 8.5, weight: .bold)).foregroundStyle(.white.opacity(0.55))
        }
        .frame(width: 68, height: 78)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.08), lineWidth: 0.6))
    }

    private func toggleChip(_ title: String, isOn: Binding<Bool>, tint: Color) -> some View {
        Button { isOn.wrappedValue.toggle() } label: {
            Text(title)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(isOn.wrappedValue ? .black : .white.opacity(0.65))
                .padding(.horizontal, 9).padding(.vertical, 4)
                .background(isOn.wrappedValue ? tint : Color.white.opacity(0.08), in: Capsule())
        }.buttonStyle(.plain)
    }

    private var aiPreview: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Circle().fill(Color(hex: 0x30D158)).frame(width: 7, height: 7)
                Text("Claude Code · Jerox").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                Spacer()
                Text("Active").font(.system(size: 10, design: .monospaced)).foregroundStyle(Color(hex: 0x7C6CFF))
            }
            Text("Updated OnboardingView with obsidian spring animations and Sparkle 2 OTA.")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.78))
            if let aiSentMessage {
                Text("You: \(aiSentMessage)")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Color(hex: 0x64D2FF))
                    .padding(8)
                    .background(Color(hex: 0x64D2FF).opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
            }
            HStack(spacing: 8) {
                TextField("Reply directly from the Notch…", text: $aiReply)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11.5))
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(Color.white.opacity(0.07), in: Capsule())
                    .onSubmit {
                        if !aiReply.isEmpty { aiSentMessage = aiReply; aiReply = "" }
                    }
                Button {
                    if !aiReply.isEmpty { aiSentMessage = aiReply; aiReply = "" }
                } label: {
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.white)
                        .frame(width: 28, height: 28)
                        .background(Color(hex: 0x7C6CFF), in: Circle())
                }.buttonStyle(.plain)
            }
        }
        .padding(16)
        .frame(width: 420)
        .background(Color(hex: 0x05070C), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.10), lineWidth: 0.8))
    }

    private var clipboardPreview: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "photo.fill").font(.system(size: 18)).foregroundStyle(Color(hex: 0xFF9F0A))
                VStack(alignment: .leading, spacing: 1) {
                    Text(trayConverted ?? "hero-shot.heic").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white)
                    Text("2.4 MB · Dragged to Tray").font(.system(size: 10)).foregroundStyle(.white.opacity(0.45))
                }
                Spacer()
                ForEach(["PNG", "PDF", "GIF"], id: \.self) { fmt in
                    Button(fmt) {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                            trayConverted = "hero-shot.\(fmt.lowercased())"
                        }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Color(hex: 0xFF9F0A).opacity(0.24), in: Capsule())
                }
            }
            .padding(14)
            .frame(width: 420)
            .background(Color(hex: 0x05070C), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.10), lineWidth: 0.8))
        }
    }

    private var analyticsPreview: some View {
        VStack(spacing: 12) {
            HStack(spacing: 24) {
                analyticsRing("CPU", 17, Color(hex: 0x30D158))
                analyticsRing("RAM", 68, Color(hex: 0xFF453A))
                analyticsRing("DISK", 74, Color(hex: 0xFF9F0A))
            }
            .padding(18)
            .background(Color(hex: 0x05070C), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.10), lineWidth: 0.8))

            if showWaterPeek {
                HStack(spacing: 8) {
                    Text("💧")
                    Text("Time to drink water").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                    Text("Take a sip ✨").font(.system(size: 11)).foregroundStyle(.white.opacity(0.55))
                }
                .padding(.horizontal, 14).padding(.vertical, 7)
                .background(Color(hex: 0x05070C), in: Capsule())
                .overlay(Capsule().strokeBorder(Color(hex: 0x64D2FF).opacity(0.35), lineWidth: 0.8))
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    private func analyticsRing(_ label: String, _ pct: Double, _ tint: Color) -> some View {
        VStack(spacing: 6) {
            ZStack {
                Circle().stroke(tint.opacity(0.18), lineWidth: 4.5)
                Circle().trim(from: 0, to: pct / 100).stroke(tint, style: StrokeStyle(lineWidth: 4.5, lineCap: .round)).rotationEffect(.degrees(-90))
                Text("\(Int(pct))%").font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit()).foregroundStyle(.white)
            }
            .frame(width: 58, height: 58)
            Text(label).font(.system(size: 10, weight: .bold)).foregroundStyle(.white.opacity(0.65))
        }
    }

    private var launchPreview: some View {
        VStack(spacing: 9) {
            permRow("Accessibility (Shortcuts & Media Keys)", granted: axGranted) {
                let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
                _ = AXIsProcessTrustedWithOptions(opts)
                refreshPermissions()
            }
            permRow("Microphone (Local Dictation)", granted: micGranted) {
                AVCaptureDevice.requestAccess(for: .audio) { _ in DispatchQueue.main.async { refreshPermissions() } }
            }
            permRow("Speech Recognition", granted: speechGranted) {
                SFSpeechRecognizer.requestAuthorization { _ in DispatchQueue.main.async { refreshPermissions() } }
            }
            permRow("Screen Recording (OCR)", granted: screenGranted) {
                CGRequestScreenCaptureAccess()
                refreshPermissions()
            }
            HStack(spacing: 8) {
                Image(systemName: "arrow.triangle.2.circlepath.circle.fill").foregroundStyle(Color(hex: 0x30D158))
                Text("Automatic signed OTA updates enabled (Sparkle 2)").font(.system(size: 11.5, weight: .medium)).foregroundStyle(.white.opacity(0.8))
                Spacer()
                Text("⌘⌥⌃J").font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(.white.opacity(0.5))
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(Color(hex: 0x30D158).opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color(hex: 0x30D158).opacity(0.28), lineWidth: 0.7))
        }
        .frame(width: 440)
    }

    private func permRow(_ title: String, granted: Bool, action: @escaping () -> Void) -> some View {
        HStack {
            Image(systemName: granted ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(granted ? Color(hex: 0x30D158) : .white.opacity(0.35))
            Text(title).font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.86))
            Spacer()
            if !granted {
                Button("Allow", action: action)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.mini)
            } else {
                Text("Ready").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(Color(hex: 0x30D158))
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 7)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.white.opacity(0.08), lineWidth: 0.6))
    }
}

private extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0
        )
    }
}
