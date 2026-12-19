import Foundation

struct NotchTodoItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var isDone: Bool = false
}

enum NotchTodoStore {
    private static let key = "notchTodosV1"

    static func load() -> [NotchTodoItem] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([NotchTodoItem].self, from: data) else {
            return [
                NotchTodoItem(title: "Review PRs", isDone: false),
                NotchTodoItem(title: "Ship next build", isDone: false)
            ]
        }
        return decoded
    }

    static func save(_ items: [NotchTodoItem]) {
        guard let data = try? JSONEncoder().encode(items) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}
