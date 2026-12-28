import AppKit
import SwiftUI

struct DevStudioView: View {
    @Binding var selectedTool: ToolID
    @Binding var incomingText: String

    @State private var input = "{\"name\":\"Jerox\",\"version\":2,\"features\":[\"clipboard\",\"studio\",\"whisper\"],\"offline\":true}"
    @State private var output = ""
    @State private var errorText = ""
    @State private var rootTypeName = "JeroxConfig"
    @State private var codecKind: CodecKind = .base64
    @State private var jwtInput = ""
    @State private var hmacKey = ""
    @State private var aesPass = ""
    @State private var genLength = 24
    @State private var genUpper = true
    @State private var genLower = true
    @State private var genDigits = true
    @State private var genSymbols = true
    @State private var generatedValue = ""
    @State private var uuidCount = 5
    @State private var regexPattern = #"\b\w+@\w+\.\w+\b"#
    @State private var regexSample = "Contact hello@jxngrx.com or support@example.org for details."
    @State private var epochInput = "\(Int(Date().timeIntervalSince1970))"
    @State private var cronExpr = "*/15 * * * *"
    @State private var permBits = [true, true, true, true, false, true, true, false, true] // 755
    @State private var baseInput = "255"
    @State private var baseRadix = 10
    @State private var cidrInput = "192.168.1.0/24"
    @State private var curlInput = "curl -X POST https://api.example.com/v1/items -H \"Content-Type: application/json\" -d '{\"hello\":\"world\"}'"
    @State private var formatKind = "SQL"

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ToolHeader(
                    title: "Dev",
                    subtitle: "JSON, encoding, hashes, regex, dates and more.",
                    symbol: ToolCategory.developer.symbol,
                    color: ToolCategory.developer.color
                )

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(ToolCatalog.tools(in: .developer)) { tool in
                            Button {
                                selectedTool = tool.id
                                errorText = ""
                            } label: {
                                Label(tool.title, systemImage: tool.symbol)
                                    .font(.system(size: 12, weight: .medium))
                                    .padding(.horizontal, 11).padding(.vertical, 6)
                                    .foregroundStyle(selectedTool == tool.id ? .white : .primary)
                                    .background(selectedTool == tool.id ? ToolCategory.developer.color : Color.primary.opacity(0.06), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                toolBody

                if !errorText.isEmpty {
                    HStack {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        Text(errorText).font(.caption).textSelection(.enabled)
                        Spacer()
                    }.padding(10).glassCard(radius: 10, padded: false)
                }
            }
            .padding(24)
        }
        .onAppear { consumeIncoming() }
        .onChange(of: incomingText) { _, _ in consumeIncoming() }
    }

    @ViewBuilder
    private var toolBody: some View {
        switch selectedTool {
        case .devJSON:
            VStack(alignment: .leading, spacing: 12) {
                MonoEditor(text: $input, placeholder: "Paste JSON or CSV…", minHeight: 150)
                HStack(spacing: 8) {
                    Button("Format") { runResult(formatJSONString(input, sortedKeys: true, minify: false)) }.buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.developer.color))
                    Button("Minify") { runResult(formatJSONString(input, sortedKeys: false, minify: true)) }.buttonStyle(.bordered)
                    Button("JSON → CSV") { runResult(jsonToCSV(input)) }.buttonStyle(.bordered)
                    Button("CSV → JSON") { runResult(csvToJSON(input)) }.buttonStyle(.bordered)
                    Button("JSON → MD Table") { runResult(jsonToMarkdownTable(input)) }.buttonStyle(.bordered)
                    Spacer()
                    CopyActionButton(text: output)
                }
                MonoEditor(text: $output, editable: false, minHeight: 160)
            }.glassCard()

