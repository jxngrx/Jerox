import Foundation

enum MediaRemoteAdapterStatus: Equatable, Sendable {
    case idle
    case starting
    case streaming
    case unavailable(String)
    case stopped
}
