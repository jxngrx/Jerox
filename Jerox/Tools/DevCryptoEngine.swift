import CryptoKit
import Foundation

// MARK: - JSON & Codegen

func formatJSONString(_ text: String, sortedKeys: Bool = true, minify: Bool = false) -> Result<String, ToolError> {
    guard let data = text.data(using: .utf8) else { return .failure("Invalid UTF-8 text.") }
    do {
        let obj = try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        var options: JSONSerialization.WritingOptions = []
        if !minify { options.insert(.prettyPrinted) }
        if sortedKeys { options.insert(.sortedKeys) }
        if #available(macOS 10.15, *) { options.insert(.withoutEscapingSlashes) }
        let out = try JSONSerialization.data(withJSONObject: obj, options: options)
        return .success(String(data: out, encoding: .utf8) ?? "")
    } catch {
        return .failure(ToolError(error.localizedDescription))
    }
}

func jsonToCSV(_ text: String) -> Result<String, ToolError> {
    guard let data = text.data(using: .utf8),
          let arr = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]],
          !arr.isEmpty else {
        return .failure("Expected a non-empty JSON array of objects.")
    }
    let headers = Array(Set(arr.flatMap(\.keys))).sorted()
    func escape(_ value: Any?) -> String {
        let raw = value.map { "\($0)" } ?? ""
        if raw.contains(",") || raw.contains("\"") || raw.contains("\n") {
            return "\"" + raw.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return raw
    }
    var lines = [headers.map { escape($0) }.joined(separator: ",")]
    for row in arr {
        lines.append(headers.map { escape(row[$0]) }.joined(separator: ","))
    }
    return .success(lines.joined(separator: "\n"))
}

func jsonToMarkdownTable(_ text: String) -> Result<String, ToolError> {
    guard let data = text.data(using: .utf8),
          let arr = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]],
          !arr.isEmpty else {
        return .failure("Expected a non-empty JSON array of objects.")
    }
    let headers = Array(Set(arr.flatMap(\.keys))).sorted()
    var lines = [
        "| " + headers.joined(separator: " | ") + " |",
        "| " + headers.map { _ in "---" }.joined(separator: " | ") + " |",
    ]
    for row in arr {
        let cells = headers.map { "\(row[$0] ?? "")".replacingOccurrences(of: "|", with: "\\|").replacingOccurrences(of: "\n", with: " ") }
        lines.append("| " + cells.joined(separator: " | ") + " |")
    }
    return .success(lines.joined(separator: "\n"))
}

func csvToJSON(_ text: String) -> Result<String, ToolError> {
    let lines = text.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
    guard lines.count >= 2 else { return .failure("Need at least a header row and one data row.") }
    func splitCSV(_ line: String) -> [String] {
        var result: [String] = []
        var cur = ""
        var inQuotes = false
        let chars = Array(line)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c == "\"" {
                if inQuotes && i + 1 < chars.count && chars[i + 1] == "\"" {
                    cur.append("\""); i += 1
                } else { inQuotes.toggle() }
            } else if c == "," && !inQuotes {
                result.append(cur); cur = ""
            } else { cur.append(c) }
            i += 1
        }
        result.append(cur)
        return result
    }
    let headers = splitCSV(lines[0]).map { $0.trimmingCharacters(in: .whitespaces) }
    var rows: [[String: String]] = []
    for line in lines.dropFirst() {
        let vals = splitCSV(line)
        var row: [String: String] = [:]
        for (idx, h) in headers.enumerated() {
            row[h] = idx < vals.count ? vals[idx].trimmingCharacters(in: .whitespaces) : ""
        }
        rows.append(row)
    }
    guard let data = try? JSONSerialization.data(withJSONObject: rows, options: [.prettyPrinted, .sortedKeys]),
          let out = String(data: data, encoding: .utf8) else { return .failure("Failed to encode JSON.") }
    return .success(out)
}

