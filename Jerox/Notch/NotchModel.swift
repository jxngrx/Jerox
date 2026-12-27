import AppKit
import SwiftUI

enum NotchTab: String, CaseIterable, Identifiable {
    case nook = "Jerox"
    case home = "Media"
    case ai = "AI"
    case calendar = "Calendar"
    case countdowns = "Countdowns"
    case finance = "Finance"
    case shelf = "Tray"
    case clipboard = "Clipboard"
    case typewriter = "Typewriter"
    case tools = "Tools"
    case more = "More"
    case system = "Pulse"

    var id: String { rawValue }

    /// Shown name. The raw value is what settings and shortcuts store, so it stays.
    var title: String {
        switch self {
        case .more: "Utilities"
        case .system: "System"
        default: rawValue
        }
    }

    var symbol: String {
        switch self {
        case .nook: "lamp.desk.fill"
        case .home: "play.fill"
        case .ai: "bubble.left.and.text.bubble.right.fill"
        case .calendar: "calendar"
        case .countdowns: "hourglass"
        case .finance: "chart.line.uptrend.xyaxis"
        case .shelf: "tray.fill"
        case .clipboard: "doc.on.clipboard.fill"
        case .typewriter: "keyboard"
        case .tools: "sparkles"
        case .more: "wand.and.stars"
        case .system: "waveform.path.ecg"
        }
    }
}

enum NotchSurfaceStyle: String, CaseIterable, Identifiable {
    case solid = "Solid"
    case liquidGlass = "Liquid Glass"
    var id: String { rawValue }
}

enum NotchHUDStyle: String, CaseIterable, Identifiable {
    case minimalPill = "Minimal Pill"
    case compactWing = "Compact Wing"
    case accentGlow = "Accent Glow"
    var id: String { rawValue }
}

enum NookStatsStyle: String, CaseIterable, Identifiable {
    case graph = "Graph"
    case ring = "Ring"
    var id: String { rawValue }
}

enum AISessionsDockMode: String, CaseIterable, Identifiable {
    case notch = "In Notch"
    case sideEdge = "Side Edge Dock"
    var id: String { rawValue }
}

enum NotchStandbyMode: String, CaseIterable, Identifiable {
    case minimal = "Minimal"
    case clock = "Clock"
    case battery = "Battery"
    case cpu = "CPU"
    case ticker = "Ticker"
    var id: String { rawValue }
}

enum NotchMode: Equatable {
    case closed
    case batteryPeek
    case hudPeek
    case notificationPeek
    case open
}

struct NotchNotificationPeek: Equatable {
    let id = UUID()
    var symbol: String
    var title: String
    var subtitle: String = ""
    var tint: Color = .white
    var targetTab: NotchTab? = nil
    var artwork: NSImage? = nil
    var aiSessionID: String? = nil
    var badgeValue: Int? = nil

    static func == (lhs: NotchNotificationPeek, rhs: NotchNotificationPeek) -> Bool {
        lhs.id == rhs.id
    }
}

enum NotchSizePreset: String, CaseIterable, Identifiable {
    case auto = "Auto (Hardware)"
    case compact = "Compact (New MacBook)"
    case classic = "Classic Pro"
    case wide = "Wide Pill"
    case custom = "Custom"
    var id: String { rawValue }
}

enum NotchThemePreset: String, CaseIterable, Identifiable {
    case graymatter = "Graymatter"
    case obsidian = "Obsidian"
    case titanium = "Titanium"
    case midnight = "Midnight"
    case aurora = "Aurora (Animated)"
    case emerald = "Emerald Lab"
    case custom = "Custom"
    var id: String { rawValue }

    var baseColor: Color {
        switch self {
        case .graymatter: Color(red: 0.062, green: 0.068, blue: 0.086)
        case .obsidian: Color.black
        case .titanium: Color(red: 0.11, green: 0.125, blue: 0.155)
        case .midnight: Color(red: 0.04, green: 0.075, blue: 0.145)
        case .aurora: Color(red: 0.05, green: 0.04, blue: 0.12)
        case .emerald: Color(red: 0.035, green: 0.10, blue: 0.088)
        case .custom: NotchPreferences.customBGColor()
        }
    }

