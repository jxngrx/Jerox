import EventKit
import Foundation

/// The to-do list and Apple Reminders, both ways. A task checked here is completed there; Jerox never deletes a reminder.
final class NotchRemindersService {
    private let store = EKEventStore()
    private weak var state: NotchState?
    private var observer: NSObjectProtocol?

    func attach(state: NotchState) {
        self.state = state
        observer = observer ?? NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            self?.refresh()
        }
        if EKEventStore.authorizationStatus(for: .reminder) == .fullAccess { connected() }
    }

    /// macOS asks once; after a "no" only System Settings can change it.
    func requestAccess() {
        guard EKEventStore.authorizationStatus(for: .reminder) == .notDetermined else {
            if state?.remindersConnected != true { PermissionsChecker.shared.openPrivacyPane("Privacy_Reminders") }
            return
        }
        store.requestFullAccessToReminders { [weak self] granted, _ in
            DispatchQueue.main.async { if granted { self?.connected() } }
        }
    }

    private func connected() {
        guard let state else { return }
        state.remindersConnected = true
        // Open tasks typed into Jerox before now belong on the phone too.
        for index in state.todos.indices where state.todos[index].reminderID == nil && !state.todos[index].isDone {
            state.todos[index].reminderID = create(state.todos[index].title)
        }
        NotchTodoStore.save(state.todos)
        refresh()
    }

    func refresh() {
        guard state?.remindersConnected == true else { return }
        store.fetchReminders(matching: store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)) { [weak self] found in
            let open = (found ?? []).map { reminder in
                NotchTodoItem(title: reminder.title ?? "", reminderID: reminder.calendarItemIdentifier,
                              due: reminder.dueDateComponents.flatMap { Calendar.current.date(from: $0) })
            }.sorted { ($0.due ?? .distantFuture, $0.title) < ($1.due ?? .distantFuture, $1.title) }
            DispatchQueue.main.async {
                guard let state = self?.state else { return }
                // Same task, same identity, so the list does not flicker.
                let known = Dictionary(state.todos.compactMap { item in item.reminderID.map { ($0, item.id) } }, uniquingKeysWith: { a, _ in a })
                let fresh = open.map { item in
                    var item = item
                    if let id = item.reminderID.flatMap({ known[$0] }) { item.id = id }
                    return item
                }
                let openIDs = Set(open.map(\.reminderID))
                let rest = state.todos.filter { $0.reminderID == nil || ($0.isDone && !openIDs.contains($0.reminderID)) }
                if state.todos != fresh + rest { state.todos = fresh + rest }
            }
        }
    }

    /// The new reminder's identifier, or nil when it stays in Jerox only (no list to put it in, or saving failed).
    func create(_ title: String) -> String? {
        guard state?.remindersConnected == true, let list = store.defaultCalendarForNewReminders() else { return nil }
        let reminder = EKReminder(eventStore: store)
        reminder.title = title
        reminder.calendar = list
        do { try store.save(reminder, commit: true) } catch { return nil }
        return reminder.calendarItemIdentifier
    }

    /// False when Reminders did not take the change (a shared read-only list, or the task is gone).
    func setDone(_ id: String, _ done: Bool) -> Bool {
        guard let reminder = store.calendarItem(withIdentifier: id) as? EKReminder else { return false }
        reminder.isCompleted = done
        do { try store.save(reminder, commit: true) } catch { return false }
        return true
    }
}
