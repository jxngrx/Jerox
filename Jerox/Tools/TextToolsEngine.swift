import Foundation

enum TextCaseKind: String, CaseIterable, Identifiable {
    case upper = "UPPERCASE"
    case lower = "lowercase"
    case title = "Title Case"
    case sentence = "Sentence case"
    case camel = "camelCase"
    case pascal = "PascalCase"
    case snake = "snake_case"
    case constant = "CONSTANT_CASE"
    case kebab = "kebab-case"
    case dot = "dot.case"
    case toggle = "tOGGLE cASE"

    var id: String { rawValue }
}

func splitIdentifierWords(_ text: String) -> [String] {
    var words: [String] = []
    var current = ""
    let chars = Array(text)
    for i in chars.indices {
        let ch = chars[i]
        if !ch.isLetter && !ch.isNumber {
            if !current.isEmpty { words.append(current); current = "" }
            continue
        }
        if i > 0, ch.isUppercase {
            let prev = chars[i - 1]
            let nextIsLower = (i + 1 < chars.count) && chars[i + 1].isLowercase
            if prev.isLowercase || prev.isNumber || (prev.isUppercase && nextIsLower) {
                if !current.isEmpty { words.append(current); current = "" }
            }
        }
        current.append(ch)
    }
    if !current.isEmpty { words.append(current) }
    return words
}

func convertTextCase(_ text: String, to kind: TextCaseKind) -> String {
    switch kind {
    case .upper: return text.uppercased()
    case .lower: return text.lowercased()
    case .title: return text.capitalized
    case .sentence:
        let lower = text.lowercased()
        var out = ""
        var capitalizeNext = true
        for ch in lower {
            if capitalizeNext && ch.isLetter {
                out.append(contentsOf: ch.uppercased())
                capitalizeNext = false
            } else {
                out.append(ch)
            }
            if ".!?\n".contains(ch) { capitalizeNext = true }
        }
        return out
    case .camel:
        let parts = splitIdentifierWords(text).map { $0.lowercased() }
        guard let first = parts.first else { return "" }
        return first + parts.dropFirst().map { $0.capitalized }.joined()
    case .pascal:
        return splitIdentifierWords(text).map { $0.lowercased().capitalized }.joined()
    case .snake:
        return splitIdentifierWords(text).map { $0.lowercased() }.joined(separator: "_")
    case .constant:
        return splitIdentifierWords(text).map { $0.uppercased() }.joined(separator: "_")
    case .kebab:
        return splitIdentifierWords(text).map { $0.lowercased() }.joined(separator: "-")
    case .dot:
        return splitIdentifierWords(text).map { $0.lowercased() }.joined(separator: ".")
    case .toggle:
        return String(text.map { ch in
            ch.isUppercase ? Character(ch.lowercased()) : Character(ch.uppercased())
        })
    }
}

func slugify(_ text: String) -> String {
    let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
    let lowered = folded.lowercased()
    var result = ""
    var lastDash = false
    for scalar in lowered.unicodeScalars {
        if CharacterSet.alphanumerics.contains(scalar) {
            result.unicodeScalars.append(scalar)
            lastDash = false
        } else if !lastDash && !result.isEmpty {
            result.append("-")
            lastDash = true
        }
    }
    return result.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
}

enum TextCleanAction: String, CaseIterable, Identifiable {
    case trimLines = "Trim Lines"
    case collapseSpaces = "Collapse Spaces"
    case removeBlankLines = "Remove Blank Lines"
    case deduplicateLines = "Deduplicate Lines"
    case sortAZ = "Sort A → Z"
    case sortZA = "Sort Z → A"
    case sortLength = "Sort by Length"
    case sortNumeric = "Sort Numerically"
    case reverseLines = "Reverse Lines"
    case shuffleLines = "Shuffle Lines"
    case numberLines = "Number Lines"
    case joinLines = "Join with Spaces"
    case stripMarkdown = "Strip Markdown"
    case smartToStraight = "Straight Quotes"
    case stripInvisible = "Strip Invisible Chars"
    case slug = "Make URL Slug"

    var id: String { rawValue }
}

func applyTextClean(_ text: String, action: TextCleanAction) -> String {
    let lines = text.components(separatedBy: .newlines)
    switch action {
    case .trimLines:
        return lines.map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: "\n")
    case .collapseSpaces:
        return lines.map {
            $0.replacingOccurrences(of: "[ \\t]+", with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespaces)
        }.joined(separator: "\n")
    case .removeBlankLines:
        return lines.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.joined(separator: "\n")
    case .deduplicateLines:
        var seen = Set<String>()
        return lines.filter { seen.insert($0).inserted }.joined(separator: "\n")
    case .sortAZ:
        return lines.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }.joined(separator: "\n")
    case .sortZA:
        return lines.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedDescending }.joined(separator: "\n")
    case .sortLength:
        return lines.sorted { $0.count < $1.count }.joined(separator: "\n")
    case .sortNumeric:
        return lines.sorted { $0.localizedStandardCompare($1) == .orderedAscending }.joined(separator: "\n")
    case .reverseLines:
        return lines.reversed().joined(separator: "\n")
    case .shuffleLines:
        return lines.shuffled().joined(separator: "\n")
    case .numberLines:
        return lines.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
    case .joinLines:
        return lines.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: " ")
    case .stripMarkdown:
        return stripMarkdown(text)
    case .smartToStraight:
        return text
            .replacingOccurrences(of: "“", with: "\"")
            .replacingOccurrences(of: "”", with: "\"")
            .replacingOccurrences(of: "‘", with: "'")
            .replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "—", with: "--")
            .replacingOccurrences(of: "–", with: "-")
    case .stripInvisible:
        let invisible: Set<UInt32> = [0x200B, 0x200C, 0x200D, 0x200E, 0x200F, 0xFEFF, 0x00AD, 0x2060]
        return String(String.UnicodeScalarView(text.unicodeScalars.filter { !invisible.contains($0.value) }))
    case .slug:
        return slugify(text)
    }
}

