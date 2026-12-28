import Foundation

/// The small breaks Jerox reminds you of.
enum WellnessKind: String, Codable, CaseIterable {
    case water, eyes, posture, breathe
}

/// A number of a widget that people can set, such as a goal or a time.
struct WidgetNumber {
    let key: String
    let standard: Double
    let range: ClosedRange<Double>
    var step = 1.0

    var value: Int { Int(clamp(UserDefaults.standard.object(forKey: key) as? Double ?? standard)) }
    func clamp(_ raw: Double) -> Double { min(range.upperBound, max(range.lowerBound, (raw / step).rounded() * step)) }

    static let waterGoal = WidgetNumber(key: "waterGoal", standard: 8, range: 1...20)
    static let waterEvery = WidgetNumber(key: "notchWaterIntervalMinutes", standard: 30, range: 10...120, step: 5)
    static let eyesEvery = WidgetNumber(key: "eyesEveryMinutes", standard: 20, range: 10...90, step: 5)
    static let eyesSeconds = WidgetNumber(key: "eyesSeconds", standard: 20, range: 10...60, step: 5)
    static let postureEvery = WidgetNumber(key: "postureEveryMinutes", standard: 45, range: 10...120, step: 5)
    static let breatheMinutes = WidgetNumber(key: "breatheMinutes", standard: 1, range: 1...10)
    static let focusMinutes = WidgetNumber(key: "focusMinutes", standard: 10, range: 5...90, step: 5)
    static let breakMinutes = WidgetNumber(key: "breakMinutes", standard: 5, range: 1...30)
    static let plantDays = WidgetNumber(key: "plantEveryDays", standard: 1, range: 1...30)
    static let all = [waterGoal, waterEvery, eyesEvery, eyesSeconds, postureEvery, breatheMinutes, focusMinutes, breakMinutes, plantDays]
}

/// Points for looking after yourself: ten per break, a level every hundred, a streak for days in a row.
struct Wellness: Codable, Equatable {
    static let reward = 10
    static let cooldown: TimeInterval = 5 * 60

    var total = 0
    private(set) var today = 0
    private(set) var streak = 0
    private(set) var day: Date?
    private(set) var last: [String: Date] = [:]

    var level: Int { total / 100 + 1 }
    /// 0 to 1 on the way to the next level.
    var progress: Double { Double(total % 100) / 100 }

    func today(at now: Date = Date(), calendar: Calendar = .current) -> Int {
        day.map { calendar.isDate($0, inSameDayAs: now) } == true ? today : 0
    }

    /// A streak ends when a whole day was missed.
    func streak(at now: Date = Date(), calendar: Calendar = .current) -> Int {
        guard let day, let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: day), to: calendar.startOfDay(for: now)).day else { return 0 }
        return days <= 1 ? streak : 0
    }

    /// The points earned: none when the same break was just taken, so tapping fast wins nothing.
    mutating func earn(_ kind: WellnessKind, at now: Date = Date(), calendar: Calendar = .current) -> Int {
        if let before = last[kind.rawValue], now.timeIntervalSince(before) < Self.cooldown { return 0 }
        let isNewDay = day.map { calendar.isDate($0, inSameDayAs: now) } != true
        if isNewDay {
            streak = streak(at: now, calendar: calendar) + 1
            today = 0
        }
        day = now
        last[kind.rawValue] = now
        today += Self.reward
        total += Self.reward
        return Self.reward
    }

    static func selfCheck() {
        req(WidgetNumber.all.allSatisfy { $0.clamp($0.standard) == $0.standard }, "every standard value can be set")
        req(WidgetNumber.waterEvery.clamp(33) == 35 && WidgetNumber.waterGoal.clamp(99) == 20, "numbers stay on their steps and in range")
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let noon = Date(timeIntervalSince1970: 1_700_000_000), dayLater: TimeInterval = 86_400
        var w = Wellness()
        req(w.streak(at: noon, calendar: utc) == 0 && w.level == 1, "starts empty")
        req(w.earn(.water, at: noon, calendar: utc) == 10, "a break earns points")
        req(w.earn(.water, at: noon + 60, calendar: utc) == 0, "the same break again does not")
        req(w.earn(.eyes, at: noon + 60, calendar: utc) == 10 && w.today(at: noon + 90, calendar: utc) == 20, "another break does")
        _ = w.earn(.water, at: noon + dayLater, calendar: utc)
        req(w.streak(at: noon + dayLater, calendar: utc) == 2 && w.today(at: noon + dayLater, calendar: utc) == 10, "next day")
        req(w.streak(at: noon + 2 * dayLater, calendar: utc) == 2, "today is not lost yet")
        req(w.streak(at: noon + 4 * dayLater, calendar: utc) == 0, "a missed day ends the streak")
        _ = w.earn(.water, at: noon + 4 * dayLater, calendar: utc)
        req(w.streak(at: noon + 4 * dayLater, calendar: utc) == 1 && w.total == 40, "starts again, points stay")
        w.total = 230
        req(w.level == 3 && abs(w.progress - 0.3) < 0.001, "levels")
    }
}
