import AppKit
import SwiftUI

/// Image 10-inspired Ambient Lock-Screen-Style Dashboard overlay (clock, Now Playing, Focus & Stay Awake pills).
/// Runs as a dismissible fullscreen overlay since macOS prevents third-party apps from drawing over the real OS lock shield.
final class NotchAmbientScreenController {
    static let shared = NotchAmbientScreenController()
    private var window: NSWindow?
    private var escMonitor: Any?

    func toggle(state: NotchState, media: NotchMediaMonitor) {
        if let window, window.isVisible {
            close()
            return
        }
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main ?? NSScreen.screens[0]
        let win = NSWindow(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        win.level = .screenSaver
        win.isOpaque = false
        win.backgroundColor = .clear
        win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        win.contentView = NSHostingView(rootView: NotchAmbientScreenView(state: state, media: media) { [weak self] in
            self?.close()
        })
        window = win
        escMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 { // Escape
                self?.close()
                return nil
            }
            return event
        }
        NSApp.activate(ignoringOtherApps: true)
        win.makeKeyAndOrderFront(nil)
    }

    func close() {
        if let escMonitor { NSEvent.removeMonitor(escMonitor) }
        escMonitor = nil
        window?.orderOut(nil)
        window = nil
    }
}

private struct NotchAmbientScreenView: View {
    @Bindable var state: NotchState
    var media: NotchMediaMonitor
    var onClose: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            ZStack {
                LinearGradient(
                    colors: [Color(red: 0.04, green: 0.06, blue: 0.24), Color.black],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()

                VStack(spacing: 18) {
                    Spacer()

                    Text(ctx.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.75))

                    Text(ctx.date.formatted(.dateTime.hour().minute()))
                        .font(.system(size: 96, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.92))

                    HStack(spacing: 14) {
                        if state.battery.hasBattery {
                            Label("\(state.battery.percent)%", systemImage: state.battery.isPluggedIn ? "battery.100.bolt" : "battery.75")
                        }
                        if state.aiSessions.contains(where: \.isActive) {
                            Label("\(state.aiSessions.filter(\.isActive).count) AI active", systemImage: "sparkle")
                        }
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.70))

                    Spacer()

                    // Live Activity pills (Image 10)
                    VStack(spacing: 10) {
                        if state.nowPlaying.hasTrack {
                            HStack(spacing: 12) {
                                if let art = state.artwork {
                                    Image(nsImage: art).resizable().scaledToFill()
                                        .frame(width: 40, height: 40)
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(state.nowPlaying.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                                    Text(state.nowPlaying.artist).font(.system(size: 11)).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
                                }
                                Spacer()
                                Button { media.playPause() } label: {
                                    Image(systemName: state.nowPlaying.isPlaying ? "pause.fill" : "play.fill").font(.system(size: 16))
                                }.buttonStyle(.plain)
                                Button { media.nextTrack() } label: {
                                    Image(systemName: "forward.fill").font(.system(size: 14))
                                }.buttonStyle(.plain)
                            }
                            .padding(12)
                            .frame(width: 300)
                            .background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.16), lineWidth: 0.7))
                        }

                        if KeepAwakeService.shared.isActive {
                            HStack(spacing: 8) {
                                Image(systemName: "cup.and.saucer.fill").foregroundStyle(.orange)
                                Text("Stay Awake").font(.system(size: 12, weight: .semibold))
                            }
                            .padding(.horizontal, 16).padding(.vertical, 8)
                            .background(Color.black.opacity(0.55), in: Capsule())
                        }

                        if state.focusRunning {
                            HStack(spacing: 8) {
                                Image(systemName: "timer").foregroundStyle(.orange)
                                Text(String(format: "Focus %d:%02d", state.focusRemaining / 60, state.focusRemaining % 60))
                                    .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
                            }
                            .padding(.horizontal, 16).padding(.vertical, 8)
                            .background(Color.black.opacity(0.55), in: Capsule())
                        }
                    }
                    .padding(.bottom, 50)

                    Text("Click anywhere or press Esc to close")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.35))
                        .padding(.bottom, 24)
                }
                .foregroundStyle(.white)
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: onClose)
            .onExitCommand(perform: onClose)
        }
    }
}
