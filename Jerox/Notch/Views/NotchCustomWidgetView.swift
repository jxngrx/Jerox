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

    /// Ready to use, and examples of what an AI can make.
    static let starters: [(widget: CustomNotchWidget, line: String)] = [
        (.init(name: "World clock", html: """
        <div style="width:100%;padding:0 12px;font-size:11px;line-height:1.9" id="w"></div><script>
        const z=[["London","Europe/London"],["New York","America/New_York"],["Tokyo","Asia/Tokyo"]];
        const f=()=>w.innerHTML=z.map(([n,t])=>`<div style="display:flex;justify-content:space-between"><span style="opacity:.6">${n}</span><b>${new Date().toLocaleTimeString("en-GB",{timeZone:t,hour:"2-digit",minute:"2-digit"})}</b></div>`).join("");
        f();setInterval(f,5000)</script>
        """), "Three cities"),
        (.init(name: "Dice", width: 84, html: """
        <div id="d" style="font-size:58px;line-height:1;cursor:pointer;transition:transform .5s cubic-bezier(.3,1.6,.5,1);user-select:none">⚄</div><script>
        let r=0;d.onclick=()=>{r+=360;d.style.transform=`rotate(${r}deg)`;setTimeout(()=>d.textContent="⚀⚁⚂⚃⚄⚅"[Math.random()*6|0],200)}</script>
        """), "Click to roll"),
        (.init(name: "Moon", width: 96, html: """
        <div style="text-align:center"><div id="m" style="font-size:36px;line-height:1.1"></div><div id="n" style="font-size:10px;opacity:.7;margin-top:5px"></div></div><script>
        const p=((Date.now()/864e5-10962.76)/29.530588%1+1)%1,i=Math.round(p*8)%8;
        m.textContent=[..."🌑🌒🌓🌔🌕🌖🌗🌘"][i];n.textContent=["New moon","Growing","First quarter","Almost full","Full moon","Shrinking","Last quarter","Almost new"][i]</script>
        """), "Tonight's phase"),
        (.init(name: "Year", width: 130, html: """
        <div style="width:100%;padding:0 13px"><b id="p" style="font-size:22px"></b><div style="font-size:10px;opacity:.6" id="y"></div>
        <div style="height:7px;border-radius:9px;background:#fff2;margin-top:8px"><div id="b" style="height:100%;border-radius:9px;background:linear-gradient(90deg,#0af,#b5f)"></div></div></div><script>
        const a=new Date(),s=new Date(a.getFullYear(),0,1),e=new Date(a.getFullYear()+1,0,1),q=(a-s)/(e-s)*100;p.textContent=Math.floor(q)+"%";b.style.width=q+"%";y.textContent="of "+a.getFullYear()+" is over"</script>
        """), "How much is over"),
    ]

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
        // An AI often writes a sentence around its answer.
        let json = cleaned.firstIndex(of: "{").flatMap { from in cleaned.lastIndex(of: "}").map { from < $0 ? String(cleaned[from...$0]) : cleaned } } ?? cleaned

        if let data = json.data(using: .utf8),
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
        <!doctype html><html><head><meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; img-src data:; font-src data:">
        <style>
        html,body{margin:0;padding:0;background:transparent;color:#fff;font-family:-apple-system,BlinkMacSystemFont,sans-serif;overflow:hidden;height:100%;display:flex;align-items:center;justify-content:center;}
        body{flex:1;min-width:0;}
        *{box-sizing:border-box;}
        </style></head><body>\(body)</body></html>
        """
    }
}
