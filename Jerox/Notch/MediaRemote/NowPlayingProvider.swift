import Foundation

protocol NowPlayingProvider: AnyObject {
    var onSnapshot: ((NowPlayingSnapshot) -> Void)? { get set }
    var onStatusChange: ((MediaRemoteAdapterStatus) -> Void)? { get set }

    func start()
    func stop()
    func refresh()
    func send(_ command: NowPlayingCommand)
    func seek(to seconds: Double)
}