func jsonToSwiftCodable(_ text: String, rootName: String = "Root") -> Result<String, ToolError> {
    guard let data = text.data(using: .utf8),
          let obj = try? JSONSerialization.jsonObject(with: data) else {
        return .failure("Invalid JSON.")
    }
    var structs: [String] = []
    var emitted = Set<String>()
    func typeName(_ key: String) -> String {
        let p = convertTextCase(key, to: .pascal)
        return p.isEmpty ? "Item" : p
    }
    func infer(_ value: Any, key: String) -> String {
        switch value {
        case let num as NSNumber:
            if CFGetTypeID(num) == CFBooleanGetTypeID() { return "Bool" }
            return num.doubleValue.rounded() == num.doubleValue && !"\(num)".contains(".") ? "Int" : "Double"
        case is String: return "String"
        case is NSNull: return "String?"
        case let arr as [Any]:
            guard let first = arr.first else { return "[String]" }
            return "[\(infer(first, key: key + "Item"))]"
        case let dict as [String: Any]:
            let name = typeName(key)
            emitStruct(dict, name: name)
            return name
        default: return "String"
        }
    }
    func emitStruct(_ dict: [String: Any], name: String) {
        guard emitted.insert(name).inserted else { return }
        var fields: [String] = []
        var codingKeys: [(String, String)] = []
        for k in dict.keys.sorted() {
            let prop = convertTextCase(k, to: .camel)
            let safeProp = prop.isEmpty ? "field" : prop
            let t = infer(dict[k]!, key: k)
            fields.append("    let \(safeProp): \(t)")
            if safeProp != k { codingKeys.append((safeProp, k)) }
        }
        var block = "struct \(name): Codable {\n" + fields.joined(separator: "\n")
        if !codingKeys.isEmpty {
            block += "\n\n    enum CodingKeys: String, CodingKey {\n"
            block += codingKeys.map { "        case \($0.0) = \"\($0.1)\"" }.joined(separator: "\n")
            block += "\n    }"
        }
        block += "\n}"
        structs.insert(block, at: 0)
    }
    if let dict = obj as? [String: Any] {
        emitStruct(dict, name: rootName)
    } else if let arr = obj as? [Any], let first = arr.first as? [String: Any] {
        emitStruct(first, name: rootName)
    } else {
        return .failure("Root JSON must be an object or array of objects.")
    }
    return .success(structs.joined(separator: "\n\n"))
}

func jsonToTypeScript(_ text: String, rootName: String = "Root") -> Result<String, ToolError> {
    guard let data = text.data(using: .utf8),
          let obj = try? JSONSerialization.jsonObject(with: data) else {
        return .failure("Invalid JSON.")
    }
    var interfaces: [String] = []
    var emitted = Set<String>()
    func infer(_ value: Any, key: String) -> String {
        switch value {
        case let num as NSNumber:
            if CFGetTypeID(num) == CFBooleanGetTypeID() { return "boolean" }
            return "number"
        case is String: return "string"
        case is NSNull: return "null"
        case let arr as [Any]:
            guard let first = arr.first else { return "unknown[]" }
            return "\(infer(first, key: key + "Item"))[]"
        case let dict as [String: Any]:
            let name = convertTextCase(key, to: .pascal)
            emit(dict, name: name.isEmpty ? "Item" : name)
            return name.isEmpty ? "Item" : name
        default: return "unknown"
        }
    }
    func emit(_ dict: [String: Any], name: String) {
        guard emitted.insert(name).inserted else { return }
        let lines = dict.keys.sorted().map { k -> String in
            let safeKey = k.range(of: "^[A-Za-z_][A-Za-z0-9_]*$", options: .regularExpression) != nil ? k : "\"\(k)\""
            return "  \(safeKey): \(infer(dict[k]!, key: k));"
        }
        interfaces.insert("export interface \(name) {\n\(lines.joined(separator: "\n"))\n}", at: 0)
    }
    if let dict = obj as? [String: Any] {
        emit(dict, name: rootName)
    } else if let arr = obj as? [Any], let first = arr.first as? [String: Any] {
        emit(first, name: rootName)
    } else {
        return .failure("Root JSON must be an object or array of objects.")
    }
    return .success(interfaces.joined(separator: "\n\n"))
}

// MARK: - Encoders / Decoders

enum CodecKind: String, CaseIterable, Identifiable {
    case base64 = "Base64"
    case base64URL = "Base64URL"
    case url = "URL Percent"
    case html = "HTML Entities"
    case hex = "Hex"
    case binary = "Binary"
    case jsonEscape = "JSON Escape"