    var surfaceGradientEnd: Color {
        switch self {
        case .graymatter: Color(red: 0.11, green: 0.12, blue: 0.15)
        case .obsidian: Color(red: 0.04, green: 0.04, blue: 0.05)
        case .titanium: Color(red: 0.16, green: 0.18, blue: 0.22)
        case .midnight: Color(red: 0.07, green: 0.12, blue: 0.22)
        case .aurora: Color(red: 0.09, green: 0.06, blue: 0.22)
        case .emerald: Color(red: 0.06, green: 0.16, blue: 0.14)
        case .custom: NotchPreferences.customBGColor().opacity(0.85)
        }
    }

    var defaultAccent: Color {
        switch self {
        case .graymatter: Color(red: 0.72, green: 0.78, blue: 0.88)
        case .obsidian: Color(red: 0.04, green: 0.52, blue: 1.0)
        case .titanium: Color(red: 0.38, green: 0.76, blue: 1.0)
        case .midnight: Color(red: 0.32, green: 0.64, blue: 1.0)
        case .aurora: Color(red: 0.54, green: 0.44, blue: 1.0)
        case .emerald: Color(red: 0.20, green: 0.88, blue: 0.64)
        case .custom: Color(red: 0.04, green: 0.52, blue: 1.0)
        }
    }
}

