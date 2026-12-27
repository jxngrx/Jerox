import AppKit
import SwiftUI

struct ResourcesStudioView: View {
    @Binding var selectedTool: ToolID
    @State private var query = ""
    @State private var snippets = SnippetStore.load()
    @State private var newTitle = ""
    @State private var newTags = ""
    @State private var newBody = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ToolHeader(
                    title: "Resources",
                    subtitle: "Reference sheets and your saved snippets.",
                    symbol: ToolCategory.resources.symbol,
                    color: ToolCategory.resources.color
                )

                HStack(spacing: 8) {
                    ForEach(ToolCatalog.tools(in: .resources)) { tool in
                        Button { selectedTool = tool.id } label: {
                            Label(tool.title, systemImage: tool.symbol)
                                .font(.system(size: 12, weight: .medium))
                                .padding(.horizontal, 12).padding(.vertical, 6)
                                .foregroundStyle(selectedTool == tool.id ? .white : .primary)
                                .background(selectedTool == tool.id ? ToolCategory.resources.color : Color.primary.opacity(0.06), in: Capsule())
                        }.buttonStyle(.plain)
                    }
                    Spacer()
                    TextField("Search references…", text: $query).textFieldStyle(.roundedBorder).frame(width: 220)
                }

                if selectedTool == .savedSnippets {
                    snippetsSection
                } else {
                    cheatSheetsSection
                }
            }
            .padding(24)
        }
    }

    private var cheatSheetsSection: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 340), spacing: 14)], spacing: 14) {
            ForEach(BuiltInResources.sheets) { sheet in
                let items = query.isEmpty ? sheet.items : sheet.items.filter {
                    $0.key.localizedCaseInsensitiveContains(query) || $0.desc.localizedCaseInsensitiveContains(query) || sheet.title.localizedCaseInsensitiveContains(query)
                }
                if !items.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: sheet.symbol).foregroundStyle(ToolCategory.resources.color)
                            Text(sheet.title).font(.headline)
                        }
                        Divider()
                        ForEach(Array(items.enumerated()), id: \.offset) { _, row in
                            HStack(alignment: .top, spacing: 8) {
                                Text(row.key).font(.system(size: 11.5, weight: .semibold, design: .monospaced)).textSelection(.enabled)
                                Spacer(minLength: 6)
                                Text(row.desc).font(.system(size: 11.5)).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
                                Button {
                                    AppDelegate.shared?.publish(row.key)
                                } label: {
                                    Image(systemName: "doc.on.doc").font(.system(size: 10))
                                }.buttonStyle(.plain).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .glassCard()
                }
            }
        }
    }

    private var snippetsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Text("New snippet").font(.headline)
                HStack {
                    TextField("Title", text: $newTitle).textFieldStyle(.roundedBorder)
                    TextField("Tags (comma separated)", text: $newTags).textFieldStyle(.roundedBorder)
                }
                MonoEditor(text: $newBody, placeholder: "Use {{date}}, {{time}}, {{uuid}}, {{clipboard}}", minHeight: 80)
                Button("Save Snippet") {
                    guard !newTitle.trimmingCharacters(in: .whitespaces).isEmpty, !newBody.isEmpty else { return }
                    snippets.insert(SavedSnippet(id: UUID().uuidString, title: newTitle, body: newBody, tags: newTags), at: 0)
                    SnippetStore.save(snippets)
                    newTitle = ""; newTags = ""; newBody = ""
                }.buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.resources.color))
            }.glassCard()

            let filtered = query.isEmpty ? snippets : snippets.filter {
                $0.title.localizedCaseInsensitiveContains(query) || $0.body.localizedCaseInsensitiveContains(query) || $0.tags.localizedCaseInsensitiveContains(query)
            }
            ForEach(filtered) { s in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(s.title).font(.headline)
                        if !s.tags.isEmpty {
                            Text(s.tags).font(.caption2).padding(.horizontal, 6).padding(.vertical, 2)
                                .background(ToolCategory.resources.color.opacity(0.14), in: Capsule())
                        }
                        Spacer()
                        Button("Copy Expanded") {
                            let clip = NSPasteboard.general.string(forType: .string) ?? ""
                            AppDelegate.shared?.publish(SnippetStore.expand(s.body, clipboard: clip))
                        }.buttonStyle(.bordered).controlSize(.small)
                        Button {
                            snippets.removeAll { $0.id == s.id }
                            SnippetStore.save(snippets)
                        } label: { Image(systemName: "trash").foregroundStyle(.red) }.buttonStyle(.plain)
                    }
                    Text(s.body).font(.system(size: 12, design: .monospaced)).foregroundStyle(.secondary).lineLimit(3)
                }.glassCard()
            }
        }
    }
}

struct PackRoot: View {
    @Bindable var state: PackState
    var body: some View { ResourcesStudioView(selectedTool: $state.tool) }
}
