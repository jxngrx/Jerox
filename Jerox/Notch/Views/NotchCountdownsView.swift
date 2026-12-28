import Foundation
import Observation
import SwiftUI

struct CountdownItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var symbol: String
    var colorHex: UInt32
    var targetDate: Date?
    var remainingWhenPaused: TimeInterval?
    var isPaused: Bool = false
    /// The full length, for the ring. Missing in countdowns made by older versions.
    var total: TimeInterval?

    func remaining(at now: Date) -> TimeInterval {
        if isPaused { return max(0, remainingWhenPaused ?? 0) }
        guard let targetDate else { return 0 }
        return max(0, targetDate.timeIntervalSince(now))
    }

    var color: Color {
        Color(
            red: Double((colorHex >> 16) & 0xFF) / 255.0,
            green: Double((colorHex >> 8) & 0xFF) / 255.0,
            blue: Double(colorHex & 0xFF) / 255.0
        )
    }
}

@Observable
final class CountdownStore {
    static let shared = CountdownStore()
    private static let key = "jeroxCountdownsV1"

    var items: [CountdownItem] = [] {
        didSet { save(); schedule() }
    }
    /// Called when a countdown reaches zero while Jerox runs.
    @ObservationIgnored var onDone: ((CountdownItem) -> Void)? { didSet { schedule() } }
    @ObservationIgnored private var alarm: Timer?
    /// The next one to end, for the closed notch. One that ends in days would hide everything else there.
    private(set) var running: CountdownItem?
    private static let soon: TimeInterval = 86_400

    private func schedule() {
        alarm?.invalidate()
        let now = Date()
        guard let next = items.filter({ !$0.isPaused && $0.remaining(at: now) > 0 }).min(by: { $0.remaining(at: now) < $1.remaining(at: now) }),
              let due = next.targetDate else { running = nil; return }
        let isSoon = next.remaining(at: now) <= Self.soon
        running = isSoon ? next : nil
        let timer = Timer(fire: isSoon ? due : due - Self.soon, interval: 0, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.schedule()
            if isSoon { self.items.filter { !$0.isPaused && $0.targetDate == due }.forEach { self.onDone?($0) } }
        }
        RunLoop.main.add(timer, forMode: .common)
        alarm = timer
    }

    func restart(_ id: UUID) {
        guard let i = items.firstIndex(where: { $0.id == id }), let total = items[i].total else { return }
        items[i].targetDate = Date() + total
        items[i].isPaused = false
    }

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let decoded = try? JSONDecoder().decode([CountdownItem].self, from: data) {
            items = decoded
        }
    }

    func addDuration(title: String, seconds: Int, symbol: String, colorHex: UInt32) {
        let secs = TimeInterval(max(1, seconds))
        items.insert(
            CountdownItem(
                title: title.isEmpty ? "Countdown" : title,
                symbol: symbol,
                colorHex: colorHex,
                targetDate: Date().addingTimeInterval(secs),
                remainingWhenPaused: secs,
                isPaused: false,
                total: secs
            ),
            at: 0
        )
    }

    func addDate(title: String, target: Date, symbol: String, colorHex: UInt32) {
        items.insert(
            CountdownItem(
                title: title.isEmpty ? "Event" : title,
                symbol: symbol,
                colorHex: colorHex,
                targetDate: target,
                remainingWhenPaused: max(0, target.timeIntervalSinceNow),
                isPaused: false,
                total: max(1, target.timeIntervalSinceNow)
            ),
            at: 0
        )
    }

    func togglePause(_ id: UUID) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        if items[idx].isPaused {
            let rem = max(0, items[idx].remainingWhenPaused ?? 0)
            items[idx].targetDate = Date().addingTimeInterval(rem)
            items[idx].isPaused = false
        } else {
            let rem = items[idx].remaining(at: Date())
            items[idx].remainingWhenPaused = rem
            items[idx].targetDate = nil
            items[idx].isPaused = true
        }
    }

    func delete(_ id: UUID) {
        items.removeAll { $0.id == id }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(items) else { return }
        UserDefaults.standard.set(data, forKey: Self.key)
    }
}

