import Foundation
import SwiftUI
import WebKit

struct CustomNotchWidget: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var width: Double = 140
    var html: String
    var enabled: Bool = true
}

enum CustomNotchWidgetStore {
    private static let key = "nookCustomWidgetsV1"

    static let aiPromptTemplate = """
    Create a compact dark-mode macOS notch widget in a single self-contained HTML snippet (inline CSS & JS, no external requests).
    Target size: 140px wide x 84px tall, transparent background, crisp white sans-serif text, rounded subtle glass card style.
    Respond ONLY with a valid JSON object matching this exact schema:
    {
      "name": "Short Widget Name",
      "width": 140,
      "html": "<div style='...'>...</div>"
    }
    Widget idea: [DESCRIBE YOUR WIDGET HERE]
    """

    private static let ideaPlaceholder = "[DESCRIBE YOUR WIDGET HERE]"

    /// The prompt to hand to an AI, with the user's idea filled in when they typed one.
    static func aiPrompt(idea: String) -> String {
        let idea = idea.trimmingCharacters(in: .whitespacesAndNewlines)
        return idea.isEmpty ? aiPromptTemplate : aiPromptTemplate.replacingOccurrences(of: ideaPlaceholder, with: idea)
    }

    static func load() -> [CustomNotchWidget] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([CustomNotchWidget].self, from: data) else { return [] }
        return decoded
    }

    static func save(_ items: [CustomNotchWidget]) {
        guard let data = try? JSONEncoder().encode(items) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    static func parse(from input: String) -> CustomNotchWidget? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        // Strip optional ```json ... ``` fences
        let cleaned = trimmed
            .replacingOccurrences(of: #"^```(?:json|html)?\s*"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\s*```$"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if let data = cleaned.data(using: .utf8),
           let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
           let html = obj["html"] as? String {
            let name = (obj["name"] as? String)?.trimmingCharacters(in: .whitespaces)
            let w = (obj["width"] as? Double) ?? Double(obj["width"] as? Int ?? 140)
            return CustomNotchWidget(name: (name?.isEmpty == false ? name! : "Custom Widget"), width: max(80, min(280, w)), html: html, enabled: true)
        }
        // Fallback: raw HTML snippet pasted directly
        if cleaned.contains("<") && cleaned.contains(">") {
            return CustomNotchWidget(name: "Custom HTML", width: 140, html: cleaned, enabled: true)
        }
        return nil
    }
}

struct NotchCustomWidgetWebView: NSViewRepresentable {
    let html: String

    final class Coordinator {
        var lastHTML: String = ""
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        let web = WKWebView(frame: .zero, configuration: config)
        web.setValue(false, forKey: "drawsBackground")
        context.coordinator.lastHTML = html
        web.loadHTMLString(wrapped(html), baseURL: nil)
        return web
    }

    func updateNSView(_ web: WKWebView, context: Context) {
        guard context.coordinator.lastHTML != html else { return }
        context.coordinator.lastHTML = html
        web.loadHTMLString(wrapped(html), baseURL: nil)
    }

    private func wrapped(_ body: String) -> String {
        """
        <!doctype html><html><head><meta charset="utf-8"><style>
        html,body{margin:0;padding:0;background:transparent;color:#fff;font-family:-apple-system,BlinkMacSystemFont,sans-serif;overflow:hidden;height:100%;display:flex;align-items:center;justify-content:center;}
        *{box-sizing:border-box;}
        </style></head><body>\(body)</body></html>
        """
    }
}
