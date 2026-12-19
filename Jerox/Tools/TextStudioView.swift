import SwiftUI

struct TextStudioView: View {
    @Binding var selectedTool: ToolID
    @Binding var incomingText: String

    @State private var input = "Hello World! Paste or type text here to convert, clean, diff, extract, or rewrite."
    @State private var diffOld = "const status = 'draft';\nconst count = 3;\nconsole.log(status);"
    @State private var diffNew = "const status = 'published';\nconst count = 4;\nconst author = 'Jerox';\nconsole.log(status);"
    @State private var output = ""
    @State private var extractKind: ExtractKind = .emails
    @State private var findPattern = ""
    @State private var replaceWith = ""
    @State private var useRegex = false
    @State private var loremCount = 3
    @State private var rephraseBusy = false
    @State private var rephraseError = ""
    @State private var selectedPromptID = "friendly"

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ToolHeader(
                    title: "Text & Writing Studio",
                    subtitle: "Case converter, line cleaner, diff checker, extractors, regex replace, Markdown & AI rewrite.",
                    symbol: ToolCategory.text.symbol,
                    color: ToolCategory.text.color
                )

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(ToolCatalog.tools(in: .text)) { tool in
                            Button {
                                selectedTool = tool.id
                                rephraseError = ""
                            } label: {
                                Label(tool.title, systemImage: tool.symbol)
                                    .font(.system(size: 12, weight: .medium))
                                    .padding(.horizontal, 11).padding(.vertical, 6)
                                    .foregroundStyle(selectedTool == tool.id ? .white : .primary)
                                    .background(selectedTool == tool.id ? ToolCategory.text.color : Color.primary.opacity(0.06), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                toolBody
            }
            .padding(24)
        }
        .onAppear { consumeIncoming() }
        .onChange(of: incomingText) { _, _ in consumeIncoming() }
    }