    var id: String { rawValue }
}

func encodeCodec(_ text: String, kind: CodecKind) -> String {
    switch kind {
    case .base64: return Data(text.utf8).base64EncodedString()
    case .base64URL:
        return Data(text.utf8).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    case .url: return text.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? text
    case .html:
        return text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
    case .hex:
        return text.utf8.map { String(format: "%02x", $0) }.joined(separator: " ")
    case .binary:
        return text.utf8.map { byte in
            let s = String(byte, radix: 2)
            return String(repeating: "0", count: max(0, 8 - s.count)) + s
        }.joined(separator: " ")
    case .jsonEscape:
        guard let data = try? JSONSerialization.data(withJSONObject: [text]),
              let arr = String(data: data, encoding: .utf8),
              arr.count >= 4 else { return text }
        let inner = arr.dropFirst(2).dropLast(2)
        return String(inner)
    }
}

func decodeCodec(_ text: String, kind: CodecKind) -> Result<String, ToolError> {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    switch kind {
    case .base64:
        guard let data = Data(base64Encoded: trimmed, options: .ignoreUnknownCharacters),
              let out = String(data: data, encoding: .utf8) else { return .failure("Invalid Base64.") }
        return .success(out)
    case .base64URL:
        var s = trimmed.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while s.count % 4 != 0 { s.append("=") }
        guard let data = Data(base64Encoded: s), let out = String(data: data, encoding: .utf8) else {
            return .failure("Invalid Base64URL.")
        }
        return .success(out)
    case .url:
        guard let out = text.removingPercentEncoding else { return .failure("Invalid percent encoding.") }
        return .success(out)
    case .html:
        return .success(text
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&"))
    case .hex:
        let clean = trimmed.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "0x", with: "")
        guard clean.count % 2 == 0 else { return .failure("Hex string must have even length.") }
        var bytes: [UInt8] = []
        var idx = clean.startIndex
        while idx < clean.endIndex {
            let next = clean.index(idx, offsetBy: 2)
            guard let b = UInt8(clean[idx..<next], radix: 16) else { return .failure("Invalid hex byte.") }
            bytes.append(b)
            idx = next
        }
        return .success(String(decoding: bytes, as: UTF8.self))
    case .binary:
        let parts = trimmed.split { $0.isWhitespace }
        var bytes: [UInt8] = []
        for p in parts {
            guard let b = UInt8(p, radix: 2) else { return .failure(ToolError("Invalid binary byte: \(p)")) }
            bytes.append(b)
        }
        return .success(String(decoding: bytes, as: UTF8.self))
    case .jsonEscape:
        guard let data = "[\"\(text)\"]".data(using: .utf8),
              let arr = (try? JSONSerialization.jsonObject(with: data)) as? [String],
              let out = arr.first else { return .failure("Invalid escaped JSON string.") }
        return .success(out)
    }
}

// MARK: - JWT Decoder

struct JWTDecoded {
    var header: String
    var payload: String
    var signature: String
    var expiryStatus: String?
}

func decodeJWT(_ token: String) -> Result<JWTDecoded, ToolError> {
    let parts = token.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ".", omittingEmptySubsequences: false)
    guard parts.count >= 2 else { return .failure("JWT must have header.payload.signature format.") }
    func decodePart(_ raw: Substring) -> Result<(String, [String: Any]?), ToolError> {
        var s = String(raw).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while s.count % 4 != 0 { s.append("=") }
        guard let data = Data(base64Encoded: s) else { return .failure("Invalid Base64URL segment.") }
        let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        if let obj, let pretty = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]),
           let str = String(data: pretty, encoding: .utf8) {
            return .success((str, obj))
        }
        return .success((String(decoding: data, as: UTF8.self), nil))
    }
    switch (decodePart(parts[0]), decodePart(parts[1])) {
    case (.success(let h), .success(let p)):
        var expiry: String?
        if let exp = p.1?["exp"] as? TimeInterval {
            let date = Date(timeIntervalSince1970: exp)
            let fmt = RelativeDateTimeFormatter()
            fmt.unitsStyle = .full
            let rel = fmt.localizedString(for: date, relativeTo: Date())
            expiry = date < Date() ? "Expired \(rel)" : "Valid · expires \(rel)"
        }
        return .success(JWTDecoded(
            header: h.0,
            payload: p.0,
            signature: parts.count > 2 ? String(parts[2]) : "",
            expiryStatus: expiry
        ))
    case (.failure(let e), _), (_, .failure(let e)):
        return .failure(e)
    }
}

