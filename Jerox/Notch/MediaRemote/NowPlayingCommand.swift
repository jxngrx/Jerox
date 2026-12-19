import Foundation

enum NowPlayingCommand: Int, Sendable, CaseIterable {
    case play = 0
    case pause = 1
    case togglePlayPause = 2
    case stop = 3
    case nextTrack = 4
    case previousTrack = 5
    case seekToPlaybackPosition = 24
}