enum NotchPreferences {
    static var preset: NotchSizePreset {
        NotchSizePreset(rawValue: UserDefaults.standard.string(forKey: "notchSizePreset") ?? "") ?? .auto
    }
    static var widthAdjust: Double { UserDefaults.standard.double(forKey: "notchWidthAdjust") }
    static var heightAdjust: Double { UserDefaults.standard.double(forKey: "notchHeightAdjust") }
    static var offsetX: Double { UserDefaults.standard.double(forKey: "notchOffsetX") }
    static var offsetY: Double { UserDefaults.standard.double(forKey: "notchOffsetY") }
    static var expandedWidth: Double {
        let v = UserDefaults.standard.double(forKey: "notchExpandedWidth")
        return v > 300 ? v : 780
    }
    static var expandedHeight: Double {
        let v = UserDefaults.standard.double(forKey: "notchExpandedHeight")
        return v > 120 ? v : 196
    }
    static var topRadius: Double {
        let obj = UserDefaults.standard.object(forKey: "notchTopRadius")
        return obj == nil ? 14 : UserDefaults.standard.double(forKey: "notchTopRadius")
    }
    static var bottomRadius: Double {
        let obj = UserDefaults.standard.object(forKey: "notchBottomRadius")
        return obj == nil ? 26 : UserDefaults.standard.double(forKey: "notchBottomRadius")
    }
    static var isDynamicIsland: Bool {
        UserDefaults.standard.string(forKey: "notchSilhouette") == "island"
    }
    static var closedShowEars: Bool {
        let obj = UserDefaults.standard.object(forKey: "notchClosedShowEars")
        return obj == nil ? true : UserDefaults.standard.bool(forKey: "notchClosedShowEars")
    }
    static var closedEarSize: Double {
        let obj = UserDefaults.standard.object(forKey: "notchClosedEarSize")
        return obj == nil ? 6 : UserDefaults.standard.double(forKey: "notchClosedEarSize")
    }
    static var expandedShowEars: Bool {
        let obj = UserDefaults.standard.object(forKey: "notchExpandedShowEars")
        return obj == nil ? true : UserDefaults.standard.bool(forKey: "notchExpandedShowEars")
    }
    static var closedBottomRadius: Double {
        let obj = UserDefaults.standard.object(forKey: "notchClosedBottomRadius")
        return obj == nil ? 10 : UserDefaults.standard.double(forKey: "notchClosedBottomRadius")
    }
    static var surfaceStyle: NotchSurfaceStyle {
        NotchSurfaceStyle(rawValue: UserDefaults.standard.string(forKey: "notchSurfaceStyle") ?? "") ?? .solid
    }
    static var standbyMode: NotchStandbyMode {
        NotchStandbyMode(rawValue: UserDefaults.standard.string(forKey: "notchStandbyMode") ?? "") ?? .minimal
    }
    static var hudStyle: NotchHUDStyle {
        NotchHUDStyle(rawValue: UserDefaults.standard.string(forKey: "notchHUDStyle") ?? "") ?? .minimalPill
    }
    static var trackPeekEnabled: Bool {
        let obj = UserDefaults.standard.object(forKey: "notchTrackPeek")
        return obj == nil ? true : UserDefaults.standard.bool(forKey: "notchTrackPeek")
    }
    static var aiAlertsEnabled: Bool {
        let obj = UserDefaults.standard.object(forKey: "notchAIAlerts")
        return obj == nil ? true : UserDefaults.standard.bool(forKey: "notchAIAlerts")
    }
    static var aiDockMode: AISessionsDockMode {
        AISessionsDockMode(rawValue: UserDefaults.standard.string(forKey: "notchAIDockMode") ?? "") ?? .notch
    }
    static var brightnessHUDEnabled: Bool {
        let obj = UserDefaults.standard.object(forKey: "notchBrightnessHUD")
        return obj == nil ? true : UserDefaults.standard.bool(forKey: "notchBrightnessHUD")
    }
    static var unlockPeekEnabled: Bool {
        let obj = UserDefaults.standard.object(forKey: "notchUnlockPeek")
        return obj == nil ? true : UserDefaults.standard.bool(forKey: "notchUnlockPeek")
    }
    static var swipeGesturesEnabled: Bool {
        let obj = UserDefaults.standard.object(forKey: "notchSwipeGestures")
        return obj == nil ? true : UserDefaults.standard.bool(forKey: "notchSwipeGestures")
    }
    static var hapticsEnabled: Bool {
        let obj = UserDefaults.standard.object(forKey: "notchHaptics")
        return obj == nil ? true : UserDefaults.standard.bool(forKey: "notchHaptics")
    }
    static var nookShowMedia: Bool {
        let obj = UserDefaults.standard.object(forKey: "nookShowMedia")
        return obj == nil ? true : UserDefaults.standard.bool(forKey: "nookShowMedia")
    }
    static var nookShowStats: Bool {
        let obj = UserDefaults.standard.object(forKey: "nookShowStats")
        return obj == nil ? true : UserDefaults.standard.bool(forKey: "nookShowStats")
    }
    static var nookShowFocus: Bool {
        let obj = UserDefaults.standard.object(forKey: "nookShowFocus")
        return obj == nil ? true : UserDefaults.standard.bool(forKey: "nookShowFocus")
    }
    static var nookShowTodos: Bool {
        let obj = UserDefaults.standard.object(forKey: "nookShowTodos")
        return obj == nil ? false : UserDefaults.standard.bool(forKey: "nookShowTodos")
    }
    static var nookAutoDeleteDoneTodos: Bool {
        let obj = UserDefaults.standard.object(forKey: "nookAutoDeleteDoneTodos")
        return obj == nil ? true : UserDefaults.standard.bool(forKey: "nookAutoDeleteDoneTodos")
    }
    static var nookShowWater: Bool {
        let obj = UserDefaults.standard.object(forKey: "nookShowWater")
        return obj == nil ? false : UserDefaults.standard.bool(forKey: "nookShowWater")
    }
    static var nookShowPlant: Bool {
        let obj = UserDefaults.standard.object(forKey: "nookShowPlant")
        return obj == nil ? false : UserDefaults.standard.bool(forKey: "nookShowPlant")
    }
    static var nookShowStayAwake: Bool {
        UserDefaults.standard.bool(forKey: "nookShowStayAwake")
    }
    static var nookShowClock: Bool {
        UserDefaults.standard.bool(forKey: "nookShowClock")
    }
    static var nookShowNote: Bool {
        UserDefaults.standard.bool(forKey: "nookShowNote")
    }
    static var nookShowCalendar: Bool {
        UserDefaults.standard.bool(forKey: "nookShowCalendar")
    }
    static var nookShowYouTubeSubs: Bool {
        let obj = UserDefaults.standard.object(forKey: "nookShowYouTubeSubs")
        return obj == nil ? false : UserDefaults.standard.bool(forKey: "nookShowYouTubeSubs")
    }
    static var nookYouTubeChannel: String {
        UserDefaults.standard.string(forKey: "nookYouTubeChannel") ?? ""
    }
    static var nookYouTubeAPIKey: String {
        UserDefaults.standard.string(forKey: "nookYouTubeAPIKey") ?? ""
    }
    static var nookStatsStyle: NookStatsStyle {
        NookStatsStyle(rawValue: UserDefaults.standard.string(forKey: "nookStatsStyle") ?? "") ?? .graph
    }
    static var nookStatsShowCPU: Bool {
        let obj = UserDefaults.standard.object(forKey: "nookStatsShowCPU")
        return obj == nil ? true : UserDefaults.standard.bool(forKey: "nookStatsShowCPU")
    }
    static var nookStatsShowBattery: Bool {
        let obj = UserDefaults.standard.object(forKey: "nookStatsShowBattery")
        return obj == nil ? true : UserDefaults.standard.bool(forKey: "nookStatsShowBattery")
    }
    static var nookStatsShowStorage: Bool {
        let obj = UserDefaults.standard.object(forKey: "nookStatsShowStorage")
        return obj == nil ? true : UserDefaults.standard.bool(forKey: "nookStatsShowStorage")
    }
    static var nookStatsShowRAM: Bool {
        UserDefaults.standard.bool(forKey: "nookStatsShowRAM")
    }
    static var nookStatsShowNetwork: Bool {
        UserDefaults.standard.bool(forKey: "nookStatsShowNetwork")
    }
    static var nookStatsTileCount: Int {
        var c = 0
        if nookStatsShowCPU { c += 1 }
        if nookStatsShowBattery { c += 1 }
        if nookStatsShowStorage { c += 1 }
        if nookStatsShowRAM { c += 1 }
        if nookStatsShowNetwork { c += 1 }
        return c
    }
    static var nookStatsWidth: CGFloat {
        let c = nookStatsTileCount
        guard c > 0 else { return 0 }
        return CGFloat(c) * 70 + CGFloat(c - 1) * 8
    }
    static func nookContentWidth(maxScreenWidth: CGFloat) -> CGFloat {
        var widths: [CGFloat] = []
        if nookShowMedia { widths.append(192) }
        if nookShowStats && nookStatsWidth > 0 { widths.append(nookStatsWidth) }
        if nookShowFocus { widths.append(178) }
        if nookShowTodos { widths.append(176) }
        if nookShowWater { widths.append(82) }
        if nookShowPlant { widths.append(82) }
        if nookShowStayAwake { widths.append(82) }
        if nookShowClock { widths.append(96) }
        if nookShowNote { widths.append(150) }
        if nookShowCalendar { widths.append(120) }
        if nookShowYouTubeSubs { widths.append(142) }
        for custom in CustomNotchWidgetStore.load() where custom.enabled {
            widths.append(CGFloat(custom.width))
        }
        let dividers = max(0, min(3, widths.count - 1))
        let sum = widths.reduce(0, +) + CGFloat(max(0, widths.count - 1)) * 12 + CGFloat(dividers) * 13 + 80
        let maxAllowed = max(600, maxScreenWidth - 16)
        return widths.isEmpty ? 320 : min(maxAllowed, max(240, sum))
    }
    static var waterCupsToday: Int {
        let today = Calendar.current.startOfDay(for: Date()).timeIntervalSince1970
        guard abs(UserDefaults.standard.double(forKey: "nookWaterDay") - today) < 1 else { return 0 }
        return UserDefaults.standard.integer(forKey: "nookWaterCups")
    }
    static func addWaterCup() {
        let today = Calendar.current.startOfDay(for: Date()).timeIntervalSince1970
        let next = waterCupsToday + 1
        UserDefaults.standard.set(today, forKey: "nookWaterDay")
        UserDefaults.standard.set(next, forKey: "nookWaterCups")
    }
    static var plantWateredToday: Bool {
        let today = Calendar.current.startOfDay(for: Date()).timeIntervalSince1970
        return abs(UserDefaults.standard.double(forKey: "nookPlantDay") - today) < 1
    }
    static func togglePlantWatered() {
        let today = Calendar.current.startOfDay(for: Date()).timeIntervalSince1970
        UserDefaults.standard.set(plantWateredToday ? 0 : today, forKey: "nookPlantDay")
    }
    static var waterReminderEnabled: Bool {
        let obj = UserDefaults.standard.object(forKey: "notchWaterReminder")
        return obj == nil ? true : UserDefaults.standard.bool(forKey: "notchWaterReminder")
    }
    static var waterIntervalMinutes: Int {
        let v = UserDefaults.standard.integer(forKey: "notchWaterIntervalMinutes")
        return v >= 10 ? v : 30
    }
    static var eyeBreakEnabled: Bool {
        let obj = UserDefaults.standard.object(forKey: "notchEyeBreak")
        return obj == nil ? true : UserDefaults.standard.bool(forKey: "notchEyeBreak")
    }
    static var postureReminderEnabled: Bool {
        let obj = UserDefaults.standard.object(forKey: "notchPostureReminder")
        return obj == nil ? true : UserDefaults.standard.bool(forKey: "notchPostureReminder")
    }
    static var followCursorScreen: Bool {
        UserDefaults.standard.bool(forKey: "notchFollowCursorScreen")
    }
    static var focusSyncKeepAwake: Bool {
        let obj = UserDefaults.standard.object(forKey: "notchFocusSyncKeepAwake")
        return obj == nil ? true : UserDefaults.standard.bool(forKey: "notchFocusSyncKeepAwake")
    }
    static var pinnedClipIDs: Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: "notchPinnedClipIDs") ?? [])
    }
    static func togglePinClip(_ id: String) {
        var set = pinnedClipIDs
        if !set.insert(id).inserted { set.remove(id) }
        UserDefaults.standard.set(Array(set), forKey: "notchPinnedClipIDs")
    }
    static var focusMinutesToday: Int {
        let today = Calendar.current.startOfDay(for: Date()).timeIntervalSince1970
        let savedDay = UserDefaults.standard.double(forKey: "notchFocusStatsDay")
        guard abs(savedDay - today) < 1 else { return 0 }
        return UserDefaults.standard.integer(forKey: "notchFocusMinutesToday")
    }
    static var focusStreakDays: Int {
        UserDefaults.standard.integer(forKey: "notchFocusStreakDays")
    }
    static func recordFocusSession(minutes: Int) {
        guard minutes > 0 else { return }
        let cal = Calendar.current
        let todayStart = cal.startOfDay(for: Date())
        let savedDayTime = UserDefaults.standard.double(forKey: "notchFocusStatsDay")
        let savedDay = savedDayTime > 0 ? Date(timeIntervalSince1970: savedDayTime) : nil
        var streak = UserDefaults.standard.integer(forKey: "notchFocusStreakDays")
        var totalToday = focusMinutesToday
        if let savedDay, cal.isDate(savedDay, inSameDayAs: todayStart) {
            totalToday += minutes
        } else {
            totalToday = minutes
            if let savedDay, let yesterday = cal.date(byAdding: .day, value: -1, to: todayStart),
               cal.isDate(savedDay, inSameDayAs: yesterday) {
                streak += 1
            } else {
                streak = 1
            }
            UserDefaults.standard.set(max(1, streak), forKey: "notchFocusStreakDays")
        }
        UserDefaults.standard.set(todayStart.timeIntervalSince1970, forKey: "notchFocusStatsDay")
        UserDefaults.standard.set(totalToday, forKey: "notchFocusMinutesToday")
    }
    static var themePreset: NotchThemePreset {
        NotchThemePreset(rawValue: UserDefaults.standard.string(forKey: "notchTheme") ?? "") ?? .obsidian
    }
    static var bgOpacity: Double {
        let obj = UserDefaults.standard.object(forKey: "notchBGOpacity")
        return obj == nil ? 0.96 : max(0.65, min(1.0, UserDefaults.standard.double(forKey: "notchBGOpacity")))
    }

    static func customBGColor() -> Color {
        let hex = UserDefaults.standard.string(forKey: "notchCustomBGHex") ?? "#101218"
        if let rgba = parseColor(hex) {
            return Color(red: rgba.r, green: rgba.g, blue: rgba.b)
        }
        return Color(red: 0.062, green: 0.068, blue: 0.086)
    }

    static func saveCustomBGColor(_ color: Color) {
        let ns = NSColor(color).usingColorSpace(.sRGB) ?? .black
        let hex = String(format: "#%02x%02x%02x", Int((ns.redComponent * 255).rounded()), Int((ns.greenComponent * 255).rounded()), Int((ns.blueComponent * 255).rounded()))
        UserDefaults.standard.set(hex, forKey: "notchCustomBGHex")
        UserDefaults.standard.set(NotchThemePreset.custom.rawValue, forKey: "notchTheme")
    }

    static func resetAlignment() {
        for k in ["notchSizePreset", "notchWidthAdjust", "notchHeightAdjust", "notchOffsetX", "notchOffsetY", "notchExpandedWidth", "notchExpandedHeight", "notchTopRadius", "notchBottomRadius"] {
            UserDefaults.standard.removeObject(forKey: k)
        }
    }
}