// MARK: - Hashing & AES-GCM

struct HashBundle {
    var md5: String
    var sha1: String
    var sha256: String
    var sha512: String
    var hmacSHA256: String
}

func computeHashes(data: Data, hmacKey: String = "") -> HashBundle {
    func hex<D: Digest>(_ d: D) -> String { d.map { String(format: "%02x", $0) }.joined() }
    let key = SymmetricKey(data: Data(hmacKey.utf8))
    let hmac = HMAC<SHA256>.authenticationCode(for: data, using: key)
    return HashBundle(
        md5: hex(Insecure.MD5.hash(data: data)),
        sha1: hex(Insecure.SHA1.hash(data: data)),
        sha256: hex(SHA256.hash(data: data)),
        sha512: hex(SHA512.hash(data: data)),
        hmacSHA256: hmac.map { String(format: "%02x", $0) }.joined()
    )
}

func aesEncrypt(_ plaintext: String, passphrase: String) -> Result<String, ToolError> {
    guard !passphrase.isEmpty else { return .failure("Enter a passphrase.") }
    let keyData = SHA256.hash(data: Data(passphrase.utf8))
    let key = SymmetricKey(data: Data(keyData))
    do {
        let sealed = try AES.GCM.seal(Data(plaintext.utf8), using: key)
        guard let combined = sealed.combined else { return .failure("Seal failed.") }
        return .success(combined.base64EncodedString())
    } catch {
        return .failure(ToolError(error.localizedDescription))
    }
}

func aesDecrypt(_ base64: String, passphrase: String) -> Result<String, ToolError> {
    guard !passphrase.isEmpty else { return .failure("Enter a passphrase.") }
    guard let raw = Data(base64Encoded: base64.trimmingCharacters(in: .whitespacesAndNewlines)) else {
        return .failure("Invalid Base64 ciphertext.")
    }
    let key = SymmetricKey(data: Data(SHA256.hash(data: Data(passphrase.utf8))))
    do {
        let box = try AES.GCM.SealedBox(combined: raw)
        let opened = try AES.GCM.open(box, using: key)
        return .success(String(decoding: opened, as: UTF8.self))
    } catch {
        return .failure("Decryption failed — wrong passphrase or corrupted data.")
    }
}

// MARK: - Generators

func generatePassword(length: Int, upper: Bool = true, lower: Bool = true, digits: Bool = true, symbols: Bool = true) -> String {
    var pool = ""
    if upper { pool += "ABCDEFGHJKLMNPQRSTUVWXYZ" }
    if lower { pool += "abcdefghijkmnopqrstuvwxyz" }
    if digits { pool += "23456789" }
    if symbols { pool += "!@#$%^&*()-_=+[]{}" }
    if pool.isEmpty { pool = "abcdefghijklmnopqrstuvwxyz0123456789" }
    let chars = Array(pool)
    return String((0..<max(4, min(128, length))).map { _ in chars.randomElement()! })
}

func generateNanoID(length: Int = 21) -> String {
    let chars = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ_abcdefghijklmnopqrstuvwxyz-")
    return String((0..<max(6, min(64, length))).map { _ in chars.randomElement()! })
}

// MARK: - Cron Explainer

