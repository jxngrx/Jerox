import SwiftUI

/// Image 1-inspired AI CLI & app sessions hub with circular status rings, live transcript,
/// Progress/Usage toggle, and direct reply composer.
struct NotchAISessionsView: View {
    @Bindable var state: NotchState
    var monitor: AISessionMonitor
    var onFocusTextField: () -> Void

    @State private var showUsage = false
    @State private var replyText = ""
    @FocusState private var composerFocused: Bool

    private var activeSession: AISession? {
        if let id = state.selectedAISessionID,
           let match = state.aiSessions.first(where: { $0.id == id }) {
            return match
        }
        return state.aiSessions.first
    }

    var body: some View {
        if let session = activeSession {
            VStack(spacing: 8) {
                // Header
                HStack(spacing: 8) {
                    Text(session.title)
                        .font(.system(size: 12.5, weight: .semibold))
                        .lineLimit(1)
                    Text("· \(session.projectName)")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.46))
                        .lineLimit(1)

                    Spacer()

                    Button {
                        monitor.openInFinder(session)
                    } label: {
                        HStack(spacing: 3) {
                            Text("Open")
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 8.5, weight: .bold))
                        }
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.75))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.white.opacity(0.08), in: Capsule())
                    }
                    .buttonStyle(.plain)

                    // Progress | Usage segmented pill
                    HStack(spacing: 2) {
                        segmentButton("Progress", active: !showUsage) { showUsage = false }
                        segmentButton("Usage", active: showUsage) { showUsage = true }
                    }
                    .padding(2)
                    .background(Color.white.opacity(0.08), in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.10), lineWidth: 0.6))
                }

                // Body: left avatar rail + transcript/usage
                HStack(alignment: .top, spacing: 12) {
                    sessionAvatarRail

                    if showUsage {
                        usageCard(for: session)
                    } else {
                        transcriptView(for: session)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // Bottom reply composer
                composerBar(for: session)
            }
        } else {
            VStack(spacing: 8) {
                Image(systemName: "bubble.left.and.text.bubble.right")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(.white.opacity(0.35))
                Text("No AI CLI sessions detected yet")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.72))
                Text("Start Claude Code, Codex, or Antigravity to chat & monitor live here.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.white.opacity(0.42))
                    .multilineTextAlignment(.center)
                Button("Rescan") { monitor.refresh() }
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.10), in: Capsule())
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func segmentButton(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) { action() }
        } label: {
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(active ? .white : .white.opacity(0.48))
                .padding(.horizontal, 10)
                .padding(.vertical, 3.5)
                .background(active ? Color.white.opacity(0.16) : .clear, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private var sessionAvatarRail: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 8) {
                ForEach(state.aiSessions.prefix(6)) { item in
                    let selected = item.id == activeSession?.id
                    let replying = state.aiReplyingSessionID == item.id
                    Button {
                        withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
                            state.selectedAISessionID = item.id
                        }
                        NotchSharePicker.performHaptic()
                    } label: {
                        ZStack {
                            Circle()
                                .stroke(
                                    selected ? item.provider.accent.opacity(0.95) : Color.white.opacity(0.14),
                                    lineWidth: selected ? 2.0 : 1.0
                                )
                                .frame(width: 32, height: 32)
                            Circle()
                                .fill(item.provider.accent.opacity(selected ? 0.24 : 0.10))
                                .frame(width: 24, height: 24)
                            Image(systemName: item.provider.symbol)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(selected ? item.provider.accent : .white.opacity(0.65))
                            if item.isActive || replying {
                                Circle()
                                    .fill(Color.green)
                                    .frame(width: 6, height: 6)
                                    .offset(x: 11, y: -11)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .help("\(item.provider.rawValue) · \(item.title)")
                }
            }
            .padding(.vertical, 2)
        }
        .frame(width: 36)
    }

    private func transcriptView(for session: AISession) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(session.messages) { msg in
                        if msg.role == .user {
                            HStack {
                                Spacer(minLength: 24)
                                Text(msg.text)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.white.opacity(0.92))
                                    .textSelection(.enabled)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                            }
                            .id(msg.id)
                        } else {
                            VStack(alignment: .leading, spacing: 4) {
                                if msg.stepCount > 0, let summary = msg.stepSummary {
                                    HStack(spacing: 5) {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.system(size: 9.5))
                                            .foregroundStyle(Color.green)
                                        Text("\(msg.stepCount) step\(msg.stepCount == 1 ? "" : "s")")
                                            .font(.system(size: 9.5, weight: .semibold))
                                        Text("· \(summary)")
                                            .font(.system(size: 9.5))
                                            .foregroundStyle(.white.opacity(0.55))
                                            .lineLimit(1)
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Color.white.opacity(0.06), in: Capsule())
                                }
                                Text(msg.text)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.white.opacity(0.86))
                                    .textSelection(.enabled)
                            }
                            .id(msg.id)
                        }
                    }

                    if session.isThinking || state.aiReplyingSessionID == session.id {
                        HStack(spacing: 6) {
                            ProgressView()
                                .controlSize(.mini)
                            Text("Thinking…")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(session.provider.accent)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(session.provider.accent.opacity(0.12), in: Capsule())
                        .id("thinking-pill")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .onChange(of: session.messages.count) { _, _ in
                if let lastID = session.messages.last?.id {
                    withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(lastID, anchor: .bottom) }
                }
            }
            .onAppear {
                if let lastID = session.messages.last?.id { proxy.scrollTo(lastID, anchor: .bottom) }
            }
        }
    }

    private func usageCard(for session: AISession) -> some View {
        HStack(spacing: 10) {
            usageTile("STEPS", value: "\(session.totalSteps)", accent: session.provider.accent)
            usageTile("INPUT", value: formatTokens(session.inputTokens), accent: .cyan)
            usageTile("OUTPUT", value: formatTokens(session.outputTokens), accent: .green)
            usageTile("STATUS", value: session.statusLine, accent: session.isActive ? .green : .white.opacity(0.65))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }

    private func usageTile(_ label: String, value: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.45))
            Text(value)
                .font(.system(size: 15, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(accent)
                .lineLimit(1)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6))
    }

    private func composerBar(for session: AISession) -> some View {
        HStack(spacing: 8) {
            Button {
                monitor.openInFinder(session)
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.75))
                    .frame(width: 26, height: 26)
                    .background(Color.white.opacity(0.08), in: Circle())
            }
            .buttonStyle(.plain)
            .help("Open session folder")

            HStack(spacing: 6) {
                TextField(
                    session.provider.canReplyDirectly
                        ? "Reply to \(session.provider.rawValue)..."
                        : "Open in \(session.provider.rawValue) to reply",
                    text: $replyText
                )
                .textFieldStyle(.plain)
                .font(.system(size: 11.5))
                .foregroundStyle(.white)
                .focused($composerFocused)
                .disabled(!session.provider.canReplyDirectly || state.aiReplyingSessionID == session.id)
                .onTapGesture {
                    onFocusTextField()
                    composerFocused = true
                }
                .onSubmit {
                    submitReply(for: session)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color.white.opacity(0.08), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(composerFocused ? 0.24 : 0.08), lineWidth: 0.7))

            Button {
                submitReply(for: session)
            } label: {
                Image(systemName: "paperplane.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background(
                        replyText.trimmingCharacters(in: .whitespaces).isEmpty || !session.provider.canReplyDirectly
                            ? Color.white.opacity(0.14)
                            : Color(red: 0.14, green: 0.50, blue: 0.96),
                        in: Circle()
                    )
            }
            .buttonStyle(.plain)
            .disabled(replyText.trimmingCharacters(in: .whitespaces).isEmpty || !session.provider.canReplyDirectly || state.aiReplyingSessionID == session.id)
        }
    }

    private func submitReply(for session: AISession) {
        let text = replyText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, session.provider.canReplyDirectly else { return }
        replyText = ""
        NotchSharePicker.performHaptic()
        monitor.sendReply(text, to: session)
    }

    private func formatTokens(_ count: Int) -> String {
        if count >= 1_000_000 { return String(format: "%.1fM", Double(count) / 1_000_000) }
        if count >= 1_000 { return String(format: "%.1fk", Double(count) / 1_000) }
        return "\(count)"
    }
}
