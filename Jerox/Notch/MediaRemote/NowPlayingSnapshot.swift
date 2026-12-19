import Foundation

struct NowPlayingSnapshot: Equatable, Sendable {
    let bundleIdentifier: String?
    let parentApplicationBundleIdentifier: String?
    let applicationName: String?
    let processIdentifier: Int32
    let title: String?
    let artist: String?
    let album: String?
    let duration: Double
    let elapsedTime: Double
    let timestamp: Date?
    let playbackRate: Double
    let isPlaying: Bool
    let artworkData: Data?
    let artworkMIMEType: String?
    let artworkIdentifier: String?
    let artworkUnchanged: Bool
    let artworkCleared: Bool
    let supportedCommands: Set<NowPlayingCommand>

    var hasTrack: Bool {
        guard let title else { return false }
        return !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var canSeek: Bool {
        duration > 0 && supportedCommands.contains(.seekToPlaybackPosition)
    }

    var displayApplicationName: String {
        if let name = applicationName, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return name
        }
        if let bundle = bundleIdentifier {
            switch bundle {
            case "com.apple.Music": return "Music"
            case "com.spotify.client": return "Spotify"
            case "com.google.Chrome": return "Google Chrome"
            case "company.thebrowser.Browser": return "Arc"
            case "com.brave.Browser": return "Brave Browser"
            case "com.apple.Safari": return "Safari"
            case "com.microsoft.edgemac": return "Microsoft Edge"
            case "com.vivaldi.Vivaldi": return "Vivaldi"
            case "com.operasoftware.Opera": return "Opera"
            case "org.videolan.vlc": return "VLC"
            default:
                return bundle.components(separatedBy: ".").last ?? bundle
            }
        }
        return "Now Playing"
    }

    func estimatedPosition(at date: Date = Date()) -> Double {
        let base = max(0, elapsedTime)
        guard isPlaying, let timestamp else {
            return duration > 0 ? min(duration, base) : base
        }
        let rate = playbackRate > 0 ? playbackRate : 1.0
        let advanced = base + max(0, date.timeIntervalSince(timestamp)) * rate
        return duration > 0 ? min(duration, max(0, advanced)) : max(0, advanced)
    }
}