func explainCron(_ expr: String) -> String {
    let parts = expr.trimmingCharacters(in: .whitespacesAndNewlines).split { $0.isWhitespace }.map(String.init)
    guard parts.count == 5 else { return "Enter 5 fields: minute hour day-of-month month day-of-week (e.g. */15 * * * *)" }
    let (min, hour, dom, mon, dow) = (parts[0], parts[1], parts[2], parts[3], parts[4])
    if expr.trimmingCharacters(in: .whitespaces) == "* * * * *" { return "Every minute" }
    if min.hasPrefix("*/"), hour == "*", dom == "*", mon == "*", dow == "*" {
        return "Every \(min.dropFirst(2)) minutes"
    }
    if min == "0", hour.hasPrefix("*/"), dom == "*", mon == "*", dow == "*" {
        return "Every \(hour.dropFirst(2)) hours"
    }
    var bits: [String] = []
    if min != "*" { bits.append("at minute \(min)") } else { bits.append("every minute") }
    if hour != "*" { bits.append("of hour \(hour)") }
    if dom != "*" { bits.append("on day \(dom) of the month") }
    if mon != "*" { bits.append("in month \(mon)") }
    if dow != "*" {
        let dayMap = ["0": "Sunday", "1": "Monday", "2": "Tuesday", "3": "Wednesday", "4": "Thursday", "5": "Friday", "6": "Saturday", "7": "Sunday"]
        bits.append("on \(dayMap[dow] ?? "weekday \(dow)")")
    }
    return bits.joined(separator: " ").prefix(1).uppercased() + bits.joined(separator: " ").dropFirst()
}

// MARK: - CIDR Subnet Calculator

struct CIDRInfo {
    var network: String
    var broadcast: String
    var netmask: String
    var firstUsable: String
    var lastUsable: String
    var totalAddresses: UInt64
    var usableHosts: UInt64
}

func calculateCIDR(_ input: String) -> Result<CIDRInfo, ToolError> {
    let parts = input.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "/")
    guard parts.count == 2, let prefix = Int(parts[1]), (0...32).contains(prefix) else {
        return .failure("Use IPv4 CIDR format, e.g. 192.168.1.0/24")
    }
    let octets = parts[0].split(separator: ".").compactMap { UInt32($0) }
    guard octets.count == 4, octets.allSatisfy({ $0 <= 255 }) else {
        return .failure("Invalid IPv4 address.")
    }
    let ip = (octets[0] << 24) | (octets[1] << 16) | (octets[2] << 8) | octets[3]
    let mask: UInt32 = prefix == 0 ? 0 : (0xFFFF_FFFF << (32 - prefix))
    let network = ip & mask
    let broadcast = network | ~mask
    let total: UInt64 = 1 << (32 - prefix)
    let usable: UInt64 = prefix >= 31 ? total : total - 2
    let first = prefix >= 31 ? network : network + 1
    let last = prefix >= 31 ? broadcast : broadcast - 1
    func fmt(_ v: UInt32) -> String {
        "\((v >> 24) & 0xFF).\((v >> 16) & 0xFF).\((v >> 8) & 0xFF).\(v & 0xFF)"
    }
    return .success(CIDRInfo(
        network: fmt(network),
        broadcast: fmt(broadcast),
        netmask: fmt(mask),
        firstUsable: fmt(first),
        lastUsable: fmt(last),
        totalAddresses: total,
        usableHosts: usable
    ))
}

// MARK: - cURL Converter

func parseCurl(_ cmd: String) -> (method: String, url: String, headers: [(String, String)], body: String?) {
    var tokens: [String] = []
    var current = ""
    var quote: Character?
    let normalized = cmd.replacingOccurrences(of: "\\\n", with: " ")
    for ch in normalized {
        if let q = quote {
            if ch == q { quote = nil } else { current.append(ch) }
        } else if ch == "\"" || ch == "'" {
            quote = ch
        } else if ch.isWhitespace {
            if !current.isEmpty { tokens.append(current); current = "" }
        } else {
            current.append(ch)
        }
    }
    if !current.isEmpty { tokens.append(current) }
    var method = "GET"
    var url = ""
    var headers: [(String, String)] = []
    var body: String?
    var i = 0
    while i < tokens.count {
        let t = tokens[i]
        if (t == "-X" || t == "--request"), i + 1 < tokens.count {
            method = tokens[i + 1].uppercased(); i += 2
        } else if (t == "-H" || t == "--header"), i + 1 < tokens.count {
            let h = tokens[i + 1]
            if let colon = h.firstIndex(of: ":") {
                headers.append((String(h[..<colon]).trimmingCharacters(in: .whitespaces), String(h[h.index(after: colon)...]).trimmingCharacters(in: .whitespaces)))
            }
            i += 2
        } else if (t == "-d" || t == "--data" || t == "--data-raw"), i + 1 < tokens.count {
            body = tokens[i + 1]
            if method == "GET" { method = "POST" }
            i += 2
        } else if t.hasPrefix("http://") || t.hasPrefix("https://") {
            url = t; i += 1
        } else {
            i += 1
        }
    }
    return (method, url, headers, body)
}

