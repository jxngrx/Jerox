import AppKit
import SwiftUI

/// Right-edge vertical AI dock matching the reference image:
/// concave bezel-hugging black rail with stacked glowing agent rings (Codex purple, Claude coral, Antigravity mint),
/// tabular percentage underneath, separate circular gear button below, and a fluid spring drawer sliding left for direct chat.
final class NotchSideAIDockController {
    private var panel: NotchPanel?
    private weak var state: NotchState?
    private weak var monitor: AISessionMonitor?
    private var isDrawerOpen = false

    func start(state: NotchState, monitor: AISessionMonitor) {
        self.state = state
        self.monitor = monitor
        syncVisibility()
    }

    func stop() {
        panel?.orderOut(nil)
    }

    func syncVisibility() {
        guard NotchPreferences.aiDockMode == .sideEdge, let state, let monitor else {
            panel?.orderOut(nil)
            return
        }
        ensurePanel(state: state, monitor: monitor)
        positionPanel(expanded: isDrawerOpen)
        panel?.orderFrontRegardless()
    }

    func setDrawerOpen(_ open: Bool) {
        guard isDrawerOpen != open else { return }
        isDrawerOpen = open
        positionPanel(expanded: open)
        if open {
            NSApp.activate(ignoringOtherApps: true)
            panel?.makeKeyAndOrderFront(nil)
        }
    }

    private func ensurePanel(state: NotchState, monitor: AISessionMonitor) {
        guard panel == nil else { return }
        let view = NotchSideAIDockView(
            state: state,
            monitor: monitor,
            onDrawerToggle: { [weak self] open in self?.setDrawerOpen(open) },
            onFocusInput: { [weak self] in
                NSApp.activate(ignoringOtherApps: true)
                self?.panel?.makeKeyAndOrderFront(nil)
            }
        )
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []
        let p = NotchPanel(
            contentRect: NSRect(x: 0, y: 0, width: 76, height: 274),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.hidesOnDeactivate = false
        p.ignoresMouseEvents = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.contentView = host
        panel = p
    }

    private func positionPanel(expanded: Bool) {
        guard let panel else { return }
        let screen = NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main ?? NSScreen.screens[0]
        let frame = screen.frame
        let w: CGFloat = expanded ? 396 : 76
        let h: CGFloat = expanded ? 310 : 274
        let x = frame.maxX - w
        let y = frame.midY - h / 2 + 24
        panel.setFrame(NSRect(x: x, y: y, width: w, height: h), display: true)
    }
}

/// Concave right-edge bezel notch shape (mirrors the top MacBook notch along the right edge).
private struct SideBezelNotchShape: Shape {
    var earRadius: CGFloat = 14
    var innerRadius: CGFloat = 22

    func path(in rect: CGRect) -> Path {
        let e = min(earRadius, rect.width / 2, rect.height / 4)
        let i = min(innerRadius, rect.width - e, rect.height / 2 - e)
        var p = Path()
        // Start top-right corner on the bezel edge
        p.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addQuadCurve(
            to: CGPoint(x: rect.maxX - e, y: rect.minY + e),
            control: CGPoint(x: rect.maxX, y: rect.minY + e)
        )
        p.addLine(to: CGPoint(x: rect.minX + i, y: rect.minY + e))
        p.addQuadCurve(
            to: CGPoint(x: rect.minX, y: rect.minY + e + i),
            control: CGPoint(x: rect.minX, y: rect.minY + e)
        )
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - e - i))
        p.addQuadCurve(
            to: CGPoint(x: rect.minX + i, y: rect.maxY - e),
            control: CGPoint(x: rect.minX, y: rect.maxY - e)
        )
        p.addLine(to: CGPoint(x: rect.maxX - e, y: rect.maxY - e))
        p.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.maxY),
            control: CGPoint(x: rect.maxX, y: rect.maxY - e)
        )
        p.closeSubpath()
        return p
    }
}

private struct NotchSideAIDockView: View {
    @Bindable var state: NotchState
    var monitor: AISessionMonitor
    var onDrawerToggle: (Bool) -> Void
    var onFocusInput: () -> Void

    @State private var selectedProvider: AISessionProvider?
    @State private var replyText = ""
    @State private var isHovered = false
    @State private var hoverWorkItem: DispatchWorkItem?
    @FocusState private var inputFocused: Bool

