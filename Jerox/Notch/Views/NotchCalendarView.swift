import SwiftUI

/// Image 4-inspired split Calendar view: left colored event cards with Join pills,
/// right monthly mini-calendar grid with event indicator dots and coral today circle.
struct NotchCalendarView: View {
    @Bindable var state: NotchState
    var calendar: NotchCalendarService

    private let coral = Color(red: 0.98, green: 0.40, blue: 0.36)
    private let joinGreen = Color(red: 0.24, green: 0.80, blue: 0.42)
    private let cardTints: [Color] = [
        Color(red: 0.30, green: 0.62, blue: 0.98),
        Color(red: 0.95, green: 0.62, blue: 0.20),
        Color(red: 0.66, green: 0.46, blue: 0.96),
        Color(red: 0.24, green: 0.80, blue: 0.62)
    ]

    private var selectedDate: Date {
        Calendar.current.date(byAdding: .day, value: state.selectedDayOffset, to: Date()) ?? Date()
    }

    var body: some View {
        HStack(spacing: 18) {
            // Left: event list
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text(selectedDate.formatted(.dateTime.weekday(.abbreviated)).uppercased())
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(coral)
                    Text(selectedDate.formatted(.dateTime.day()))
                        .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white)
                    Text("W\(Calendar.current.component(.weekOfYear, from: selectedDate))")
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(coral.opacity(0.75))
                    Spacer()
                    if !state.calendarAuthorized {
                        Button("Allow Calendar") { calendar.requestAccess() }
                            .buttonStyle(.plain)
                            .font(.system(size: 10, weight: .semibold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3.5)
                            .background(coral.opacity(0.22), in: Capsule())
                            .foregroundStyle(coral)
                    }
                }

                if !state.calendarAuthorized {
                    Text("Grant Calendar access to view upcoming events & 1-click meeting join links.")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.55))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                } else if state.events.isEmpty {
                    Text("Nothing scheduled for this day.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.45))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 6) {
                            ForEach(Array(state.events.enumerated()), id: \.element.id) { idx, ev in
                                let tint = cardTints[idx % cardTints.count]
                                HStack(spacing: 8) {
                                    RoundedRectangle(cornerRadius: 2)
                                        .fill(tint)
                                        .frame(width: 3, height: 28)

                                    VStack(alignment: .leading, spacing: 1.5) {
                                        Text(ev.title)
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .foregroundStyle(tint.opacity(0.95))
                                            .lineLimit(1)
                                        Text(ev.isAllDay ? "All day" : "\(ev.startDate.formatted(date: .omitted, time: .shortened)) – \(ev.endDate.formatted(date: .omitted, time: .shortened))")
                                            .font(.system(size: 9.5, weight: .medium))
                                            .foregroundStyle(tint.opacity(0.70))
                                    }

                                    Spacer()

                                    if let url = ev.meetingURL {
                                        Button("Join") {
                                            NSWorkspace.shared.open(url)
                                        }
                                        .buttonStyle(.plain)
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4)
                                        .background(joinGreen, in: Capsule())
                                    }
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Right: monthly mini-calendar grid with event dots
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
        let weekdays = ["M", "T", "W", "T", "F", "S", "S"]

        return VStack(spacing: 6) {
            HStack {
                Spacer()
                Text(today.formatted(.dateTime.month(.abbreviated)).uppercased())
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(coral)
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 4) {
                ForEach(Array(weekdays.enumerated()), id: \.offset) { _, wd in
                    Text(wd)
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white.opacity(0.62))
                }

                ForEach(0..<leadingBlanks, id: \.self) { _ in
                    Color.clear.frame(height: 19)
                }

                ForEach(1...dayCount, id: \.self) { day in
                    let isToday = day == todayDay
                    let isSelected = isSelectedCurrentMonth && day == selectedDay
                    let hasEvent = state.monthEventDays.contains(day)
                    let weekdayIdx = (leadingBlanks + day - 1) % 7
                    let isWeekend = weekdayIdx >= 5

                    Button {
                        let offset = day - todayDay
                        state.selectedDayOffset = offset
                        calendar.refresh(dayOffset: offset)
                        NotchSharePicker.performHaptic()
                    } label: {
                        VStack(spacing: 1) {
                            Text("\(day)")
                                .font(.system(size: 10.5, weight: isToday || isSelected ? .bold : .medium, design: .rounded).monospacedDigit())
                                .foregroundStyle(isToday ? .white : (isWeekend ? .white.opacity(0.38) : .white.opacity(0.88)))
                                .frame(width: 20, height: 18)
                                .background(
                                    isToday ? coral : (isSelected ? Color.white.opacity(0.16) : .clear),
                                    in: Circle()
                                )
                            Circle()
                                .fill(hasEvent ? Color.white.opacity(isToday ? 0.0 : 0.45) : .clear)
                                .frame(width: 2.5, height: 2.5)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
