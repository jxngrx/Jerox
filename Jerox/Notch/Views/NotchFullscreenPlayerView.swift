import AppKit
import SwiftUI

/// Fullscreen Apple Music-style Media Player matching the exact reference layout.
final class NotchFullscreenPlayerController {
    static let shared = NotchFullscreenPlayerController()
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
        win.contentView = NSHostingView(rootView: NotchFullscreenPlayerView(state: state, media: media) { [weak self] in
            self?.close()
        })
        window = win
        escMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 {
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

private struct NotchFullscreenPlayerView: View {
    @Bindable var state: NotchState
    var media: NotchMediaMonitor
    var onClose: () -> Void

    @State private var appeared = false
    @State private var isFavorited = false
    @State private var showOutputPicker = false
    @State private var outputDevices: [NotchAudioOutputDevice] = []

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            GeometryReader { screenGeo in
                let w = screenGeo.size.width
                let h = screenGeo.size.height

                ZStack {
                    // Full-bleed sharp artwork (no blur)
                    if let art = state.artwork {
                        Image(nsImage: art)
                            .resizable()
                            .scaledToFill()
                            .frame(width: w, height: h)
                            .clipped()
                            .overlay(
                                LinearGradient(
                                    colors: [Color.black.opacity(0.22), .clear, Color.black.opacity(0.55)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                    } else {
                        LinearGradient(
                            colors: [state.artworkAccent.opacity(0.75), Color(red: 0.04, green: 0.06, blue: 0.14)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        .frame(width: w, height: h)
                    }

                    VStack(spacing: 0) {
                        // Top center grabber + clock & date right under the notch
                        VStack(spacing: 12) {
                            Capsule()
                                .fill(Color.white.opacity(0.42))
                                .frame(width: 44, height: 4.5)
                                .onTapGesture(perform: onClose)

                            HStack(spacing: 10) {
                                Text(ctx.date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute()))
                                    .font(.system(size: 20, weight: .bold, design: .rounded).monospacedDigit())
                                    .foregroundStyle(.white)
                                Text(ctx.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                                    .font(.system(size: 20, weight: .medium, design: .rounded))
                                    .foregroundStyle(.white.opacity(0.74))
                            }
                        }
                        .padding(.top, 44)

                        Spacer()

                        // Centered lower control stack (exact reference proportions)
                        VStack(spacing: 18) {
                            // Title / Artist + Star & More circles
                            HStack(alignment: .center) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(state.nowPlaying.hasTrack ? state.nowPlaying.title : "Nothing Playing")
                                        .font(.system(size: 24, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    Text(state.nowPlaying.hasTrack ? (state.nowPlaying.artist.isEmpty ? state.nowPlaying.source : state.nowPlaying.artist) : "Start music in any app")
                                        .font(.system(size: 19, weight: .regular))
                                        .foregroundStyle(.white.opacity(0.78))
                                        .lineLimit(1)
                                }
                                Spacer()
                                HStack(spacing: 10) {
                                    Button {
                                        isFavorited.toggle()
                                        NotchSharePicker.performHaptic()
                                    } label: {
                                        Image(systemName: isFavorited ? "star.fill" : "star")
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundStyle(isFavorited ? .yellow : .white)
                                            .frame(width: 34, height: 34)
                                            .background(Color.white.opacity(0.18), in: Circle())
                                    }
                                    .buttonStyle(.plain)

                                    Button {
                                        openPlayingApp()
                                    } label: {
                                        Image(systemName: "ellipsis")
                                            .font(.system(size: 14, weight: .bold))
                                            .foregroundStyle(.white)
                                            .frame(width: 34, height: 34)
                                            .background(Color.white.opacity(0.18), in: Circle())
                                    }
                                    .buttonStyle(.plain)
                                    .help("Open playing app")
                                }
                            }

                            // Scrub bar + inline timestamps below
                            VStack(spacing: 7) {
                                let duration = max(1, state.nowPlaying.duration)
                                let progress = state.nowPlaying.duration > 0 ? min(1, max(0, state.nowPlaying.position / duration)) : 0

                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Color.white.opacity(0.28))
                                        Capsule()
                                            .fill(Color.white.opacity(0.92))
                                            .frame(width: max(progress > 0 ? 6 : 0, geo.size.width * progress))
                                    }
                                    .contentShape(Rectangle())
                                    .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                                        guard state.nowPlaying.canSeek else { return }
                                        let frac = min(1, max(0, g.location.x / max(1, geo.size.width)))
                                        media.seek(to: frac * state.nowPlaying.duration)
                                    })
                                }
                                .frame(height: 6)

                                HStack {
                                    Text(formatClock(state.nowPlaying.position))
                                    Spacer()
                                    Text("-\(formatClock(max(0, state.nowPlaying.duration - state.nowPlaying.position)))")
                                }
                                .font(.system(size: 11.5, weight: .medium, design: .rounded).monospacedDigit())
                                .foregroundStyle(.white.opacity(0.75))
                            }

                            // Centered transport row: Shuffle, Prev, Play/Pause, Next, Repeat
                            HStack(spacing: 0) {
                                Button { media.poll() } label: {
                                    Image(systemName: "shuffle")
                                        .font(.system(size: 17, weight: .semibold))
                                        .foregroundStyle(.white.opacity(0.78))
                                }
                                .buttonStyle(.plain)

                                Spacer()

                                HStack(spacing: 42) {
                                    Button { media.previousTrack() } label: {
                                        Image(systemName: "backward.fill")
                                            .font(.system(size: 28, weight: .semibold))
                                            .foregroundStyle(.white)
                                    }
                                    .buttonStyle(.plain)

                                    Button { media.playPause() } label: {
                                        Image(systemName: state.nowPlaying.isPlaying ? "pause.fill" : "play.fill")
                                            .font(.system(size: 38, weight: .bold))
                                            .foregroundStyle(.white)
                                    }
                                    .buttonStyle(.plain)

                                    Button { media.nextTrack() } label: {
                                        Image(systemName: "forward.fill")
                                            .font(.system(size: 28, weight: .semibold))
                                            .foregroundStyle(.white)
                                    }
                                    .buttonStyle(.plain)
                                }

                                Spacer()

                                Button { media.poll() } label: {
                                    Image(systemName: "repeat")
                                        .font(.system(size: 17, weight: .semibold))
                                        .foregroundStyle(.white.opacity(0.78))
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.vertical, 6)

                            // Full-width minimal volume bar with low/high speaker icons
                            HStack(spacing: 12) {
                                Button {
                                    let muted = SystemAudioControl.toggleMute()
                                    state.isMuted = muted
                                    if !muted { state.volumeLevel = SystemAudioControl.getVolume() }
                                } label: {
                                    Image(systemName: state.isMuted ? "speaker.slash.fill" : "speaker.fill")
                                        .font(.system(size: 11))
                                        .foregroundStyle(.white.opacity(0.75))
                                }
                                .buttonStyle(.plain)

                                GeometryReader { geo in
                                    let vol = state.isMuted ? 0 : min(1, max(0, state.volumeLevel))
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Color.white.opacity(0.28))
                                        Capsule()
                                            .fill(Color.white.opacity(0.92))
                                            .frame(width: max(vol > 0.01 ? 6 : 0, geo.size.width * vol))
                                    }
                                    .contentShape(Rectangle())
                                    .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                                        let next = min(1, max(0, g.location.x / max(1, geo.size.width)))
                                        state.volumeLevel = next
                                        state.isMuted = next <= 0.01
                                        SystemAudioControl.setVolume(next)
                                    })
                                }
                                .frame(height: 5)

                                Image(systemName: "speaker.wave.3.fill")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.white.opacity(0.75))
                            }
                        }
                        .frame(maxWidth: 520)
                        .padding(.bottom, 6)

                        // Bottom corner floating glass controls
                        HStack {
                            Button {
                                outputDevices = NotchAudioDevices.outputDevices()
                                showOutputPicker.toggle()
                            } label: {
                                Image(systemName: "laptopcomputer")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 44, height: 44)
                                    .background(Color.white.opacity(0.16), in: Circle())
                                    .overlay(Circle().strokeBorder(Color.white.opacity(0.22), lineWidth: 0.7))
                            }
                            .buttonStyle(.plain)
                            .popover(isPresented: $showOutputPicker, arrowEdge: .top) {
                                VStack(alignment: .leading, spacing: 4) {
                                    ForEach(outputDevices) { dev in
                                        Button {
                                            NotchAudioDevices.setDefaultOutputDevice(dev.id)
                                            state.volumeLevel = SystemAudioControl.getVolume()
                                            state.isMuted = SystemAudioControl.isMuted()
                                            showOutputPicker = false
                                        } label: {
                                            HStack {
                                                Image(systemName: dev.symbol).frame(width: 16)
                                                Text(dev.name).lineLimit(1)
                                                Spacer()
                                                if dev.isDefault { Image(systemName: "checkmark").foregroundStyle(.green) }
                                            }
                                            .font(.system(size: 12))
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 5)
                                            .frame(minWidth: 200, alignment: .leading)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(6)
                            }

                            Spacer()

                            HStack(spacing: 18) {
                                Button { media.poll() } label: {
                                    Image(systemName: "quote.bubble")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(.white.opacity(0.82))
                                }
                                .buttonStyle(.plain)
                                Button { media.poll() } label: {
                                    Image(systemName: "list.bullet")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(.white.opacity(0.82))
                                }
                                .buttonStyle(.plain)
                                Button(action: onClose) {
                                    Image(systemName: "arrow.down.right.and.arrow.up.left")
                                        .font(.system(size: 13.5, weight: .semibold))
                                        .foregroundStyle(.white.opacity(0.92))
                                }
                                .buttonStyle(.plain)
                                .help("Close fullscreen player (Esc)")
                            }
                            .padding(.horizontal, 20)
                            .frame(height: 44)
                            .background(Color.white.opacity(0.16), in: Capsule())
                            .overlay(Capsule().strokeBorder(Color.white.opacity(0.22), lineWidth: 0.7))
                        }
                        .padding(.horizontal, 40)
                        .padding(.bottom, 28)
                    }
                    .frame(width: w, height: h)
                    .foregroundStyle(.white)
                }
                .frame(width: w, height: h)
            }
            .opacity(appeared ? 1 : 0)
            .scaleEffect(appeared ? 1 : 0.96)
            .onAppear {
                withAnimation(.spring(response: 0.36, dampingFraction: 0.84)) { appeared = true }
            }
        }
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
