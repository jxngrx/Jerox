import SwiftUI

/// The selected day's events on the left, the month on the right.
struct NotchCalendarView: View {
    @Bindable var state: NotchState
    var calendar: NotchCalendarService

    private var selectedDate: Date {
        Calendar.current.date(byAdding: .day, value: state.selectedDayOffset, to: Date()) ?? Date()
    }

    var body: some View {
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                Text(selectedDate.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                    .font(.system(size: NotchStyle.title, weight: .semibold))
                    .foregroundStyle(NotchStyle.primary)

                if !state.calendarAuthorized {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Jerox needs access to your calendar to show events and meeting links.")
                            .font(.system(size: NotchStyle.body))
                            .foregroundStyle(NotchStyle.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Button("Allow calendar") { calendar.requestAccess() }
                            .buttonStyle(NotchPrimaryButtonStyle())
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                } else if state.events.isEmpty {
                    NotchMessage(symbol: "calendar", title: "Nothing on this day")
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 6) {
                            ForEach(state.events) { eventRow($0) }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            monthGrid
                .frame(width: 224)
        }
        .padding(.vertical, 2)
    }

    private var monthGrid: some View {
        let cal = Calendar.current
        let today = Date()
        let monthStart = cal.date(from: cal.dateComponents([.year, .month], from: today)) ?? today
        let dayCount = cal.range(of: .day, in: .month, for: monthStart)?.count ?? 30
        let firstWeekday = cal.component(.weekday, from: monthStart) // 1 = Sun, 2 = Mon...
        let leadingBlanks = (firstWeekday + 5) % 7 // Monday-start
        let todayDay = cal.component(.day, from: today)
        let selectedDay = cal.component(.day, from: selectedDate)
        let isSelectedCurrentMonth = cal.isDate(selectedDate, equalTo: today, toGranularity: .month)
        // One list, so every cell has its own identity. Headings, blanks and days used to share the numbers 1 to 6,
        // and the grid dropped the first week.
        let headings = ["M", "T", "W", "T", "F", "S", "S"]

        return VStack(spacing: 4) {
            Text(today.formatted(.dateTime.month(.wide).year()))
                .font(.system(size: NotchStyle.body, weight: .semibold))
                .foregroundStyle(NotchStyle.primary)
                .frame(maxWidth: .infinity)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 1) {
                ForEach(0..<(7 + leadingBlanks + dayCount), id: \.self) { cell in
                    let day = cell - 6 - leadingBlanks
                    if cell < 7 {
                        Text(headings[cell])
                            .font(.system(size: NotchStyle.caption, weight: .medium))
                            .foregroundStyle(NotchStyle.secondary)
                    } else if day < 1 {
                        Color.clear.frame(height: 18)
                    } else {
                        let isToday = day == todayDay
                        let isSelected = isSelectedCurrentMonth && day == selectedDay
                        let hasEvent = state.monthEventDays.contains(day)
                        Button {
                            state.selectedDayOffset = day - todayDay
                            calendar.refresh(dayOffset: day - todayDay)
                            NotchSharePicker.performHaptic()
                        } label: {
                            Text("\(day)")
                                .font(.system(size: NotchStyle.caption, weight: isToday || isSelected ? .bold : .regular).monospacedDigit())
                                .foregroundStyle(.white.opacity(isToday || isSelected ? 1 : cell % 7 >= 5 ? 0.55 : 0.88))
                                .frame(width: 26, height: 18)
                                .background(isToday ? NotchStyle.button : isSelected ? Color.white.opacity(0.18) : .clear, in: Capsule())
                                .overlay(alignment: .bottom) {
                                    if hasEvent { Circle().fill(.white.opacity(0.7)).frame(width: 2.5, height: 2.5).offset(y: -0.5) }
                                }
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(day)\(isToday ? ", today" : "")\(hasEvent ? ", has events" : "")")
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
            }
        }
    }

    private func eventRow(_ event: NotchCalendarEvent) -> some View {
        HStack(spacing: 9) {
            RoundedRectangle(cornerRadius: 2)
                .fill(Self.color(event.colorHex))   // the colour of the calendar it belongs to
                .frame(width: 3, height: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(event.title)
                    .font(.system(size: NotchStyle.body, weight: .semibold))
                    .foregroundStyle(NotchStyle.primary)
                    .lineLimit(1)
                Text(event.isAllDay ? "All day" : "\(event.startDate.formatted(date: .omitted, time: .shortened)) to \(event.endDate.formatted(date: .omitted, time: .shortened))")
                    .font(.system(size: NotchStyle.caption))
                    .foregroundStyle(NotchStyle.secondary)
            }
            Spacer()
            if let url = event.meetingURL {
                Button("Join") { NSWorkspace.shared.open(url) }
                    .buttonStyle(NotchPrimaryButtonStyle())
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .notchCard()
    }

    private static func color(_ hex: String) -> Color {
        guard let v = UInt32(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")).prefix(6), radix: 16) else { return NotchStyle.accent }
        return Color(red: Double(v >> 16 & 0xFF) / 255, green: Double(v >> 8 & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}