/// Countdowns: turn the wheels, press Start, and each one becomes a dial that runs down.
struct NotchCountdownsView: View {
    var onFocusTextField: () -> Void

    private let store = CountdownStore.shared
    @State private var title = ""
    @State private var symbol = "timer"
    #if JEROX_HARNESS
    static var harnessDate = false
    @State private var toDate = harnessDate
    #else
    @State private var toDate = false
    #endif
    @AppStorage("countdownHours") private var hours = 0
    @AppStorage("countdownMinutes") private var minutes = 5
    @AppStorage("countdownSeconds") private var seconds = 0
    @State private var day = 0
    @State private var hour = Calendar.current.component(.hour, from: Date() + 3600)
    @State private var minute = 0
    @FocusState private var titleFocused: Bool

    private static let presets = [("Tea", "cup.and.saucer.fill", 4), ("Eggs", "frying.pan.fill", 8), ("Nap", "moon.zzz.fill", 20), ("Workout", "dumbbell.fill", 45)]
    private static let colors: [UInt32] = [0xFF9F0A, 0x64D2FF, 0xFF375F, 0x30D158, 0xBF5AF2]

    private var length: Int { hours * 3600 + minutes * 60 + seconds }
    private var target: Date {
        let calendar = Calendar.current
        let start = calendar.date(byAdding: .day, value: day, to: calendar.startOfDay(for: Date())) ?? Date()
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: start) ?? start
    }

    var body: some View {
        HStack(spacing: 14) {
            VStack(spacing: 7) {
                HStack(spacing: 6) {
                    kind("Timer", "timer", false)
                    kind("Date", "calendar", true)
                    Spacer(minLength: 0)
                    ForEach(Self.presets, id: \.0) { name, icon, length in
                        Button {
                            withAnimation(MotionTokens.open) { (toDate, hours, minutes, seconds, title, symbol) = (false, 0, length, 0, name, icon) }
                        } label: {
                            Image(systemName: icon).font(.system(size: 11)).foregroundStyle(symbol == icon ? .orange : .white.opacity(0.7))
                                .frame(width: 26, height: 24).background(.white.opacity(0.08), in: Capsule())
                        }
                        .help("\(name), \(length) minutes").accessibilityLabel("\(name), \(length) minutes")
                    }
                }
                HStack(spacing: 0) {
                    if toDate {
                        TimeWheel(value: $day, count: 366, width: 112, name: "Day") { Self.dayName($0) }
                        TimeWheel(value: $hour, count: 24, width: 62, name: "Hour") { String(format: "%02d", $0) }
                        TimeWheel(value: $minute, count: 60, width: 62, name: "Minute") { String(format: "%02d", $0) }
                    } else {
                        TimeWheel(value: $hours, count: 24, width: 82, unit: "hr", name: "Hours") { "\($0)" }
                        TimeWheel(value: $minutes, count: 60, width: 86, unit: "min", name: "Minutes") { "\($0)" }
                        TimeWheel(value: $seconds, count: 60, width: 86, unit: "sec", name: "Seconds") { "\($0)" }
                    }
                }
                .frame(maxWidth: .infinity)
                .background { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.white.opacity(0.1)).frame(height: TimeWheel.row) }
                HStack(spacing: 8) {
                    TextField("Name", text: $title)
                        .textFieldStyle(.plain).font(.system(size: NotchStyle.body)).foregroundStyle(.white)
                        .padding(.horizontal, 11).frame(height: 28).background(.white.opacity(0.07), in: Capsule())
                        .focused($titleFocused)
                        .onTapGesture { onFocusTextField(); titleFocused = true }
                        .onSubmit(add)
                    Button(action: add) {
                        Text("Start").font(.system(size: 12, weight: .bold)).foregroundStyle(.green)
                            .frame(width: 66, height: 28).background(.green.opacity(0.22), in: Capsule())
                    }
                    .disabled(!canStart).opacity(canStart ? 1 : 0.4)
                }
            }
            .buttonStyle(.plain)
            .frame(width: 272)

            if store.items.isEmpty {
                TimelineView(.everyMinute) { now in
                    ZStack {
                        Circle().stroke(.white.opacity(0.09), lineWidth: 7)
                        VStack(spacing: 2) {
                            Label(canStart ? "Ends" : "Turn a wheel", systemImage: "bell.fill").font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.5))
                            if canStart {
                                Text((toDate ? target : now.date + Double(length)).formatted(date: .omitted, time: .shortened))
                                    .font(.system(size: 20, weight: .semibold, design: .rounded).monospacedDigit()).contentTransition(.numericText())
                                    .animation(MotionTokens.switchModule, value: length)
                            }
                        }
                    }
                    .frame(width: 136, height: 136).frame(maxWidth: .infinity)
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) { ForEach(store.items) { CountdownDial(item: $0).transition(.scale(scale: 0.6).combined(with: .opacity)) } }
                        .padding(.horizontal, 5).padding(.vertical, 5)
                }
            }
        }
        .foregroundStyle(.white)
        .frame(maxHeight: .infinity)
    }

    private var canStart: Bool { toDate ? target > Date() : length > 0 }

    private func kind(_ name: String, _ icon: String, _ value: Bool) -> some View {
        Button { withAnimation(MotionTokens.switchModule) { toDate = value } } label: {
            Label(name, systemImage: icon).labelStyle(.titleOnly).font(.system(size: 11, weight: .semibold))
                .foregroundStyle(toDate == value ? .black : .white.opacity(0.7))
                .padding(.horizontal, 10).frame(height: 24).background(toDate == value ? .orange : .white.opacity(0.08), in: Capsule())
        }
        .accessibilityAddTraits(toDate == value ? .isSelected : [])
    }

    private static func dayName(_ offset: Int) -> String {
        if offset < 2 { return offset == 0 ? "Today" : "Tomorrow" }
        return (Calendar.current.date(byAdding: .day, value: offset, to: Date()) ?? Date()).formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }

    private func add() {
        guard canStart else { return }
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines), color = Self.colors[store.items.count % Self.colors.count]
        withAnimation(MotionTokens.open) {
            if toDate { store.addDate(title: name, target: target, symbol: symbol == "timer" ? "calendar" : symbol, colorHex: color) }
            else { store.addDuration(title: name, seconds: length, symbol: symbol, colorHex: color) }
        }
        (title, symbol) = ("", "timer")
        NotchSharePicker.performHaptic()
    }
}