struct NotchGeometry {
    var notchWidth: CGFloat
    var notchHeight: CGFloat
    var hasPhysicalNotch: Bool
    var screenFrame: NSRect

    static func current(for screen: NSScreen? = nil) -> NotchGeometry {
        let target = screen ?? NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main ?? NSScreen.screens[0]
        let frame = target.frame
        let safeTop = target.safeAreaInsets.top
        let preset = NotchPreferences.preset
        var baseW: CGFloat
        var baseH: CGFloat
        let hasNotch = safeTop > 0

        if hasNotch, let left = target.auxiliaryTopLeftArea, let right = target.auxiliaryTopRightArea {
            baseW = max(130, right.minX - left.maxX) + 18 // Account for concave ears
            baseH = max(28, safeTop)
        } else {
            baseW = 190
            baseH = 30
        }

        switch preset {
        case .auto: break
        case .compact:
            baseW = 158
            baseH = hasNotch ? max(26, safeTop - 2) : 26
        case .classic:
            baseW = 216
            baseH = hasNotch ? max(32, safeTop) : 32
        case .wide:
            baseW = 256
            baseH = hasNotch ? max(34, safeTop + 2) : 34
        case .custom:
            break
        }

        return NotchGeometry(
            notchWidth: max(110, baseW + CGFloat(NotchPreferences.widthAdjust)),
            notchHeight: max(22, baseH + CGFloat(NotchPreferences.heightAdjust)),
            hasPhysicalNotch: hasNotch,
            screenFrame: frame
        )
    }
}