    private let spring = Animation.spring(response: 0.36, dampingFraction: 0.80, blendDuration: 0.08)

    private let providers: [AISessionProvider] = [.codex, .claude, .antigravity]

    private func ringColor(for provider: AISessionProvider) -> Color {
        switch provider {
        case .codex: Color(red: 0.66, green: 0.45, blue: 0.98)       // Purple
        case .claude: Color(red: 0.98, green: 0.36, blue: 0.46)      // Coral/Pink
        case .antigravity: Color(red: 0.24, green: 0.90, blue: 0.68) // Mint/Teal
        }
    }

    private func ringIcon(for provider: AISessionProvider) -> String {
        switch provider {
        case .codex: "atom"
        case .claude: "sparkle"
        case .antigravity: "aqi.medium"
        }
    }

    private func latestSession(for provider: AISessionProvider) -> AISession? {
        state.aiSessions.first { $0.provider == provider }
    }

    private func percent(for provider: AISessionProvider) -> Int {
        guard let s = latestSession(for: provider) else { return 0 }
        let totalTokens = s.inputTokens + s.outputTokens
        if totalTokens > 0 {
            return max(4, min(100, Int((Double(totalTokens) / 200_000.0 * 100.0).rounded())))
        }
        return max(8, min(100, s.totalSteps * 7))
    }

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            Spacer(minLength: 0)

            // Expandable chat drawer sliding straight out to the left
            if let activeProvider = selectedProvider {
                drawerView(for: activeProvider)
                    .transition(.asymmetric(
                        insertion: .move(edge: .trailing).combined(with: .opacity),
                        removal: .move(edge: .trailing).combined(with: .opacity)
                    ))
                    .zIndex(0)
            }