/// A wheel as in the iPhone timer: scroll, drag or click a number; it settles on a row and ticks on the way.
struct TimeWheel: View {
    static let row: CGFloat = 28
    static let height = row * 3.6
    @Binding var value: Int
    let count: Int
    let width: CGFloat
    var unit = ""
    let name: String
    let label: (Int) -> String
    @State private var dragStart: Int?

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(spacing: 0) {
                ForEach(0..<count, id: \.self) { i in
                    Text(label(i))
                        .font(.system(size: unit.isEmpty && count > 60 ? 14 : 21, weight: .medium, design: .rounded).monospacedDigit())
                        .frame(maxWidth: .infinity, alignment: unit.isEmpty ? .center : .trailing)
                        .padding(.trailing, unit.isEmpty ? 0 : width * 0.52)
                        .frame(height: Self.row)
                        .visualEffect { content, geo in
                            // Rows on the front of a cylinder, seen flat.
                            let away = (geo.frame(in: .named("wheel")).midY - Self.height / 2) / Self.row
                            let angle = max(-1.5, min(1.5, away * 0.62))
                            return content
                                .scaleEffect(x: 0.8 + 0.2 * cos(angle), y: cos(angle))
                                .offset(y: (sin(angle) / 0.62 - away) * Self.row)
                                .opacity(away.magnitude < 0.5 ? 1 : max(0.05, 0.62 - 0.22 * away.magnitude))
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { withAnimation(MotionTokens.open) { value = i } }
                }
            }
            .scrollTargetLayout()
        }
        .contentMargins(.vertical, Self.row * 1.3, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: Binding(get: { value }, set: { if let new = $0 { value = new } }))
        .frame(width: width, height: Self.height)
        .coordinateSpace(.named("wheel"))
        .clipped()
        .overlay {
            if !unit.isEmpty {
                Text(unit).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.75))
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, width * 0.55).allowsHitTesting(false)
            }
        }
        .simultaneousGesture(DragGesture(minimumDistance: 4)
            .onChanged { drag in
                let start = dragStart ?? value
                dragStart = start
                let new = min(count - 1, max(0, start - Int((drag.translation.height / Self.row).rounded())))
                if new != value { withAnimation(MotionTokens.hoverHint) { value = new } }
            }
            .onEnded { _ in dragStart = nil })
        .onChange(of: value) { _, _ in NotchSharePicker.performHaptic() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue(label(value))
        .accessibilityAdjustableAction { value = min(count - 1, max(0, value + ($0 == .increment ? 1 : -1))) }
    }
}