/// Iconic MacBook notch silhouette with smooth concave top ears and rounded bottom corners.
struct NotchShape: Shape {
    var topCornerRadius: CGFloat
    var bottomCornerRadius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(topCornerRadius, bottomCornerRadius) }
        set {
            topCornerRadius = newValue.first
            bottomCornerRadius = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let top = max(0, min(topCornerRadius, rect.width / 4, rect.height / 2))
        let bottom = max(0, min(bottomCornerRadius, rect.width / 2 - top, rect.height - top))
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + top, y: rect.minY + top),
            control: CGPoint(x: rect.minX + top, y: rect.minY)
        )
        path.addLine(to: CGPoint(x: rect.minX + top, y: rect.maxY - bottom))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + top + bottom, y: rect.maxY),
            control: CGPoint(x: rect.minX + top, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: rect.maxX - top - bottom, y: rect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX - top, y: rect.maxY - bottom),
            control: CGPoint(x: rect.maxX - top, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: rect.maxX - top, y: rect.minY + top))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY),
            control: CGPoint(x: rect.maxX - top, y: rect.minY)
        )
        path.closeSubpath()
        return path
    }
}

struct NowPlayingInfo: Equatable {
    var source: String = ""
    var bundleIdentifier: String = ""
    var title: String = ""
    var artist: String = ""
    var album: String = ""
    var isPlaying: Bool = false
    var duration: Double = 0
    var canSeek: Bool = false
    var hasTrack: Bool { !title.isEmpty }
}