func curlToSwift(_ cmd: String) -> String {
    let p = parseCurl(cmd)
    guard !p.url.isEmpty else { return "// Paste a valid curl command with an http(s) URL" }
    var lines = [
        "var request = URLRequest(url: URL(string: \"\(p.url)\")!)",
        "request.httpMethod = \"\(p.method)\"",
    ]
    for (k, v) in p.headers {
        lines.append("request.setValue(\"\(v)\", forHTTPHeaderField: \"\(k)\")")
    }
    if let body = p.body {
        let escaped = body.replacingOccurrences(of: "\"", with: "\\\"")
        lines.append("request.httpBody = Data(\"\(escaped)\".utf8)")
    }
    lines.append("let (data, response) = try await URLSession.shared.data(for: request)")
    return lines.joined(separator: "\n")
}

func curlToFetch(_ cmd: String) -> String {
    let p = parseCurl(cmd)
    guard !p.url.isEmpty else { return "// Paste a valid curl command with an http(s) URL" }
    var lines = ["const response = await fetch(\"\(p.url)\", {", "  method: \"\(p.method)\","]
    if !p.headers.isEmpty {
        lines.append("  headers: {")
        for (k, v) in p.headers { lines.append("    \"\(k)\": \"\(v)\",") }
        lines.append("  },")
    }
    if let body = p.body {
        lines.append("  body: JSON.stringify(\(body)),")
    }
    lines.append("});")
    lines.append("const data = await response.json();")
    return lines.joined(separator: "\n")
}

func curlToPython(_ cmd: String) -> String {
    let p = parseCurl(cmd)
    guard !p.url.isEmpty else { return "# Paste a valid curl command with an http(s) URL" }
    var lines = ["import requests", ""]
    if !p.headers.isEmpty {
        lines.append("headers = {")
        for (k, v) in p.headers { lines.append("    \"\(k)\": \"\(v)\",") }
        lines.append("}")
    }
    var args = ["\"\(p.url)\""]
    if !p.headers.isEmpty { args.append("headers=headers") }
    if let body = p.body { args.append("data=\(String(reflecting: body))") }
    lines.append("response = requests.\(p.method.lowercased())(\(args.joined(separator: ", ")))")
    lines.append("print(response.text)")
    return lines.joined(separator: "\n")
}

// MARK: - Simple Formatters (CSS / SQL / XML)

func formatCSS(_ text: String, minify: Bool) -> String {
    if minify {
        return text
            .replacingOccurrences(of: #"/\*[\s\S]*?\*/"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s*([{}:;,])\s*"#, with: "$1", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
    return text
        .replacingOccurrences(of: "{", with: " {\n  ")
        .replacingOccurrences(of: ";", with: ";\n  ")
        .replacingOccurrences(of: "}", with: "\n}\n")
        .replacingOccurrences(of: #"\n  \n\}"#, with: "\n}", options: .regularExpression)
        .trimmingCharacters(in: .whitespacesAndNewlines)
}

func formatSQL(_ text: String) -> String {
    let keywords = ["SELECT", "FROM", "WHERE", "GROUP BY", "ORDER BY", "HAVING", "LIMIT", "INNER JOIN", "LEFT JOIN", "RIGHT JOIN", "JOIN", "VALUES", "SET", "AND", "OR"]
    var out = text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
    for kw in keywords {
        out = out.replacingOccurrences(of: "(?i)\\b\(kw)\\b", with: "\n\(kw)", options: .regularExpression)
    }
    return out.trimmingCharacters(in: .whitespacesAndNewlines)
}

func formatXML(_ text: String) -> String {
    guard let doc = try? XMLDocument(xmlString: text, options: .nodePreserveWhitespace) else {
        return "Invalid XML"
    }
    return doc.xmlString(options: [.nodePrettyPrint])
}
