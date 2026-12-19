import Foundation

struct CheatSheetSection: Identifiable {
    let id: String
    let title: String
    let symbol: String
    let items: [(key: String, desc: String)]
}

enum BuiltInResources {
    static let sheets: [CheatSheetSection] = [
        CheatSheetSection(id: "git", title: "Git Essentials", symbol: "arrow.triangle.branch", items: [
            ("git switch -c feat", "Create and switch to new branch"),
            ("git status -sb", "Compact branch & change summary"),
            ("git add -p", "Stage hunks interactively"),
            ("git commit --amend --no-edit", "Fold staged changes into last commit"),
            ("git reset --soft HEAD~1", "Undo commit, keep changes staged"),
            ("git stash push -u -m \"wip\"", "Stash tracked and untracked files"),
            ("git log --oneline --graph -n 20", "Compact visual commit history"),
            ("git rebase -i HEAD~3", "Interactive rebase last 3 commits"),
            ("git cherry-pick <sha>", "Apply a single commit onto HEAD"),
            ("git reflog", "Recover lost commits or branches"),
        ]),
        CheatSheetSection(id: "http", title: "HTTP Status Codes", symbol: "network", items: [
            ("200 OK", "Request succeeded"),
            ("201 Created", "Resource created"),
            ("204 No Content", "Success with empty body"),
            ("301 Moved Permanently", "Permanent redirect"),
            ("304 Not Modified", "Use cached copy"),
            ("400 Bad Request", "Invalid client request"),
            ("401 Unauthorized", "Missing or invalid authentication"),
            ("403 Forbidden", "Authenticated but not allowed"),
            ("404 Not Found", "Resource does not exist"),
            ("409 Conflict", "State conflict (duplicate/stale)"),
            ("422 Unprocessable Entity", "Validation failed"),
            ("429 Too Many Requests", "Rate limit exceeded"),
            ("500 Internal Server Error", "Unexpected server error"),
            ("502 Bad Gateway", "Invalid upstream response"),
            ("503 Service Unavailable", "Temporarily overloaded/down"),
            ("504 Gateway Timeout", "Upstream timed out"),
        ]),
        CheatSheetSection(id: "regex", title: "Regex Quick Ref", symbol: "text.magnifyingglass", items: [
            (".  \\d  \\w  \\s", "Any char, digit, word char, whitespace"),
            ("^  $", "Start / end of line"),
            ("*  +  ?  {n,m}", "0+, 1+, 0-1, bounded repeats"),
            ("(?i)  (?m)", "Case-insensitive / multiline flags"),
            ("(abc)  (?:abc)", "Capturing / non-capturing group"),
            ("(?=x)  (?!x)", "Positive / negative lookahead"),
            ("\\bword\\b", "Whole word boundary"),
            ("[a-z0-9_]", "Character class"),
            ("[^abc]", "Negated character class"),
            ("a|b", "Alternation (a or b)"),
        ]),
        CheatSheetSection(id: "mime", title: "Common MIME Types", symbol: "doc.badge.gearshape", items: [
            ("application/json", "JSON data (.json)"),
            ("application/pdf", "PDF document (.pdf)"),
            ("application/zip", "ZIP archive (.zip)"),
            ("application/octet-stream", "Arbitrary binary file"),
            ("text/plain; charset=utf-8", "Plain text (.txt)"),
            ("text/html; charset=utf-8", "HTML page (.html)"),
            ("text/css", "Stylesheet (.css)"),
            ("text/csv", "CSV spreadsheet (.csv)"),
            ("image/png", "PNG image (.png)"),
            ("image/jpeg", "JPEG image (.jpg)"),
            ("image/webp", "WebP image (.webp)"),
            ("image/svg+xml", "SVG vector (.svg)"),
            ("audio/mp4", "M4A audio (.m4a)"),
            ("video/mp4", "MP4 video (.mp4)"),
        ]),
        CheatSheetSection(id: "docker", title: "Docker Commands", symbol: "shippingbox.fill", items: [
            ("docker ps -a", "List all containers"),
            ("docker compose up -d --build", "Build and run stack detached"),
            ("docker compose logs -f svc", "Tail logs for a service"),
            ("docker exec -it <id> sh", "Open shell inside container"),
            ("docker system prune -af", "Remove unused images/containers"),
            ("docker build -t app:dev .", "Build tagged image"),
            ("docker volume ls", "List named volumes"),
        ]),
        CheatSheetSection(id: "mac", title: "macOS Shortcuts", symbol: "command", items: [
            ("⌘⇧3 / ⌘⇧4 / ⌘⇧5", "Screenshot full / region / panel"),
            ("⌘⇧.", "Toggle hidden files in Finder"),
            ("⌘Space", "Spotlight search"),
            ("⌃⌘Space", "Emoji & Symbol picker"),
            ("⌃⌘Q", "Lock screen"),
            ("⌥⌘Esc", "Force Quit menu"),
            ("⌃⌥⌘V", "Jerox Clipboard History"),
            ("⌃⌥⌘J", "Jerox Studio Toolbox"),
            ("⌘⇧R", "Jerox Rephrase Selection"),
            ("⌃⌥⌘D", "Jerox Dictate"),
            ("⌃⌥⌘T", "Jerox Read Screen Text"),
        ]),
    ]
}

struct SavedSnippet: Codable, Identifiable, Equatable {
    var id: String
    var title: String
    var body: String
    var tags: String
}

enum SnippetStore {
    static var fileURL: URL {
        ClipboardHistory.supportURL.appendingPathComponent("resources.json")
    }

    static func load() -> [SavedSnippet] {
        guard let data = try? Data(contentsOf: fileURL),
              let items = try? JSONDecoder().decode([SavedSnippet].self, from: data) else {
            return [
                SavedSnippet(id: "default-sig", title: "Email Sign-off", body: "Best regards,\n— Sent on {{date}}", tags: "email"),
                SavedSnippet(id: "default-bug", title: "Bug Report Template", body: "## Issue\n\n## Steps to Reproduce\n1. \n\n## Expected vs Actual\n\n## Logged: {{date}} {{time}}", tags: "dev,template"),
            ]
        }
        return items
    }

    static func save(_ items: [SavedSnippet]) {
        let dir = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(items) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    static func expand(_ body: String, clipboard: String = "") -> String {
        let df = DateFormatter(); df.dateStyle = .medium; df.timeStyle = .none
        let tf = DateFormatter(); tf.dateStyle = .none; tf.timeStyle = .short
        return body
            .replacingOccurrences(of: "{{date}}", with: df.string(from: Date()))
            .replacingOccurrences(of: "{{time}}", with: tf.string(from: Date()))
            .replacingOccurrences(of: "{{uuid}}", with: UUID().uuidString)
            .replacingOccurrences(of: "{{clipboard}}", with: clipboard)
    }
}