struct BatteryStatus: Equatable {
    var percent: Int = 100
    var isCharging: Bool = false
    var isPluggedIn: Bool = false
    var timeRemainingMinutes: Int?
    /// False until a battery was actually read, so a made-up 100 % is never shown.
    var hasBattery: Bool = false

    var statusText: String {
        isCharging ? "Charging" : isPluggedIn ? "Plugged in, not charging" : "On battery"
    }
}

struct SystemTelemetry: Equatable {
    var cpuPercent: Double = 0
    var memoryUsedGB: Double = 0
    var memoryTotalGB: Double = 16
    var uptimeHours: Double = 0
    var diskUsedGB: Double = 0
    var diskTotalGB: Double = 0
    var diskFreeGB: Double = 0
    /// Empty until the connection was checked.
    var netName: String = ""
    var netConnected: Bool = false
    var netSpeedKBs: Double = 0

    // Percentages, or nil before the first reading.
    var cpu: Double? { memoryUsedGB > 0 ? cpuPercent : nil }
    var memory: Double? { memoryUsedGB > 0 ? min(100, memoryUsedGB / max(1, memoryTotalGB) * 100) : nil }
    var disk: Double? { diskTotalGB > 0 ? min(100, diskUsedGB / diskTotalGB * 100) : nil }
    var netSymbol: String { netName.isEmpty ? "network" : !netConnected ? "wifi.slash" : netName == "Wi-Fi" ? "wifi" : "network" }
}

