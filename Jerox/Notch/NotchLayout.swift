import CoreGraphics
import Foundation

/// The one place that knows how large the notch is. The view draws `size`; the window lets clicks through
/// everywhere `contains` is false. Pure geometry, checked by `make test`.
struct NotchLayout: Equatable {
    enum Shell: Equatable {
        case closed, battery, hud, notification, open(Page)
    }

    /// Open pages grouped by how they are sized.
    enum Page: CaseIterable {
        case jerox, media, list, typewriter, compact, standard, controls
    }

    static let dockGap: CGFloat = 6
    static let bubbleGap: CGFloat = 8
    static let lyricsWidth: CGFloat = 330

    var shell: Shell
    var notchWidth: CGFloat
    var notchHeight: CGFloat
    /// Size the user set in Settings for the open notch.
    var customWidth: CGFloat = 780
    var customHeight: CGFloat = 196
    var jeroxWidth: CGFloat = 0
    /// What the message on screen needs below the camera, and its least width.
    var message = CGSize(width: 320, height: 48)
    var showsLyrics = false
    /// Extra width of the closed notch while it shows an activity.
    var wing: CGFloat = 0
    var ear: CGFloat = 0
    var showsMirror = false
    var leadingBubble = false
    var trailingBubble = false
    var dock: CGSize = .zero

    var bubbleSize: CGFloat { notchHeight - 4 }

    var isOpen: Bool {
        if case .open = shell { return true }
        return false
    }

    var size: CGSize {
        switch shell {
        case .closed:
            // Ears extend outside the body width so compact content is never squeezed.
            return CGSize(width: notchWidth + wing + ear * 2, height: notchHeight)
        case .battery:
            return CGSize(width: notchWidth + 160, height: notchHeight)
        case .hud:
            // Only wider, never taller: nothing drops down over the window below.
            return CGSize(width: notchWidth + 196, height: notchHeight)
        case .notification:
            return CGSize(width: max(message.width, notchWidth + 186), height: notchHeight + message.height)
        case .open(let page):
            let base = switch page {
            case .jerox: CGSize(width: jeroxWidth, height: max(customHeight, 190))
            case .media: CGSize(width: min(max(customWidth, 400), 440) + (showsLyrics ? Self.lyricsWidth : 0), height: showsLyrics ? 210 : 186)
            case .list: CGSize(width: min(max(customWidth, 400), 440), height: 320)
            case .typewriter: CGSize(width: max(customWidth, 580), height: 264)
            case .compact: CGSize(width: max(customWidth, 620), height: 232)
            case .standard: CGSize(width: max(customWidth, 680), height: max(customHeight, 212))
            case .controls: CGSize(width: max(customWidth, 560), height: max(customHeight, 196))
            }
            return CGSize(width: base.width, height: showsMirror ? max(base.height, 224) : base.height)
        }
    }

    /// Everything that is drawn, measured from the top centre of the notch with y pointing down.
    var visibleRects: [CGRect] {
        let s = size
        var rects = [CGRect(x: -s.width / 2, y: 0, width: s.width, height: s.height)]
        if isOpen {
            rects.append(CGRect(x: -dock.width / 2, y: s.height + Self.dockGap, width: dock.width, height: dock.height))
        } else if shell == .closed {
            let b = bubbleSize
            if leadingBubble { rects.append(CGRect(x: -s.width / 2 - Self.bubbleGap - b, y: 2, width: b, height: b)) }
            if trailingBubble { rects.append(CGRect(x: s.width / 2 + Self.bubbleGap, y: 2, width: b, height: b)) }
        }
        return rects
    }

    /// A small margin while open bridges the gap above the dock, so the notch does not close on the way down.
    func contains(_ point: CGPoint) -> Bool {
        let margin: CGFloat = isOpen ? -4 : 0
        return visibleRects.contains { !$0.isEmpty && $0.insetBy(dx: margin, dy: margin).contains(point) }
    }

    static func selfCheck() {
        let shells: [Shell] = [.closed, .battery, .hud, .notification] + Page.allCases.map { .open($0) }
        for shell in shells {
            for mirror in [false, true] {
                var l = NotchLayout(shell: shell, notchWidth: 200, notchHeight: 33, jeroxWidth: 900, wing: 84, ear: 6, showsMirror: mirror)
                l.dock = CGSize(width: 460, height: 34)
                let s = l.size
                req(l.contains(CGPoint(x: 0, y: 1)), "\(shell) takes clicks at its top")
                req(l.contains(CGPoint(x: s.width / 2 - 1, y: s.height - 1)), "\(shell) takes clicks in its corner")
                req(!l.contains(CGPoint(x: s.width / 2 + 6, y: 10)), "\(shell) lets clicks through beside it")
                req(!l.contains(CGPoint(x: -s.width / 2 - 6, y: 10)), "\(shell) lets clicks through beside it")
                let dockY = s.height + dockGap + 17
                req(l.contains(CGPoint(x: 0, y: dockY)) == l.isOpen, "\(shell) dock is clickable only when open")
                req(!l.contains(CGPoint(x: 236, y: dockY)), "\(shell) lets clicks through beside the dock")
                req(!l.contains(CGPoint(x: 0, y: s.height + dockGap + 34 + 6)), "\(shell) lets clicks through below")
                if l.isOpen { req(l.contains(CGPoint(x: 0, y: s.height + dockGap / 2)), "\(shell) has no hole above the dock") }
            }
        }
        var media = NotchLayout(shell: .open(.media), notchWidth: 200, notchHeight: 33)
        let plain = media.size.width
        media.showsLyrics = true
        req(media.size.width == plain + lyricsWidth && media.contains(CGPoint(x: media.size.width / 2 - 1, y: 100)), "lyrics add clickable width")
        var l = NotchLayout(shell: .closed, notchWidth: 200, notchHeight: 33)
        req(!l.contains(CGPoint(x: 115, y: 10)), "no bubble, no click area")
        l.trailingBubble = true
        req(l.contains(CGPoint(x: 115, y: 10)) && !l.contains(CGPoint(x: -115, y: 10)), "only the visible bubble is clickable")
    }
}

