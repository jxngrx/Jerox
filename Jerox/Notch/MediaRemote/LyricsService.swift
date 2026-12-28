import Foundation
import Observation

struct LyricLine: Identifiable, Equatable {
    let id = UUID()
    let time: TimeInterval
    let text: String
}

/// Lyrics that follow the song, from LRCLIB (https://lrclib.net). Off by default: no request is made
/// until the user turns lyrics on in the music tab or in Settings.
@Observable
final class LyricsService {
    static let shared = LyricsService()

    enum Status { case off, loading, none, offline, ready }
    private(set) var lines: [LyricLine] = []
    private(set) var status = Status.off
    private var isOn = UserDefaults.standard.bool(forKey: "notchLyricsEnabled")
    private var song = NowPlayingInfo()
    private var search: Task<Void, Never>?

    /// The notch makes room for lyrics only when there are some.
    var isShowing: Bool { status == .ready }

    /// Why there are no lyrics, when they are on.
    var note: String? {
        switch status { case .none: "No lyrics"; case .offline: "Lyrics offline"; default: nil }
    }

    func setOn(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: "notchLyricsEnabled")
        guard on != isOn else { return }
        isOn = on
        load()
    }

    func songChanged(to new: NowPlayingInfo) {
        let same = new.title == song.title && new.artist == song.artist && abs(new.duration - song.duration) < 1
        song = new
        // The button is also a retry after being offline.
        if !same { load() }
    }

    func retry() { load() }

    private func load() {
        search?.cancel()
        lines = []
        guard isOn else { status = .off; return }
        guard song.hasTrack else { status = .none; return }
        status = .loading
        search = Task { @MainActor [song] in
            let found = await Self.find(song)
            guard !Task.isCancelled else { return }   // the next song is already playing
            switch found {
            case .success(let found):
                lines = found
                status = found.isEmpty ? .none : .ready
            case .failure:
                status = .offline
            }
        }
    }

    private struct Hit: Decodable {
        let trackName: String?
        let artistName: String?
        let duration: Double?
        let syncedLyrics: String?
    }

    private static func find(_ song: NowPlayingInfo) async -> Result<[LyricLine], Error> {
        var url = URLComponents(string: "https://lrclib.net/api/search")!
        // "Artist - Song" is a video title; its channel name would only spoil the search.
        url.queryItems = [URLQueryItem(name: "q", value: MusicArtwork.plain(song.title.contains(" - ") ? song.title : song.title + " " + song.artist))]
        do {
            var request = URLRequest(url: url.url!)
            request.timeoutInterval = 10
            let (data, _) = try await URLSession.shared.data(for: request)
            let hits = try JSONDecoder().decode([Hit].self, from: data).filter { hit in
                !(hit.syncedLyrics ?? "").isEmpty && MusicArtwork.matches(
                    .init(trackName: hit.trackName, artistName: hit.artistName, artworkUrl100: nil), title: song.title, artist: song.artist)
            }
            // Another length is another recording, and its lines would come at the wrong time.
            func difference(_ hit: Hit) -> Double { song.duration > 0 ? abs((hit.duration ?? 0) - song.duration) : 0 }
            guard let best = hits.min(by: { difference($0) < difference($1) }), difference(best) <= 8 else { return .success([]) }
            return .success(parseLRC(best.syncedLyrics ?? ""))
        } catch {
            return .failure(error)
        }
    }

    /// Index of the line being sung.
    func current(at position: TimeInterval) -> Int? { lines.lastIndex { $0.time <= position } }

    #if JEROX_HARNESS
    static let harnessSample = [(40, "First example line"), (52, "Second example line"), (60, "The line being sung right now"), (66, "A later line that is long enough to wrap onto two"), (72, "♪"), (80, "Last example line")]
        .map { LyricLine(time: $0.0, text: $0.1) }
    func harnessFill(_ sample: [LyricLine]) { lines = sample; status = sample.isEmpty ? .none : .ready }
    #endif

    static func parseLRC(_ lrc: String) -> [LyricLine] {
        guard !lrc.isEmpty else { return [] }
        let pattern = #"^\[(\d{1,2}):(\d{2}(?:\.\d{1,3})?)\]\s*(.*)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        var out: [LyricLine] = []
        for rawLine in lrc.split(whereSeparator: \.isNewline) {
            let line = String(rawLine)
            let range = NSRange(line.startIndex..., in: line)
            guard let m = regex.firstMatch(in: line, range: range),
                  let minR = Range(m.range(at: 1), in: line),
                  let secR = Range(m.range(at: 2), in: line),
                  let txtR = Range(m.range(at: 3), in: line),
                  let mins = Double(line[minR]),
                  let secs = Double(line[secR]) else { continue }
            let text = line[txtR].trimmingCharacters(in: .whitespaces)
            // An empty line is a break in the singing.
            out.append(LyricLine(time: mins * 60 + secs, text: text.isEmpty ? "♪" : text))
        }
        return out.sorted { $0.time < $1.time }
    }
}