struct NotchHUDInfo: Equatable {
    var symbol: String = "speaker.wave.2.fill"
    var value: Double = 0.5
    var label: String = "Volume"
}

struct NotchCalendarEvent: Identifiable, Equatable {
    let id: String
    let title: String
    let startDate: Date
    let endDate: Date
    let isAllDay: Bool
    let colorHex: String
    let meetingURL: URL?
}

struct YouTubeSubSnapshot: Equatable {
    var channelName: String = ""
    var subscriberText: String = ""
    var lastUpdated: Date? = nil
    var errorMessage: String? = nil
    var isLoading: Bool = false
}

@Observable
final class NotchState {
    var mode: NotchMode = .closed
    var activeTab: NotchTab = .nook
    var geometry: NotchGeometry = NotchGeometry.current()
    var themeVersion: Int = 0
    var showMirror = false
    var showControlsOverlay = false
    var isFileDragHovering = false
    var isDropTargeted = false
    var isAirDropTargeted = false
    var isHovered = false
    var shelfItems: [URL] = []
    var nowPlaying = NowPlayingInfo()
    /// Changes every second while music plays, so it is kept out of `nowPlaying`, which the whole notch reads.
    var playbackPosition: Double = 0
    var cameraInUse = false
    var micInUse = false
    /// Page about to be shown; see `NotchWindowController.prepare`.
    var preparedPage: NotchPage?
    /// Measured size of the dock pill, for the click area.
    @ObservationIgnored var dockSize: CGSize = .zero
    var artwork: NSImage?
    var artworkAccent: Color = Color(red: 0.72, green: 0.78, blue: 0.88)
    var mediaHint: String = ""
    var battery = BatteryStatus()
    var telemetry = SystemTelemetry()
    var cpuHistory: [Double] = Array(repeating: 0, count: 24)
    var hud = NotchHUDInfo()
    var notificationPeek: NotchNotificationPeek?
    var events: [NotchCalendarEvent] = []
    var monthEventDays: Set<Int> = []
    var calendarAuthorized = false
    var selectedDayOffset = 0
    var focusRemaining: Int = 0
    var focusTotal: Int = 0
    var focusRunning: Bool = false
    var focusMode: Int = 0 // 0 = Focus, 1 = Break
    var focusSelectedMinutes: Int = 10
    var focusSoundMuted: Bool = false
    var volumeLevel: Double = 0.5
    var isMuted: Bool = false
    var brightnessLevel: Double = 0.7
    var aiSessions: [AISession] = []
    var selectedAISessionID: String?
    var aiReplyingSessionID: String?
    var conversionState: NotchConversionState = .idle
    var trayListMode = false
    var isWidgetGalleryOpen = false
    var todos: [NotchTodoItem] = NotchTodoStore.load()
    var youtubeSubs = YouTubeSubSnapshot()
}