        case .devCodegen:
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    TextField("Root Type Name", text: $rootTypeName).textFieldStyle(.roundedBorder).frame(width: 200)
                    Button("→ Swift Codable") { runResult(jsonToSwiftCodable(input, rootName: rootTypeName)) }.buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.developer.color))
                    Button("→ TypeScript") { runResult(jsonToTypeScript(input, rootName: rootTypeName)) }.buttonStyle(.bordered)
                    Spacer()
                    CopyActionButton(text: output)
                }
                MonoEditor(text: $input, placeholder: "Paste JSON object or array…", minHeight: 120)
                MonoEditor(text: $output, editable: false, minHeight: 190)
            }.glassCard()

        case .devEncode:
            VStack(alignment: .leading, spacing: 12) {
                Picker("Codec", selection: $codecKind) {
                    ForEach(CodecKind.allCases) { k in Text(k.rawValue).tag(k) }
                }
                MonoEditor(text: $input, placeholder: "Input text…", minHeight: 120)
                HStack {
                    Button("Encode →") { errorText = ""; output = encodeCodec(input, kind: codecKind) }.buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.developer.color))
                    Button("← Decode") { runResult(decodeCodec(input, kind: codecKind)) }.buttonStyle(.bordered)
                    Spacer()
                    CopyActionButton(text: output)
                }
                MonoEditor(text: $output, editable: false, minHeight: 120)
            }.glassCard()

        case .devJWT:
            VStack(alignment: .leading, spacing: 12) {
                MonoEditor(text: $jwtInput, placeholder: "Paste JWT token (eyJhbGciOi…)", minHeight: 90)
                Button("Decode JWT") {
                    switch decodeJWT(jwtInput) {
                    case .success(let d):
                        errorText = ""
                        output = "// HEADER\n\(d.header)\n\n// PAYLOAD\n\(d.payload)\n\n// STATUS\n\(d.expiryStatus ?? "No exp claim")"
                    case .failure(let e): errorText = e.message
                    }
                }.buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.developer.color))
                MonoEditor(text: $output, editable: false, minHeight: 200)
            }.glassCard()

        case .devHash:
            let bundle = computeHashes(data: Data(input.utf8), hmacKey: hmacKey)
            VStack(alignment: .leading, spacing: 12) {
                MonoEditor(text: $input, placeholder: "Text to hash…", minHeight: 100)
                TextField("HMAC Secret (optional)", text: $hmacKey).textFieldStyle(.roundedBorder)
                ForEach([("MD5", bundle.md5), ("SHA-1", bundle.sha1), ("SHA-256", bundle.sha256), ("SHA-512", bundle.sha512), ("HMAC-SHA256", bundle.hmacSHA256)], id: \.0) { label, val in
                    HStack {
                        Text(label).font(.caption.bold()).foregroundStyle(.secondary).frame(width: 96, alignment: .leading)
                        Text(val).font(.system(size: 11.5, design: .monospaced)).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                        Spacer()
                        CopyActionButton(title: "Copy", text: val)
                    }
                    Divider()
                }
            }.glassCard()

        case .devAES:
            VStack(alignment: .leading, spacing: 12) {
                SecureField("Passphrase", text: $aesPass).textFieldStyle(.roundedBorder)
                MonoEditor(text: $input, placeholder: "Plaintext or Base64 ciphertext…", minHeight: 110)
                HStack {
                    Button("Encrypt (AES-256-GCM)") { runResult(aesEncrypt(input, passphrase: aesPass)) }.buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.developer.color))
                    Button("Decrypt") { runResult(aesDecrypt(input, passphrase: aesPass)) }.buttonStyle(.bordered)
                    Spacer()
                    CopyActionButton(text: output)
                }
                MonoEditor(text: $output, editable: false, minHeight: 110)
            }.glassCard()

        case .devGenerators:
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Stepper("Password Length: \(genLength)", value: $genLength, in: 8...64)
                    Toggle("A-Z", isOn: $genUpper)
                    Toggle("a-z", isOn: $genLower)
                    Toggle("0-9", isOn: $genDigits)
                    Toggle("Symbols", isOn: $genSymbols)
                }
                HStack(spacing: 8) {
                    Button("Generate Password") { generatedValue = generatePassword(length: genLength, upper: genUpper, lower: genLower, digits: genDigits, symbols: genSymbols) }
                        .buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.developer.color))
                    Button("UUID v4 (×\(uuidCount))") { generatedValue = (0..<uuidCount).map { _ in UUID().uuidString.lowercased() }.joined(separator: "\n") }.buttonStyle(.bordered)
                    Button("NanoID") { generatedValue = generateNanoID() }.buttonStyle(.bordered)
                    Stepper("", value: $uuidCount, in: 1...50).labelsHidden()
                    Spacer()
                    CopyActionButton(text: generatedValue)
                }
                MonoEditor(text: $generatedValue, editable: false, minHeight: 140)
            }.glassCard()

        case .devRegex:
            VStack(alignment: .leading, spacing: 12) {
                TextField("Regex pattern", text: $regexPattern).textFieldStyle(.roundedBorder)
                MonoEditor(text: $regexSample, minHeight: 110)
                let matches: [String] = {
                    guard let rx = try? NSRegularExpression(pattern: regexPattern) else { return ["Invalid regex"] }
                    let r = NSRange(regexSample.startIndex..., in: regexSample)
                    return rx.matches(in: regexSample, range: r).enumerated().compactMap { idx, m in
                        Range(m.range, in: regexSample).map { "[\(idx + 1)] \(regexSample[$0])" }
                    }
                }()
                Text("\(matches.count) \(matches.count == 1 ? "match" : "matches")").font(.caption).foregroundStyle(.secondary)
                MonoEditor(text: .constant(matches.joined(separator: "\n")), editable: false, minHeight: 120)
            }.glassCard()

        case .devTimestamp:
            let sec: TimeInterval = {
                let raw = Double(epochInput.trimmingCharacters(in: .whitespaces)) ?? Date().timeIntervalSince1970
                return raw > 10_000_000_000 ? raw / 1000 : raw
            }()
            let date = Date(timeIntervalSince1970: sec)
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    TextField("Unix timestamp (s or ms)", text: $epochInput).textFieldStyle(.roundedBorder)
                    Button("Now") { epochInput = "\(Int(Date().timeIntervalSince1970))" }.buttonStyle(.bordered)
                }
                ForEach(["UTC", "America/New_York", "America/Los_Angeles", "Europe/London", "Asia/Kolkata", "Asia/Tokyo"], id: \.self) { tz in
                    let str = formatTimestamp(date, tzID: tz)
                    HStack {
                        Text(tz).font(.caption.bold()).frame(width: 170, alignment: .leading).foregroundStyle(.secondary)
                        Text(str).font(.system(size: 12.5, design: .monospaced)).textSelection(.enabled)
                        Spacer()
                        CopyActionButton(title: "Copy", text: str)
                    }
                    Divider()
                }
                let iso = ISO8601DateFormatter().string(from: date)
                HStack {
                    Text("ISO 8601").font(.caption.bold()).frame(width: 170, alignment: .leading).foregroundStyle(.secondary)
                    Text(iso).font(.system(size: 12.5, design: .monospaced)).textSelection(.enabled)
                    Spacer()
                    CopyActionButton(title: "Copy", text: iso)
                }
            }.glassCard()

        case .devCron:
            VStack(alignment: .leading, spacing: 12) {
                TextField("Cron expression (e.g. */15 * * * *)", text: $cronExpr).textFieldStyle(.roundedBorder)
                Text(explainCron(cronExpr))
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(ToolCategory.developer.color)
                HStack(spacing: 8) {
                    ForEach(["* * * * *", "*/15 * * * *", "0 */6 * * *", "0 9 * * 1", "30 23 * * 5"], id: \.self) { preset in
                        Button(preset) { cronExpr = preset }.buttonStyle(.bordered).controlSize(.small)
                    }
                }
            }.glassCard()

        case .devChmod:
            let octal = [0, 3, 6].map { base in
                (permBits[base] ? 4 : 0) + (permBits[base + 1] ? 2 : 0) + (permBits[base + 2] ? 1 : 0)
            }.map(String.init).joined()
            let sym = permBits.enumerated().map { idx, on in on ? ["r", "w", "x"][idx % 3] : "-" }.joined()
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 24) {
                    StatPill(label: "Octal", value: "0\(octal)", tint: ToolCategory.developer.color)
                    StatPill(label: "Symbolic", value: sym, tint: .green)
                    StatPill(label: "Command", value: "chmod \(octal) file", tint: .secondary)
                    Spacer()
                    CopyActionButton(title: "Copy", text: "chmod \(octal)")
                }
                HStack(spacing: 32) {
                    ForEach(Array(["Owner", "Group", "Other"].enumerated()), id: \.offset) { g, label in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(label).font(.headline)
                            Toggle("Read (4)", isOn: $permBits[g * 3])
                            Toggle("Write (2)", isOn: $permBits[g * 3 + 1])
                            Toggle("Execute (1)", isOn: $permBits[g * 3 + 2])
                        }
                    }
                }
            }.glassCard()

        case .devBase:
            let value = UInt64(baseInput.trimmingCharacters(in: .whitespaces), radix: baseRadix)
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    TextField("Value", text: $baseInput).textFieldStyle(.roundedBorder)
                    Picker("Input Base", selection: $baseRadix) {
                        Text("DEC (10)").tag(10)
                        Text("HEX (16)").tag(16)
                        Text("BIN (2)").tag(2)
                        Text("OCT (8)").tag(8)
                    }.frame(width: 150)
                }
                if let value {
                    ForEach([("Decimal", String(value, radix: 10)), ("Hex", "0x" + String(value, radix: 16).uppercased()), ("Binary", String(value, radix: 2)), ("Octal", "0o" + String(value, radix: 8))], id: \.0) { lbl, s in
                        HStack {
                            Text(lbl).frame(width: 90, alignment: .leading).foregroundStyle(.secondary)
                            Text(s).font(.system(size: 13, design: .monospaced)).textSelection(.enabled)
                            Spacer()
                            CopyActionButton(title: "Copy", text: s)
                        }
                    }
                } else {
                    Text("Invalid number for base \(baseRadix).").font(.caption).foregroundStyle(.red)
                }
            }.glassCard()

        case .devCIDR:
            VStack(alignment: .leading, spacing: 12) {
                TextField("IPv4 / CIDR", text: $cidrInput).textFieldStyle(.roundedBorder)
                switch calculateCIDR(cidrInput) {
                case .success(let info):
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 155), spacing: 10)], spacing: 10) {
                        StatPill(label: "Network", value: info.network, tint: ToolCategory.developer.color)
                        StatPill(label: "Netmask", value: info.netmask, tint: .indigo)
                        StatPill(label: "Broadcast", value: info.broadcast, tint: .orange)
                        StatPill(label: "First Usable", value: info.firstUsable, tint: .green)
                        StatPill(label: "Last Usable", value: info.lastUsable, tint: .green)
                        StatPill(label: "Usable Hosts", value: "\(info.usableHosts)", tint: .purple)
                    }
                case .failure(let e):
                    Text(e.message).font(.caption).foregroundStyle(.red)
                }
            }.glassCard()

        case .devCurl:
            VStack(alignment: .leading, spacing: 12) {
                MonoEditor(text: $curlInput, minHeight: 100)
                HStack {
                    Button("→ Swift URLSession") { output = curlToSwift(curlInput) }.buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.developer.color))
                    Button("→ JS fetch") { output = curlToFetch(curlInput) }.buttonStyle(.bordered)
                    Button("→ Python requests") { output = curlToPython(curlInput) }.buttonStyle(.bordered)
                    Spacer()
                    CopyActionButton(text: output)
                }
                MonoEditor(text: $output, editable: false, minHeight: 160)
            }.glassCard()

        case .devFormat:
            VStack(alignment: .leading, spacing: 12) {
                Picker("Language", selection: $formatKind) {
                    Text("SQL").tag("SQL")
                    Text("CSS").tag("CSS")
                    Text("CSS Minify").tag("CSS Minify")
                    Text("XML").tag("XML")
                }.pickerStyle(.segmented)
                MonoEditor(text: $input, minHeight: 130)
                HStack {
                    Button("Format") {
                        switch formatKind {
                        case "SQL": output = formatSQL(input)
                        case "CSS": output = formatCSS(input, minify: false)
                        case "CSS Minify": output = formatCSS(input, minify: true)
                        default: output = formatXML(input)
                        }
                    }.buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.developer.color))
                    Spacer()
                    CopyActionButton(text: output)
                }
                MonoEditor(text: $output, editable: false, minHeight: 150)
            }.glassCard()

        default: EmptyView()
        }
    }

    private func formatTimestamp(_ date: Date, tzID: String) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss zzz"
        f.timeZone = TimeZone(identifier: tzID)
        return f.string(from: date)
    }

    private func runResult(_ res: Result<String, ToolError>) {
        switch res {
        case .success(let val): output = val; errorText = ""
        case .failure(let err): errorText = err.message
        }
    }

    private func consumeIncoming() {
        if !incomingText.isEmpty {
            input = incomingText
            jwtInput = incomingText
            incomingText = ""
        }
    }
}

struct PackRoot: View {
    @Bindable var state: PackState
    var body: some View { DevStudioView(selectedTool: $state.tool, incomingText: $state.text) }
}
