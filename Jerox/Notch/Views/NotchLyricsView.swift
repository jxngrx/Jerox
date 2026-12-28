import SwiftUI

/// Lyrics beside the player, or large and centered in the fullscreen player.
/// The line being sung stays in the middle. Tap a line to jump there.
struct NotchLyricsView: View {
    var state: NotchState
    var media: NotchMediaMonitor
    var large = false
    private let lyrics = LyricsService.shared

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.2)) { _ in
            Lines(lines: lyrics.lines, current: lyrics.current(at: (media.position ?? state.playbackPosition) + 0.15), tint: state.artworkAccent, large: large) { line in
                if state.nowPlaying.canSeek { media.seek(to: line.time) }
            }
            .equatable()
        }
    }

    /// Redrawn only when the line changes, not five times a second.
    private struct Lines: View, Equatable {
        let lines: [LyricLine]
        let current: Int?
        let tint: Color
        let large: Bool
        let jump: (LyricLine) -> Void

        static func == (a: Lines, b: Lines) -> Bool { a.current == b.current && a.lines == b.lines && a.tint == b.tint }

        var body: some View {
            ScrollViewReader { scroll in
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: large ? .center : .leading, spacing: large ? 22 : 9) {
                        ForEach(Array(lines.enumerated()), id: \.element.id) { index, line in
                            let isNow = index == current
                            Text(line.text)
                                .font(.system(size: large ? 34 : 15.5, weight: .bold, design: .rounded))
                                .foregroundStyle(isNow ? .white : .white.opacity((index < current ?? 0 ? 0.22 : 0.38) + (large ? 0.16 : 0)))
                                .multilineTextAlignment(large ? .center : .leading)
                                .scaleEffect(isNow ? 1 : 0.94, anchor: large ? .center : .leading)
                                .frame(maxWidth: .infinity, alignment: large ? .center : .leading)
                                .contentShape(Rectangle())
                                .onTapGesture { jump(line) }
                                .id(index)
                        }
                    }
                    .padding(.vertical, large ? 340 : 62)   // room to bring the first and last line to the middle
                    .animation(MotionTokens.switchModule, value: current)
                }
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.24),
                                             .init(color: .black, location: 0.76), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
                .onChange(of: current, initial: true) { old, new in
                    withAnimation(old == new ? nil : MotionTokens.open) { scroll.scrollTo(new ?? 0, anchor: .center) }
                }
            }
            .accessibilityLabel("Lyrics")
        }
    }
}

/// Turns lyrics on and off, and says why there are none.
struct LyricsButton: View {
    var tint: Color
    var large = false
    private let lyrics = LyricsService.shared

    var body: some View {
        Button {
            withAnimation(MotionTokens.switchModule) {
                lyrics.status == .offline ? lyrics.retry() : lyrics.setOn(lyrics.status == .off)
            }
            NotchSharePicker.performHaptic()
        } label: {
            Image(systemName: lyrics.status == .off ? "quote.bubble" : "quote.bubble.fill")
                .symbolEffect(.pulse, isActive: lyrics.status == .loading)
                .font(.system(size: large ? 14 : 11, weight: .semibold))
                .foregroundStyle(lyrics.status == .ready ? tint : .white.opacity(large ? 1 : 0.6))
                .padding(.horizontal, 8)
                .frame(minWidth: large ? 34 : 28, minHeight: large ? 34 : 24)
                .background(.white.opacity((lyrics.status == .ready ? 0.14 : 0.07) + (large ? 0.11 : 0)), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(lyrics.status == .off ? "Show lyrics. Looks up the song title on lrclib.net" : lyrics.status == .offline ? "Try again" : "Hide lyrics")
        .accessibilityLabel("Lyrics")
        .accessibilityValue(lyrics.note ?? (lyrics.status == .ready ? "On" : lyrics.status == .off ? "Off" : "Loading"))
    }
}
