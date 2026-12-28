import AppKit
import SwiftUI

/// Image 2-inspired minimal, cute Alcove-style Media player with smooth scrubbing,
/// artwork-tinted accents, click-to-open app, and live CoreAudio output device switcher.
struct NotchMediaPlayerView: View {
    @Bindable var state: NotchState
    var media: NotchMediaMonitor

    @State private var isScrubbing = false
    @State private var showOutputPicker = false
    @State private var outputDevices: [NotchAudioOutputDevice] = []

    var body: some View {
        HStack(spacing: 18) {
            player
            if LyricsService.shared.isShowing {
                NotchLyricsView(state: state, media: media)
                    .frame(width: NotchLayout.lyricsWidth - 18)
                    .transition(.opacity)
            }
        }
    }

    private var player: some View {
        VStack(spacing: 12) {
            // Top row: artwork + title/artist + live waveform
            HStack(spacing: 14) {
                ZStack {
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
                        Image(systemName: state.nowPlaying.hasTrack ? "waveform" : "music.note")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                }
                .frame(width: 58, height: 58)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.15), lineWidth: 0.7))
                .shadow(color: state.artworkAccent.opacity(state.nowPlaying.isPlaying ? 0.34 : 0.14), radius: 14, y: 6)
                .contentShape(Rectangle())
                .onTapGesture { openPlayingApp() }
                .help("Open playing app")

                VStack(alignment: .leading, spacing: 2) {
                    Text(state.nowPlaying.hasTrack ? state.nowPlaying.title : "Nothing playing")
                        .font(.system(size: 16, weight: .bold))
                        .tracking(-0.2)
                        .lineLimit(1)

                    if state.nowPlaying.hasTrack {
                        Text([state.nowPlaying.artist.isEmpty ? state.nowPlaying.source : state.nowPlaying.artist, LyricsService.shared.note].compactMap(\.self).joined(separator: " · "))
                            .font(.system(size: NotchStyle.title, weight: .medium))
                            .foregroundStyle(state.artworkAccent)
                            .lineLimit(1)
                    } else if !state.mediaHint.isEmpty {
                        Button { media.poll() } label: {
                            Text(state.mediaHint)
                                .font(.system(size: NotchStyle.body, weight: .medium))
                                .foregroundStyle(.orange)
                                .lineLimit(1)
                        }
                        .buttonStyle(.plain)
                    } else {
                        Text("Apple Music · Spotify · Chrome · Arc · Safari")
                            .font(.system(size: NotchStyle.body))
                            .foregroundStyle(.white.opacity(0.45))
                            .lineLimit(1)
                    }
                }

                Spacer()

                if state.nowPlaying.hasTrack { LyricsButton(tint: state.artworkAccent) }

                Button {
                    NotchFullscreenPlayerController.shared.toggle(state: state, media: media)
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: NotchStyle.body, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.6))
                }
                .buttonStyle(.plain)
                .help("Fullscreen player")

                CuteWaveformBars(active: state.nowPlaying.isPlaying, color: state.artworkAccent)
                    .frame(width: 28, height: 18)
            }

            // Middle row: inline elapsed / scrub bar / remaining
            if state.nowPlaying.duration > 0 {
                let progress = min(1, max(0, state.playbackPosition / state.nowPlaying.duration))
                HStack(spacing: 12) {
                    Text(formatClock(state.playbackPosition))
                        .font(.system(size: NotchStyle.body, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(state.artworkAccent.opacity(0.9))
                        .frame(width: 34, alignment: .leading)

                    GeometryReader { geo in
                        let width = max(1, geo.size.width)
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.14))
                            Capsule()
                                .fill(Color.white.opacity(0.94))
                                .frame(width: max(6, width * progress))
                        }
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { gesture in
                                    guard state.nowPlaying.canSeek else { return }
                                    isScrubbing = true
                                    let frac = min(1, max(0, gesture.location.x / width))
                                    state.playbackPosition = frac * state.nowPlaying.duration
                                }
                                .onEnded { gesture in
                                    guard state.nowPlaying.canSeek else { return }
                                    isScrubbing = false
                                    let frac = min(1, max(0, gesture.location.x / width))
                                    media.seek(to: frac * state.nowPlaying.duration)
                                }
                        )
                    }
                    .frame(height: isScrubbing ? 7 : 5)
                    .animation(.easeOut(duration: 0.12), value: isScrubbing)

                    Text("-\(formatClock(max(0, state.nowPlaying.duration - state.playbackPosition)))")
                        .font(.system(size: NotchStyle.body, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(state.artworkAccent.opacity(0.9))
                        .frame(width: 40, alignment: .trailing)
                }
            }

            // Bottom row: bold cute centered transport controls + Audio Output Picker
            HStack(spacing: 32) {
                Button { media.poll() } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: NotchStyle.title, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.55))
                }
                .buttonStyle(.plain)
                .help("Refresh Now Playing")

                Button {
                    NotchSharePicker.performHaptic()
                    media.previousTrack()
                } label: {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                }
                .buttonStyle(.plain)

                Button {
                    NotchSharePicker.performHaptic()
                    media.playPause()
                } label: {
                    Image(systemName: state.nowPlaying.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 36, height: 32)
                }
                .buttonStyle(.plain)

                Button {
                    NotchSharePicker.performHaptic()
                    media.nextTrack()
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                }
                .buttonStyle(.plain)

                Button {
                    outputDevices = NotchAudioDevices.outputDevices()
                    showOutputPicker.toggle()
                } label: {
                    Image(systemName: "airplayaudio")
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(showOutputPicker ? state.artworkAccent : .white.opacity(0.65))
                }
                .buttonStyle(.plain)
                .help("Switch audio output")
                .popover(isPresented: $showOutputPicker, arrowEdge: .bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Audio Output")
                            .font(.system(size: NotchStyle.caption, weight: .bold, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 8)
                            .padding(.top, 4)
                        ForEach(outputDevices) { dev in
                            Button {
                                NotchAudioDevices.setDefaultOutputDevice(dev.id)
                                state.volumeLevel = SystemAudioControl.getVolume()
                                state.isMuted = SystemAudioControl.isMuted()
                                showOutputPicker = false
                                NotchSharePicker.performHaptic()
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: dev.symbol)
                                        .frame(width: 16)
                                    Text(dev.name)
                                        .lineLimit(1)
                                    Spacer()
                                    if dev.isDefault {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: NotchStyle.caption, weight: .bold))
                                            .foregroundStyle(.green)
                                    }
                                }
                                .font(.system(size: NotchStyle.body))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .frame(minWidth: 200, alignment: .leading)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(6)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 14)
        .frame(maxHeight: .infinity, alignment: .center)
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

struct CuteWaveformBars: View {
    var active: Bool
    var color: Color

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.08, paused: !active)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 2.5) {
                ForEach(0..<4, id: \.self) { i in
                    let h: CGFloat = active ? (5 + 12 * CGFloat(abs(sin(t * 5.2 + Double(i) * 1.15)))) : 4
                    Capsule().fill(color).frame(width: 3, height: h)
                }
            }
        }
    }
}
