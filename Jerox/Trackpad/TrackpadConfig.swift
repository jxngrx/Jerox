import Foundation
import SwiftUI

enum TrackpadTriggerKey: String, CaseIterable, Identifiable, Codable {
    case rightCommand = "Right ⌘"
    case leftCommand = "Left ⌘"
    case anyCommand = "Any ⌘"
    case option = "⌥ Option"
    case control = "⌃ Control"

    var id: String { rawValue }
}

enum TrackpadAction: String, CaseIterable, Identifiable, Codable {
    case none
    case notes
    case screenshot
    case showDesktop
    case playPause
    case mute
    case nextTrack
    case previousTrack
    case clipboard
    case jeroxHub
    case keepAwake
    case commandPalette
    case brightness
    case volume
    case seekMedia

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .none: "Disabled"
        case .notes: "Notes"
        case .screenshot: "Screenshot"
        case .showDesktop: "Show Desktop"
        case .playPause: "Play/Pause"
        case .mute: "Mute"
        case .nextTrack: "Next Track"
        case .previousTrack: "Previous Track"
        case .clipboard: "Clipboard"
        case .jeroxHub: "Jerox Hub"
        case .keepAwake: "Keep Awake"
        case .commandPalette: "Command Palette"
        case .brightness: "Brightness"
        case .volume: "Volume"
        case .seekMedia: "Seek Media / Video"
        }
    }

    var symbol: String {
        switch self {
        case .none: "slash.circle"
        case .notes: "doc.text"
        case .screenshot: "viewfinder"
        case .showDesktop: "macwindow"
        case .playPause: "playpause.fill"
        case .mute: "speaker.slash.fill"
        case .nextTrack: "forward.fill"
        case .previousTrack: "backward.fill"
        case .clipboard: "doc.on.clipboard"
        case .jeroxHub: "lamp.desk.fill"
        case .keepAwake: "cup.and.saucer.fill"
        case .commandPalette: "magnifyingglass"
        case .brightness: "sun.max.fill"
        case .volume: "speaker.wave.3.fill"
        case .seekMedia: "backward.end.alt.fill"
        }
    }

    static var tapActions: [TrackpadAction] {
        [.notes, .screenshot, .showDesktop, .playPause, .mute, .nextTrack, .previousTrack, .clipboard, .jeroxHub, .keepAwake, .commandPalette, .none]
    }

    static var sliderActions: [TrackpadAction] {
        [.brightness, .volume, .seekMedia, .none]
    }
}

struct TrackpadZone: Identifiable, Codable, Equatable {
    let id: String
    var label: String
    var action: TrackpadAction
    var isEnabled: Bool
}

struct TrackpadConfig: Codable, Equatable {
    var enabled: Bool = true
    var triggerKey: TrackpadTriggerKey = .rightCommand
    var edgeThickness: Double = 0.16
    var showLiveFeedback: Bool = true
    var topZones: [TrackpadZone] = [
        TrackpadZone(id: "top0", label: "Notes", action: .notes, isEnabled: true),
        TrackpadZone(id: "top1", label: "Screenshot", action: .screenshot, isEnabled: true),
        TrackpadZone(id: "top2", label: "Show Desktop", action: .showDesktop, isEnabled: true),
        TrackpadZone(id: "top3", label: "Play/Pause", action: .playPause, isEnabled: true),
        TrackpadZone(id: "top4", label: "Mute", action: .mute, isEnabled: true),
    ]
    var leftZone = TrackpadZone(id: "left", label: "Brightness", action: .brightness, isEnabled: true)
    var rightZone = TrackpadZone(id: "right", label: "Volume", action: .volume, isEnabled: true)
    var bottomZone = TrackpadZone(id: "bottom", label: "Move through a video", action: .seekMedia, isEnabled: true)

    static let defaults = TrackpadConfig()
    private static let storageKey = "jeroxTrackpadConfigV1"

    static func load() -> TrackpadConfig {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode(TrackpadConfig.self, from: data) else {
            return .defaults
        }
        return decoded
    }

    func save() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        UserDefaults.standard.set(data, forKey: Self.storageKey)
    }
}
