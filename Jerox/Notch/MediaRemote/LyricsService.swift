import Foundation
import Observation

struct LyricLine: Identifiable, Equatable {
    let id = UUID()
    let time: TimeInterval
    let text: String
}

/// Optional time-synced lyrics fetcher using LRCLIB (https://lrclib.net).
/// Off by default; makes no network requests unless `notchLyricsEnabled` is enabled by the user.
@Observable
final class LyricsService {
    static let shared = LyricsService()

    var lines: [LyricLine] = []
    var statusNote = ""
    private var lastKey = ""

    private init() {}

    var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: "notchLyricsEnabled")
    }

    func fetchIfNeeded(title: String, artist: String) {
        guard isEnabled else {
            lines = []
            statusNote = ""
            return
        }
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanArtist = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else { return }
        let key = "\(cleanArtist)|\(cleanTitle)".lowercased()
        guard key != lastKey else { return }
        lastKey = key
        lines = []
        statusNote = "Loading…"

        Task {
            await loadFromLRCLIB(title: cleanTitle, artist: cleanArtist)
        }
    }

    func currentLine(at elapsed: TimeInterval) -> String? {
        guard !lines.isEmpty else { return nil }
        return lines.last(where: { $0.time <= elapsed })?.text
    }

    private func loadFromLRCLIB(title: String, artist: String) async {
        var comps = URLComponents(string: "https://lrclib.net/api/get")
        comps?.queryItems = [
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: artist),
        ]
        guard let url = comps?.url else { return }
        do {
            var req = URLRequest(url: url)
            req.timeoutInterval = 6
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard (resp as? HTTPURLResponse)?.statusCode == 200,
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                await MainActor.run { self.statusNote = "No lyrics found" }
                return
            }
            let synced = (json["syncedLyrics"] as? String) ?? ""
            let parsed = Self.parseLRC(synced)
            await MainActor.run {
                self.lines = parsed
                self.statusNote = parsed.isEmpty ? "No synced lyrics" : ""
            }
        } catch {
            await MainActor.run { self.statusNote = "Offline" }
        }
    }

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
            if !text.isEmpty {
                out.append(LyricLine(time: mins * 60 + secs, text: text))
            }
        }
        return out.sorted { $0.time < $1.time }
    }
}