    @ViewBuilder
    private var toolBody: some View {
        switch selectedTool {
        case .textCase:
            VStack(alignment: .leading, spacing: 12) {
                MonoEditor(text: $input, placeholder: "Type or paste text…", minHeight: 110)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 165), spacing: 10)], spacing: 10) {
                    ForEach(TextCaseKind.allCases) { kind in
                        let converted = convertTextCase(input, to: kind)
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(kind.rawValue).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                                Spacer()
                                CopyActionButton(title: "Copy", text: converted)
                            }
                            Text(converted).font(.system(size: 12.5, design: .monospaced)).lineLimit(2).textSelection(.enabled)
                        }
                        .glassCard(radius: 12)
                    }
                }
            }

        case .textClean:
            VStack(alignment: .leading, spacing: 12) {
                MonoEditor(text: $input, placeholder: "Paste messy text or lines…", minHeight: 130)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 8)], spacing: 8) {
                    ForEach(TextCleanAction.allCases) { action in
                        Button(action.rawValue) {
                            output = applyTextClean(input, action: action)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
                HStack {
                    Text("Result").font(.headline)
                    Spacer()
                    Button("Apply to Input") { if !output.isEmpty { input = output } }.buttonStyle(.bordered).controlSize(.small)
                    CopyActionButton(text: output)
                }
                MonoEditor(text: $output, placeholder: "Output appears here…", editable: false, minHeight: 130)
            }.glassCard()

        case .textDiff:
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading) { Text("Original").font(.caption.bold()).foregroundStyle(.secondary); MonoEditor(text: $diffOld, minHeight: 140) }
                    VStack(alignment: .leading) { Text("Modified").font(.caption.bold()).foregroundStyle(.secondary); MonoEditor(text: $diffNew, minHeight: 140) }
                }
                let lines = computeLineDiff(old: diffOld, new: diffNew)
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(lines) { line in
                        HStack(spacing: 8) {
                            Text(line.kind == .added ? "+" : line.kind == .removed ? "−" : " ")
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .foregroundStyle(line.kind == .added ? .green : line.kind == .removed ? .red : .secondary)
                                .frame(width: 14)
                            Text(line.text)
                                .font(.system(size: 12, design: .monospaced))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(
                            line.kind == .added ? Color.green.opacity(0.14) :
                                line.kind == .removed ? Color.red.opacity(0.14) : Color.clear
                        )
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .glassCard(radius: 12, padded: false)
            }

        case .textExtract:
            VStack(alignment: .leading, spacing: 12) {
                Picker("Extract", selection: $extractKind) {
                    ForEach(ExtractKind.allCases) { k in Text(k.rawValue).tag(k) }
                }.pickerStyle(.segmented)
                MonoEditor(text: $input, placeholder: "Paste logs, emails, or web text…", minHeight: 140)
                let hits = extractMatches(from: input, kind: extractKind).joined(separator: "\n")
                HStack {
                    Text("\(hits.isEmpty ? 0 : hits.components(separatedBy: "\n").count) unique match(es)").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    CopyActionButton(text: hits)
                }
                MonoEditor(text: .constant(hits), placeholder: "Matches appear here…", editable: false, minHeight: 130)
            }.glassCard()

        case .textStats:
            let s = computeTextStats(input)
            VStack(alignment: .leading, spacing: 14) {
                MonoEditor(text: $input, placeholder: "Type or paste text to inspect…", minHeight: 160)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 115), spacing: 10)], spacing: 10) {
                    StatPill(label: "Words", value: "\(s.words)", tint: ToolCategory.text.color)
                    StatPill(label: "Chars", value: "\(s.characters)", tint: .blue)
                    StatPill(label: "No Spaces", value: "\(s.charactersNoSpaces)", tint: .indigo)
                    StatPill(label: "Lines", value: "\(s.lines)", tint: .purple)
                    StatPill(label: "Sentences", value: "\(s.sentences)", tint: .orange)
                    StatPill(label: "Paragraphs", value: "\(s.paragraphs)", tint: .teal)
                    StatPill(label: "UTF-8 Bytes", value: "\(s.utf8Bytes)", tint: .secondary)
                    StatPill(label: "Read Time", value: "\(s.readingMinutes) min", tint: .green)
                    StatPill(label: "Invisible", value: "\(s.invisibleCount)", tint: s.invisibleCount > 0 ? .red : .secondary)
                }
            }.glassCard()

        case .textRegexReplace:
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    TextField("Find pattern", text: $findPattern).textFieldStyle(.roundedBorder)
                    TextField("Replace with", text: $replaceWith).textFieldStyle(.roundedBorder)
                    Toggle("Regex", isOn: $useRegex)
                }
                MonoEditor(text: $input, minHeight: 120)
                let replaced = findPattern.isEmpty ? input : input.replacingOccurrences(
                    of: findPattern, with: replaceWith, options: useRegex ? .regularExpression : []
                )
                HStack { Spacer(); CopyActionButton(text: replaced) }
                MonoEditor(text: .constant(replaced), editable: false, minHeight: 120)
            }.glassCard()

        case .textMarkdown:
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading) {
                    Text("Markdown").font(.caption.bold()).foregroundStyle(.secondary)
                    MonoEditor(text: $input, minHeight: 260)
                }
                VStack(alignment: .leading) {
                    Text("Preview").font(.caption.bold()).foregroundStyle(.secondary)
                    ScrollView {
                        Text((try? AttributedString(markdown: input)) ?? AttributedString(input))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                            .padding(12)
                    }
                    .frame(minHeight: 260)
                    .glassCard(radius: 12, padded: false)
                }
            }

        case .textLorem:
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Stepper("Paragraphs: \(loremCount)", value: $loremCount, in: 1...15)
                    Spacer()
                    let text = generateLoremIpsum(paragraphs: loremCount)
                    CopyActionButton(text: text)
                }
                MonoEditor(text: .constant(generateLoremIpsum(paragraphs: loremCount)), editable: false, minHeight: 220)
            }.glassCard()

        case .textRephrase:
            let prompts = rephrasePromptList(custom: RephrasePromptStore.load())
            VStack(alignment: .leading, spacing: 12) {
                MonoEditor(text: $input, placeholder: "Paste text to rewrite…", minHeight: 120)
                HStack {
                    Picker("Tone", selection: $selectedPromptID) {
                        ForEach(prompts) { p in Text(p.name).tag(p.id) }
                    }.frame(maxWidth: 260)
                    Button(rephraseBusy ? "Rewriting…" : "Rewrite") {
                        let instruction = prompts.first { $0.id == selectedPromptID }?.instruction ?? builtInRephrasePrompts[0].instruction
                        rephraseBusy = true; rephraseError = ""
                        Task {
                            do {
                                let res = try await requestAI(instruction: instruction, text: input)
                                await MainActor.run { output = res; rephraseBusy = false }
                            } catch {
                                await MainActor.run { rephraseError = error.localizedDescription; rephraseBusy = false }
                            }
                        }
                    }
                    .buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.text.color))
                    .disabled(rephraseBusy || input.isEmpty)
                    Spacer()
                    CopyActionButton(text: output)
                }
                if !rephraseError.isEmpty {
                    Text(rephraseError).font(.caption).foregroundStyle(.red)
                }
                MonoEditor(text: $output, placeholder: "Rewritten output appears here…", editable: false, minHeight: 130)
            }.glassCard()

        default: EmptyView()
        }
    }

    private func consumeIncoming() {
        if !incomingText.isEmpty {
            input = incomingText
            incomingText = ""
        }
    }
}
