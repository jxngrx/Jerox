import Foundation

/// What a macOS notification banner says. Kept in memory while it waits and is shown, never written down or sent.
struct MacBanner: Equatable {
    var id: String
    var app: String
    var title: String
    var subtitle: String
    var body: String
    /// Its buttons, such as Reply or Answer.
    var actions: [String]

    /// Calls go first and stay until they stop ringing.
    // ponytail: button names are matched in English; other languages show a call as a normal message. Add names if needed.
    var isCall: Bool { !Set(actions).isDisjoint(with: ["Answer", "Accept", "Decline", "Join"]) }

    /// "Messages, Example person, See you at 5" describes the whole banner; the app is what stands before the title.
    static func app(in description: String, title: String) -> String {
        if !title.isEmpty, let cut = description.range(of: ", " + title) { return String(description[..<cut.lowerBound]) }
        return description.components(separatedBy: ", ").first ?? ""
    }

    /// Custom actions arrive as "Name:Reply\nTarget:0x0\nSelector:(null)". nil for the ones every banner has.
    static func button(in action: String) -> String? {
        guard action.hasPrefix("Name:"), let name = action.dropFirst(5).split(whereSeparator: \.isNewline).first.map(String.init),
              !["Show", "Show Details", "Close", "Clear", "Clear All"].contains(name) else { return nil }
        return name
    }

    static func selfCheck() {
        req(app(in: "Messages, Example person, See you at 5", title: "Example person") == "Messages", "app before the title")
        req(app(in: "Files, Inc., Done, 3 files", title: "Done") == "Files, Inc.", "app name with a comma")
        req(app(in: "Mail", title: "Hello") == "Mail", "title missing from the description")
        req(button(in: "Name:Reply\nTarget:0x0\nSelector:(null)") == "Reply", "named button")
        req(button(in: "Name:Close\nTarget:0x0") == nil && button(in: "AXPress") == nil, "standard actions are no buttons")
        req(MacBanner(id: "", app: "FaceTime", title: "", subtitle: "", body: "", actions: ["Decline", "Answer"]).isCall, "a call")
        req(!MacBanner(id: "", app: "Messages", title: "", subtitle: "", body: "", actions: ["Reply"]).isCall, "a message")
    }
}