struct TextStats {
    var characters: Int
    var charactersNoSpaces: Int
    var words: Int
    var lines: Int
    var sentences: Int
    var paragraphs: Int
    var utf8Bytes: Int
    var invisibleCount: Int
    var readingMinutes: Int
}

func computeTextStats(_ text: String) -> TextStats {
    let invisible: Set<UInt32> = [0x200B, 0x200C, 0x200D, 0x200E, 0x200F, 0xFEFF, 0x00AD, 0x2060]
    let words = text.split { $0.isWhitespace || $0.isNewline }.count
    let lines = text.isEmpty ? 0 : text.components(separatedBy: .newlines).count
    let sentences = text.split(whereSeparator: { ".!?".contains($0) })
        .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
    let paragraphs = text.components(separatedBy: "\n\n")
        .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
    let inv = text.unicodeScalars.filter { invisible.contains($0.value) }.count
    let read = max(words == 0 ? 0 : 1, Int((Double(words) / 220.0).rounded(.up)))
    return TextStats(
        characters: text.count,
        charactersNoSpaces: text.filter { !$0.isWhitespace && !$0.isNewline }.count,
        words: words,
        lines: lines,
        sentences: sentences,
        paragraphs: paragraphs,
        utf8Bytes: text.utf8.count,
        invisibleCount: inv,
        readingMinutes: read
    )
}

enum ExtractKind: String, CaseIterable, Identifiable {
    case emails = "Emails"
    case urls = "URLs"
    case ipv4 = "IPv4 Addresses"
    case numbers = "Numbers"
    case hashtags = "Hashtags"
    case phones = "Phone Numbers"

    var id: String { rawValue }

    var pattern: String {
        switch self {
        case .emails: #"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#
        case .urls: #"https?://[^\s<>"'\)\]]+"#
        case .ipv4: #"\b(?:(?:25[0-5]|2[0-4]\d|[01]?\d\d?)\.){3}(?:25[0-5]|2[0-4]\d|[01]?\d\d?)\b"#
        case .numbers: #"-?\d+(?:\.\d+)?"#
        case .hashtags: #"#[A-Za-z0-9_]+"#
        case .phones: #"(?:\+?\d[\d\s\-()]{7,}\d)"#
        }
    }
}

func extractMatches(from text: String, kind: ExtractKind, unique: Bool = true) -> [String] {
    guard let regex = try? NSRegularExpression(pattern: kind.pattern) else { return [] }
    let range = NSRange(text.startIndex..., in: text)
    var results: [String] = []
    var seen = Set<String>()
    for match in regex.matches(in: text, range: range) {
        if let r = Range(match.range, in: text) {
            let value = String(text[r]).trimmingCharacters(in: .whitespaces)
            if !unique || seen.insert(value).inserted {
                results.append(value)
            }
        }
    }
    return results
}

struct DiffLine: Identifiable, Equatable {
    enum Kind { case same, removed, added }
    let id: Int
    let kind: Kind
    let text: String
}

func computeLineDiff(old: String, new: String) -> [DiffLine] {
    let a = old.components(separatedBy: .newlines)
    let b = new.components(separatedBy: .newlines)
    let diff = b.difference(from: a)
    var removed = Set<Int>()
    var added = Set<Int>()
    for change in diff {
        switch change {
        case .remove(let offset, _, _): removed.insert(offset)
        case .insert(let offset, _, _): added.insert(offset)
        }
    }
    var output: [DiffLine] = []
    var i = 0
    var j = 0
    var id = 0
    while i < a.count || j < b.count {
        if i < a.count && removed.contains(i) {
            output.append(DiffLine(id: id, kind: .removed, text: a[i])); id += 1; i += 1
        } else if j < b.count && added.contains(j) {
            output.append(DiffLine(id: id, kind: .added, text: b[j])); id += 1; j += 1
        } else if i < a.count && j < b.count {
            output.append(DiffLine(id: id, kind: .same, text: a[i])); id += 1; i += 1; j += 1
        } else {
            break
        }
    }
    return output
}

func generateLoremIpsum(paragraphs: Int) -> String {
    let pool = [
        "Lorem ipsum dolor sit amet, consectetur adipiscing elit, sed do eiusmod tempor incididunt ut labore et dolore magna aliqua. Ut enim ad minim veniam, quis nostrud exercitation ullamco laboris nisi ut aliquip ex ea commodo consequat.",
        "Duis aute irure dolor in reprehenderit in voluptate velit esse cillum dolore eu fugiat nulla pariatur. Excepteur sint occaecat cupidatat non proident, sunt in culpa qui officia deserunt mollit anim id est laborum.",
        "Sed ut perspiciatis unde omnis iste natus error sit voluptatem accusantium doloremque laudantium, totam rem aperiam, eaque ipsa quae ab illo inventore veritatis et quasi architecto beatae vitae dicta sunt explicabo.",
        "Nemo enim ipsam voluptatem quia voluptas sit aspernatur aut odit aut fugit, sed quia consequuntur magni dolores eos qui ratione voluptatem sequi nesciunt.",
        "Neque porro quisquam est, qui dolorem ipsum quia dolor sit amet, consectetur, adipisci velit, sed quia non numquam eius modi tempora incidunt ut labore et dolore magnam aliquam quaerat voluptatem.",
    ]
    let count = max(1, min(20, paragraphs))
    return (0..<count).map { pool[$0 % pool.count] }.joined(separator: "\n\n")
}
