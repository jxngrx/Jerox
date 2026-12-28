import Foundation

/// Messages waiting for their turn in the notch. One is shown at a time.
struct PeekQueue<Item> {
    private var waiting: [(key: String?, item: Item)] = []

    var count: Int { waiting.count }

    /// `key`: a newer message with the same key takes the place of the old one (songs, for example).
    /// `first`: goes before everything else (calls, or a message that was interrupted).
    mutating func add(_ item: Item, key: String? = nil, first: Bool = false) {
        if let key, let old = waiting.firstIndex(where: { $0.key == key }) {
            waiting[old].item = item
        } else if first {
            waiting.insert((key, item), at: 0)
        } else {
            waiting.append((key, item))
            // Nobody reads fifty old banners one by one, and they are all still in Notification Center.
            if waiting.count > 20 { waiting.removeFirst() }
        }
    }

    mutating func next() -> Item? { waiting.isEmpty ? nil : waiting.removeFirst().item }
    mutating func remove(where match: (Item) -> Bool) { waiting.removeAll { match($0.item) } }
    mutating func removeAll() { waiting = [] }
}

enum PeekQueueCheck {
    static func selfCheck() {
        var q = PeekQueue<String>()
        q.add("a"); q.add("song 1", key: "song"); q.add("b"); q.add("song 2", key: "song"); q.add("call", first: true)
        req(q.count == 4, "a new song replaces the waiting one")
        req([q.next(), q.next(), q.next(), q.next(), q.next()] == ["call", "a", "song 2", "b", nil], "calls first, then in order")
        for i in 0..<30 { q.add("\(i)") }
        req(q.count == 20 && q.next() == "10", "the oldest are dropped, the newest stay")
        q.remove { $0 == "11" }
        req(q.next() == "12", "a message that went away is not shown")
    }
}
