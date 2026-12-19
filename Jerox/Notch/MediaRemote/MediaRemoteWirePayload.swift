import Foundation

struct MediaRemoteWirePayload: Decodable {
    let playing: Bool?
    let processIdentifier: Int32?
    let bundleIdentifier: String?
    let parentApplicationBundleIdentifier: String?
    let applicationName: String?
    let title: String?
    let artist: String?
    let album: String?
    let duration: Double?
    let elapsedTime: Double?
    let timestamp: Double?
    let playbackRate: Double?
    let artworkData: String?
    let artworkMIMEType: String?
    let artworkIdentifier: String?
    let artworkUnchanged: Bool?
    let artworkCleared: Bool?
    let supportedCommands: [Int]?
    let error: String?

    func toSnapshot(previousArtwork: Data?, previousMIME: String?, previousID: String?) -> NowPlayingSnapshot {
        let unchanged = artworkUnchanged ?? false
        let cleared = artworkCleared ?? false

        let resolvedData: Data?
        let resolvedMIME: String?
        let resolvedID: String?

        if unchanged {
            resolvedData = previousArtwork
            resolvedMIME = artworkMIMEType ?? previousMIME
            resolvedID = artworkIdentifier ?? previousID
        } else if let base64 = artworkData, !base64.isEmpty, let decoded = Data(base64Encoded: base64) {
            resolvedData = decoded
            resolvedMIME = artworkMIMEType
            resolvedID = artworkIdentifier
        } else if cleared {
            resolvedData = nil
            resolvedMIME = nil
            resolvedID = nil
        } else {
            resolvedData = nil
            resolvedMIME = nil
            resolvedID = nil
        }

        let rate = playbackRate ?? ((playing ?? false) ? 1.0 : 0.0)
        let isPlaying = playing ?? (rate > 0.01)
        let commands = Set((supportedCommands ?? []).compactMap(NowPlayingCommand.init(rawValue:)))
        let ts = timestamp.map { Date(timeIntervalSince1970: $0) }

        return NowPlayingSnapshot(
            bundleIdentifier: bundleIdentifier,
            parentApplicationBundleIdentifier: parentApplicationBundleIdentifier,
            applicationName: applicationName,
            processIdentifier: processIdentifier ?? 0,
            title: title,
            artist: artist,
            album: album,
            duration: max(0, duration ?? 0),
            elapsedTime: max(0, elapsedTime ?? 0),
            timestamp: ts,
            playbackRate: rate,
            isPlaying: isPlaying,
            artworkData: resolvedData,
            artworkMIMEType: resolvedMIME,
            artworkIdentifier: resolvedID,
            artworkUnchanged: unchanged,
            artworkCleared: cleared,
            supportedCommands: commands
        )
    }
}