/// One running countdown. The ring drains without steps; the digits roll. Click to pause.
struct CountdownDial: View {
    let item: CountdownItem
    @State private var isHovered = false

    var body: some View {
        // Long countdowns move the ring less than a point a second.
        let total = item.total ?? 0, still = item.isPaused || item.remaining(at: Date()) <= 0
        TimelineView(.animation(minimumInterval: total > 3600 ? 1 : 1 / 30, paused: still)) { time in
            let left = item.remaining(at: still ? Date() : time.date), done = left <= 0
            let tint = done ? .green : item.color
            VStack(spacing: 8) {
                ZStack {
                    Circle().stroke(tint.opacity(0.18), lineWidth: 7)
                    Circle().trim(from: 0, to: done ? 1 : total > 0 ? left / total : 1)
                        .stroke(tint.gradient, style: StrokeStyle(lineWidth: 7, lineCap: .round)).rotationEffect(.degrees(-90))
                    VStack(spacing: 3) {
                        Image(systemName: done ? "checkmark" : item.isPaused ? "pause.fill" : item.symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(tint)
                        // Rounded up, so that it reads 0:00 only at the end.
                        Text(done ? "Done" : Self.clock(Int(left.rounded(.up))))
                            .font(.system(size: 21, weight: .semibold, design: .rounded).monospacedDigit())
                            .contentTransition(.numericText(countsDown: true))
                            .animation(.snappy(duration: 0.3), value: Int(left.rounded(.up)))
                            .lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 12)
                        Text(done || item.isPaused ? (done ? "Again" : "Paused") : item.targetDate.map(Self.end) ?? "")
                            .font(.system(size: 9.5, weight: .medium)).foregroundStyle(.white.opacity(0.5))
                    }
                }
                .frame(width: 110, height: 110)
                .opacity(item.isPaused ? 0.6 : 1)
                .contentShape(Circle())
                .onTapGesture {
                    withAnimation(MotionTokens.switchModule) { done ? CountdownStore.shared.restart(item.id) : CountdownStore.shared.togglePause(item.id) }
                    NotchSharePicker.performHaptic()
                }
                .overlay(alignment: .topTrailing) {
                    Button { withAnimation(MotionTokens.close) { CountdownStore.shared.delete(item.id) } } label: {
                        Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).frame(width: 22, height: 22).background(Color(white: 0.2), in: Circle())
                    }
                    .buttonStyle(.plain).opacity(isHovered ? 1 : 0).accessibilityLabel("Delete \(item.title)")
                }
                Text(item.title).font(.system(size: 11.5, weight: .semibold)).lineLimit(1).frame(width: 110)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(item.title)
        }
        .onHover { over in withAnimation(MotionTokens.hoverHint) { isHovered = over } }
        .help(item.isPaused ? "Click to go on" : "Click to pause")
    }

    private static func end(_ date: Date) -> String {
        Calendar.current.isDateInToday(date) ? date.formatted(date: .omitted, time: .shortened) : date.formatted(.dateTime.day().month(.abbreviated))
    }

    static func clock(_ s: Int) -> String {
        if s >= 86_400 { return "\(s / 86_400)d \(s % 86_400 / 3600)h" }
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s % 3600 / 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }
}
