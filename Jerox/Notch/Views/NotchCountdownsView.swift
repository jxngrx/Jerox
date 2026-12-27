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
        didSet { save() }
    }

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let decoded = try? JSONDecoder().decode([CountdownItem].self, from: data) {
            items = decoded
        }
    }

    func addDuration(title: String, minutes: Int, symbol: String, colorHex: UInt32) {
        let secs = TimeInterval(max(1, minutes) * 60)
        items.insert(
            CountdownItem(
                title: title.isEmpty ? "Countdown" : title,
                symbol: symbol,
                colorHex: colorHex,
                targetDate: Date().addingTimeInterval(secs),
                remainingWhenPaused: secs,
                isPaused: false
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
                isPaused: false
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

/// Notch+ style persistent Countdowns tab:
/// create by Duration (e.g. 15m) or target Date & Time, pause/resume/delete, with live ticking timers.
struct NotchCountdownsView: View {
    var onFocusTextField: () -> Void

    @Bindable private var store = CountdownStore.shared
    @State private var title = ""
    @State private var mode = 0 // 0 = Duration, 1 = Date & Time
    @State private var durationMinutes = 15
    @State private var targetDate = Date().addingTimeInterval(3600)
    @State private var selectedSymbol = "hourglass"
    @State private var selectedHex: UInt32 = 0x5E7BFF
    @FocusState private var titleFocused: Bool

    private let symbols = ["hourglass", "figure.walk", "flame.fill", "star.fill", "airplane", "heart.fill"]
    private let colors: [UInt32] = [0x5E7BFF, 0x30D158, 0xFF9F0A, 0xFF375F, 0x64D2FF]

    var body: some View {
        VStack(spacing: 10) {
            // Creation bar
            HStack(spacing: 8) {
                Menu {
                    ForEach(symbols, id: \.self) { sym in
                        Button { selectedSymbol = sym } label: {
                            Label(sym, systemImage: sym)
                        }
                    }
                    Divider()
                    ForEach(colors, id: \.self) { hex in
                        Button("Color \(String(format: "%06X", hex))") { selectedHex = hex }
                    }
                } label: {
                    Image(systemName: selectedSymbol)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color(
                            red: Double((selectedHex >> 16) & 0xFF) / 255.0,
                            green: Double((selectedHex >> 8) & 0xFF) / 255.0,
                            blue: Double(selectedHex & 0xFF) / 255.0
                        ))
                        .frame(width: 26, height: 26)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .menuStyle(.borderlessButton)
                .frame(width: 28)

                TextField("Go for a walk…", text: $title)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5.5)
                    .background(Color.white.opacity(0.07), in: Capsule())
                    .focused($titleFocused)
                    .onTapGesture {
                        onFocusTextField()
                        titleFocused = true
                    }

                Picker("", selection: $mode) {
                    Text("Duration").tag(0)
                    Text("Date").tag(1)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 116)

                if mode == 0 {
                    Stepper("\(durationMinutes)m", value: $durationMinutes, in: 1...720, step: 5)
                        .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.85))
                        .fixedSize()
                } else {
                    DatePicker("", selection: $targetDate, in: Date()..., displayedComponents: [.date, .hourAndMinute])
                        .labelsHidden()
                        .datePickerStyle(.compact)
                        .controlSize(.small)
                        .frame(maxWidth: 145)
                }

                Button("Add") {
                    let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
                    if mode == 0 {
                        store.addDuration(title: trimmed, minutes: durationMinutes, symbol: selectedSymbol, colorHex: selectedHex)
                    } else {
                        store.addDate(title: trimmed, target: targetDate, symbol: selectedSymbol, colorHex: selectedHex)
                    }
                    title = ""
                    NotchSharePicker.performHaptic()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }

            // Live ticking list
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                if store.items.isEmpty {
                    Text("No countdowns yet — add a duration or date above.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.45))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 6) {
                            ForEach(store.items) { item in
                                let rem = item.remaining(at: ctx.date)
                                HStack(spacing: 10) {
                                    Image(systemName: item.symbol)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(item.color)
                                        .frame(width: 28, height: 28)
                                        .background(item.color.opacity(0.16), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(item.title)
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(.white.opacity(0.92))
                                            .lineLimit(1)
                                        Text(item.isPaused ? "Paused" : (rem <= 0 ? "Done!" : (item.targetDate?.formatted(date: .abbreviated, time: .shortened) ?? "")))
                                            .font(.system(size: 9.5))
                                            .foregroundStyle(rem <= 0 ? .green : .white.opacity(0.45))
                                    }

                                    Spacer()

                                    Text(formatRemaining(rem))
                                        .font(.system(size: 13.5, weight: .bold, design: .rounded).monospacedDigit())
                                        .foregroundStyle(item.isPaused ? .white.opacity(0.45) : item.color)

                                    Button {
                                        store.togglePause(item.id)
                                        NotchSharePicker.performHaptic()
                                    } label: {
                                        Image(systemName: item.isPaused ? "play.fill" : "pause.fill")
                                            .font(.system(size: 10))
                                            .foregroundStyle(.white.opacity(0.75))
                                            .frame(width: 24, height: 24)
                                            .background(Color.white.opacity(0.08), in: Circle())
                                    }
                                    .buttonStyle(.plain)

                                    Button {
                                        store.delete(item.id)
                                        NotchSharePicker.performHaptic()
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.system(size: 10))
                                            .foregroundStyle(.white.opacity(0.42))
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6))
                            }
                        }
                    }
                }
            }
        }
    }

    private func formatRemaining(_ sec: TimeInterval) -> String {
        let s = max(0, Int(sec))
        let d = s / 86400
        let h = (s % 86400) / 3600
        let m = (s % 3600) / 60
        let r = s % 60
        if d > 0 { return String(format: "%dd %02d:%02d", d, h, m) }
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, r) }
        return String(format: "%02d:%02d", m, r)
    }
}