/// Maps a rectangle drawn on a full-screen overlay (points from the top left of that screen)
/// to AppKit's global coordinates, on any screen of a multi-display desk.
func globalRect(fromTopLeft r: CGRect, on screen: CGRect) -> CGRect {
    CGRect(x: screen.minX + r.minX, y: screen.maxY - r.maxY, width: r.width, height: r.height)
}

#if !JEROX_CHECK
/// What the open notch shows: a tab, or the sound and display controls on top of it.
enum NotchPage: Hashable {
    case tab(NotchTab), controls

    var sizing: NotchLayout.Page {
        guard case .tab(let tab) = self else { return .controls }
        switch tab {
        case .nook: return .jerox
        case .home: return .media
        case .clipboard: return .list
        case .shelf: return .standard
        case .typewriter: return .typewriter
        case .countdowns, .more: return .compact
        case .ai, .calendar, .finance, .tools, .system: return .standard
        }
    }
}

enum ClosedActivity {
    case converting(Double), countdown(CountdownItem), focus, meeting(Int), music, files, standby, ai, nothing
}

extension NotchState {
    var isConverting: Bool {
        if case .running = conversionState { return true }
        return false
    }

    var upcomingMeetingMinutes: Int? {
        guard calendarAuthorized else { return nil }
        let now = Date()
        for event in events where !event.isAllDay {
            let minutes = Int((event.startDate.timeIntervalSince(now) / 60.0).rounded(.up))
            if minutes >= 0 && minutes <= 10 { return minutes }
        }
        return nil
    }

    /// The one thing the closed notch shows, most important first. AI sessions come last.
    var closedActivity: ClosedActivity {
        _ = themeVersion
        if case .running(_, _, let progress) = conversionState { return .converting(progress) }
        if let countdown = CountdownStore.shared.running { return .countdown(countdown) }
        if focusRunning { return .focus }
        if let minutes = upcomingMeetingMinutes { return .meeting(minutes) }
        if nowPlaying.isPlaying { return .music }
        if !shelfItems.isEmpty { return .files }
        if NotchPreferences.standbyMode != .minimal { return .standby }
        return aiSessions.contains(where: \.isActive) ? .ai : .nothing
    }

    /// Extra width of the closed notch for whatever it is showing. Does not depend on `mode`.
    var closedWing: CGFloat {
        switch closedActivity {
        case .converting: 92
        case .countdown: 120
        case .focus, .standby: 96
        case .meeting: 82
        case .music: 84
        case .files: 58
        case .ai: 74
        case .nothing: cameraInUse || micInUse ? 28 : 0
        }
    }

    var page: NotchPage { showControlsOverlay ? .controls : .tab(activeTab) }

    /// Pages that exist right now. The prepared one is built and laid out but not visible yet.
    var mountedPages: [NotchPage] {
        var pages = mode == .open ? [page] : []
        if let preparedPage, !pages.contains(preparedPage) { pages.append(preparedPage) }
        return pages
    }

    private func sizing(of page: NotchPage) -> NotchLayout.Page {
        page == .tab(.shelf) && trayListMode ? .list : page.sizing
    }

    var layout: NotchLayout {
        _ = themeVersion
        let shell: NotchLayout.Shell = switch mode {
        case .closed: .closed
        case .batteryPeek: .battery
        case .hudPeek: .hud
        case .notificationPeek: .notification
        case .open: .open(sizing(of: page))
        }
        return layout(shell)
    }

    func size(of page: NotchPage) -> CGSize { layout(.open(sizing(of: page))).size }

    private func layout(_ shell: NotchLayout.Shell) -> NotchLayout {
        let island = NotchPreferences.isDynamicIsland
        return NotchLayout(
            shell: shell,
            notchWidth: geometry.notchWidth,
            notchHeight: geometry.notchHeight,
            customWidth: NotchPreferences.expandedWidth,
            customHeight: NotchPreferences.expandedHeight,
            jeroxWidth: shell == .open(.jerox) ? NotchPreferences.nookContentWidth(maxScreenWidth: geometry.screenFrame.width) : 0,
            message: notificationPeek?.room ?? CGSize(width: 320, height: 48),
            showsLyrics: LyricsService.shared.isShowing,
            wing: closedWing,
            ear: !island && NotchPreferences.closedShowEars ? NotchPreferences.closedEarSize : 0,
            showsMirror: showMirror,
            leadingBubble: upcomingMeetingMinutes != nil,
            trailingBubble: focusRunning,
            dock: dockSize
        )
    }
}
#endif
