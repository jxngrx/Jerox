import Foundation

struct NotchTodoItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var isDone: Bool = false
    /// Set for tasks that live in Apple Reminders.
    var reminderID: String?
    var due: Date?
    var isOverdue: Bool { due.map { $0 < Date() } ?? false }
}

/// To-dos kept by Jerox itself. The ones from Apple Reminders are read from there each time.
enum NotchTodoStore {
    private static let key = "notchTodosV1"

    static func load() -> [NotchTodoItem] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([NotchTodoItem].self, from: data)) ?? []
    }

    static func save(_ items: [NotchTodoItem]) {
        guard let data = try? JSONEncoder().encode(items.filter { $0.reminderID == nil }) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}