            // Right-edge vertical rail + gear pill underneath
            VStack(spacing: 10) {
                VStack(spacing: 12) {
                    ForEach(providers) { provider in
                        let session = latestSession(for: provider)
                        let pct = percent(for: provider)
                        let tint = ringColor(for: provider)
                        let isSelected = selectedProvider == provider
                        Button {
                            withAnimation(spring) {
                                if selectedProvider == provider {
                                    selectedProvider = nil
                                    onDrawerToggle(false)
                                } else {
                                    selectedProvider = provider
                                    monitor.refresh()
                                    onDrawerToggle(true)
                                }
                            }
                            NotchSharePicker.performHaptic()
                        } label: {
                            VStack(spacing: 4) {
                                ZStack {
                                    Circle()
                                        .stroke(Color.white.opacity(0.14), lineWidth: 3.2)
                                    Circle()
                                        .trim(from: 0, to: max(0.03, CGFloat(pct) / 100.0))
                                        .stroke(tint, style: StrokeStyle(lineWidth: 3.2, lineCap: .round))
                                        .rotationEffect(.degrees(-90))
                                        .animation(.spring(response: 0.5, dampingFraction: 0.8), value: pct)
                                    if let icon = provider.appIcon {
                                        Image(nsImage: icon)
                                            .resizable()
                                            .scaledToFit()
                                            .frame(width: 24, height: 24)
                                            .clipShape(Circle())
                                            .opacity(session != nil ? 1.0 : 0.55)
                                    } else {
                                        Image(systemName: ringIcon(for: provider))
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(isSelected ? tint : .white.opacity(session != nil ? 0.94 : 0.45))
                                    }
                                }
                                .frame(width: 38, height: 38)
                                .background(isSelected ? tint.opacity(0.14) : .clear, in: Circle())

                                Text("\(pct)%")
                                    .font(.system(size: 9.5, weight: .bold, design: .rounded).monospacedDigit())
                                    .foregroundStyle(.white.opacity(session != nil ? 0.92 : 0.42))
                            }
                        }
                        .buttonStyle(.plain)
                        .onHover { over in
                            guard over else { return }
                            scheduleOpen(provider)
                        }
                        .help("\(provider.rawValue) · \(pct)%")
                    }
                }
                .padding(.top, 22)
                .padding(.bottom, 22)
                .padding(.leading, 14)
                .padding(.trailing, 10)
                .frame(width: 68)
                .background(SideBezelNotchShape().fill(Color.black))

                // Floating circular Settings gear pill tucked beneath the rail
                Button {
                    AppDelegate.shared?.showSettings(nil)
                    NotchSharePicker.performHaptic()
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.86))
                        .frame(width: 36, height: 36)
                        .background(Color.black, in: Circle())
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.10), lineWidth: 0.7))
                }
                .buttonStyle(.plain)
                .help("Jerox Settings")
                .padding(.trailing, 4)
            }
            .zIndex(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
        .onHover { hovering in
            isHovered = hovering
            if !hovering { scheduleClose() }
            else { hoverWorkItem?.cancel() }
        }
    }

    private func scheduleOpen(_ provider: AISessionProvider) {
        hoverWorkItem?.cancel()
        let item = DispatchWorkItem {
            guard isHovered else { return }
            withAnimation(spring) {
                if selectedProvider != provider {
                    selectedProvider = provider
                    monitor.refresh()
                    onDrawerToggle(true)
                }
            }
        }
        hoverWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16, execute: item)
    }

    private func scheduleClose() {
        hoverWorkItem?.cancel()
        let item = DispatchWorkItem {
            guard !isHovered, !inputFocused else { return }
            withAnimation(spring) {
                selectedProvider = nil
                onDrawerToggle(false)
            }
        }
        hoverWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.32, execute: item)
    }

    private func drawerView(for provider: AISessionProvider) -> some View {
        let session = latestSession(for: provider)
        let tint = ringColor(for: provider)

        return VStack(alignment: .leading, spacing: 10) {
            // Header
            HStack(spacing: 8) {
                Circle()
                    .fill(session?.isActive == true ? Color.green : tint)
                    .frame(width: 7, height: 7)
                VStack(alignment: .leading, spacing: 1) {
                    Text(session?.title ?? provider.rawValue)
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(session?.statusLine ?? "No active session detected")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.5))
                        .lineLimit(1)
                }
                Spacer()
                if let session {
                    Button {
                        monitor.openInFinder(session)
                    } label: {
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    .buttonStyle(.plain)
                    .help("Open \(provider.rawValue)")
                }
                Button {
                    withAnimation(spring) {
                        selectedProvider = nil
                        onDrawerToggle(false)
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white.opacity(0.5))
                }
                .buttonStyle(.plain)
            }

            Divider().overlay(Color.white.opacity(0.08))

            // Scrollable conversation
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 7) {
                    if let session, !session.messages.isEmpty {
                        ForEach(session.messages.suffix(12)) { msg in
                            HStack {
                                if msg.role == .user { Spacer(minLength: 28) }
                                Text(msg.text)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.white.opacity(msg.role == .user ? 0.96 : 0.82))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(
                                        msg.role == .user ? tint.opacity(0.28) : Color.white.opacity(0.07),
                                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    )
                                    .fixedSize(horizontal: false, vertical: true)
                                if msg.role == .assistant { Spacer(minLength: 18) }
                            }
                        }
                    } else {
                        Text("Start a \(provider.rawValue) session to see live messages and reply here.")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.45))
                            .padding(.vertical, 12)
                    }
                }
            }
            .frame(maxHeight: .infinity)

            // Direct inline chat input
            HStack(spacing: 6) {
                TextField(
                    provider.canReplyDirectly ? "Reply to \(provider.rawValue)…" : "Open in \(provider.rawValue) to reply",
                    text: $replyText
                )
                .textFieldStyle(.plain)
                .font(.system(size: 11.5))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.08), in: Capsule())
                .focused($inputFocused)
                .disabled(!(session != nil && provider.canReplyDirectly))
                .onTapGesture {
                    onFocusInput()
                    inputFocused = true
                }
                .onSubmit { send(to: session) }

                Button {
                    send(to: session)
                } label: {
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 26, height: 26)
                        .background(tint, in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(replyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || session == nil || !provider.canReplyDirectly)
            }
        }
        .padding(14)
        .frame(width: 312, height: 264)
        .background(Color(red: 0.03, green: 0.035, blue: 0.05), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.white.opacity(0.11), lineWidth: 0.7))
        .padding(.trailing, 8)
    }

    private func send(to session: AISession?) {
        let trimmed = replyText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let session else { return }
        monitor.sendReply(trimmed, to: session)
        replyText = ""
        NotchSharePicker.performHaptic()
    }
}
