import AppKit
import SwiftUI

/// Apps hand macOS a small cover. The full-screen player looks up the original in Apple's public music catalogue (no key).
enum MusicArtwork {
    private struct Reply: Decodable { let results: [Track] }
    struct Track: Decodable {
        let trackName: String?
        let artistName: String?
        let artworkUrl100: String?
    }

    /// nil when offline or when no track clearly matches: a wrong cover is worse than a small one.
    static func fullSize(title: String, artist: String) async -> NSImage? {
        var search = URLComponents(string: "https://itunes.apple.com/search")!
        search.queryItems = [
            // "Artist - Song" is a video title; its channel name would only spoil the search.
            URLQueryItem(name: "term", value: plain(title.contains(" - ") ? title : title + " " + artist)),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "limit", value: "10"),
            URLQueryItem(name: "country", value: Locale.current.region?.identifier ?? "US"),
        ]
        guard !title.isEmpty, let url = search.url,
              let (data, _) = try? await URLSession.shared.data(from: url),
              let reply = try? JSONDecoder().decode(Reply.self, from: data),
              let small = reply.results.first(where: { matches($0, title: title, artist: artist) })?.artworkUrl100,
              // The server answers with the largest it has, up to this size.
              let large = URL(string: small.replacingOccurrences(of: "100x100bb", with: "3000x3000bb")), large.scheme == "https",
              let (image, _) = try? await URLSession.shared.data(from: large) else { return nil }
        return NSImage(data: image)
    }

    /// The found song and one of its artists must both appear in what is playing; video titles often hold both.
    static func matches(_ track: Track, title: String, artist: String) -> Bool {
        let playing = " " + plain(title + " " + artist) + " "
        let name = plain(track.trackName ?? "")
        let joined = playing.replacingOccurrences(of: " ", with: "") // "TheWeekndVEVO"
        let artists = (track.artistName ?? "").components(separatedBy: CharacterSet(charactersIn: "&,")).map {
            plain($0).replacingOccurrences(of: " ", with: "")
        }
        return !name.isEmpty && playing.contains(" \(name) ") && artists.contains { !$0.isEmpty && joined.contains($0) }
    }

    /// Lowercase words without accents, punctuation or "(Official Video)".
    static func plain(_ text: String) -> String {
        text.replacingOccurrences(of: "\\([^)]*\\)|\\[[^\\]]*\\]", with: " ", options: .regularExpression)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .replacingOccurrences(of: "['’]", with: "", options: .regularExpression)
            .components(separatedBy: CharacterSet.alphanumerics.union(.nonBaseCharacters).inverted).filter { !$0.isEmpty }.joined(separator: " ")
    }

    #if DEBUG
    static func selfCheck() {
        func match(_ name: String, _ by: String, _ title: String, _ artist: String) -> Bool {
            matches(Track(trackName: name, artistName: by, artworkUrl100: nil), title: title, artist: artist)
        }
        assert(match("Blinding Lights", "The Weeknd", "The Weeknd - Blinding Lights (Official Video)", "TheWeekndVEVO"))
        assert(match("Tum Hi Ho (From \"Aashiqui 2\")", "Mithoon & Arijit Singh", "Tum Hi Ho", "Arijit Singh"))
        assert(!match("Blinding Lights", "Karaoke Band", "Blinding Lights", "The Weeknd"), "cover version")
        assert(!match("Lights", "The Weeknd", "Starboy", "The Weeknd"), "other song")
        assert(!match("", "", "", ""))
    }
    #endif
}

/// Fills the screen with a large cover; a small one is shown at a size it can carry, over a soft copy of itself.
struct ArtworkBackdrop: View {
    let art: NSImage
    var showsCover = true

    private var isLarge: Bool { (art.representations.map(\.pixelsWide).max() ?? 0) >= 1000 }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Image(nsImage: art).resizable().interpolation(.high).scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .blur(radius: isLarge ? 0 : 60, opaque: true)
                    .clipped()
                if !isLarge, showsCover {
                    let side = min(geo.size.height * 0.4, 420)
                    Image(nsImage: art).resizable().interpolation(.high).scaledToFill()
                        .frame(width: side, height: side)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .shadow(color: .black.opacity(0.45), radius: 30, y: 14)
                        .position(x: geo.size.width / 2, y: geo.size.height * 0.37)
                }
            }
        }
    }
}
