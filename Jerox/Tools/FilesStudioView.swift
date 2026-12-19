import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct FilesStudioView: View {
    @Binding var selectedTool: ToolID
    @Binding var incomingURLs: [URL]
    var model: AppModel

    @State private var folderURL: URL?
    @State private var files: [URL] = []
    @State private var renameRule = RenameRule()
    @State private var treeOutput = ""
    @State private var treeDepth = 3
    @State private var diskEntries: [DiskEntry] = []
    @State private var dupGroups: [DuplicateGroup] = []
    @State private var checksumURL: URL?
    @State private var checksumBundle: HashBundle?
    @State private var expectedHash = ""
    @State private var ports: [PortEntry] = []
    @State private var awakeService = KeepAwakeService.shared
    @State private var busy = false
    @State private var statusMessage = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ToolHeader(
                    title: "Files & System Studio",
                    subtitle: "ZIP archives, bulk renamer, duplicate finder, checksums, tree, disk, keep awake & ports.",
                    symbol: ToolCategory.files.symbol,
                    color: ToolCategory.files.color
                )

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(ToolCatalog.tools(in: .files)) { tool in
                            Button {
                                selectedTool = tool.id
                                statusMessage = ""
                                if tool.id == .devPorts { ports = listListeningPorts() }
                            } label: {
                                Label(tool.title, systemImage: tool.symbol)
                                    .font(.system(size: 12, weight: .medium))
                                    .padding(.horizontal, 11).padding(.vertical, 6)
                                    .foregroundStyle(selectedTool == tool.id ? .white : .primary)
                                    .background(selectedTool == tool.id ? ToolCategory.files.color : Color.primary.opacity(0.06), in: Capsule())
                            }.buttonStyle(.plain)
                        }
                    }
                }

                toolBody

                if busy { HStack { ProgressView().controlSize(.small); Text("Scanning…").font(.caption).foregroundStyle(.secondary) } }
                if !statusMessage.isEmpty {
                    HStack { Image(systemName: "info.circle.fill").foregroundStyle(JeroxInk.accent); Text(statusMessage).font(.caption); Spacer() }
                        .padding(12).glassCard(radius: 12, padded: false)
                }
            }
            .padding(24)
        }
        .onAppear { consumeIncoming(); if selectedTool == .devPorts { ports = listListeningPorts() } }
        .onChange(of: incomingURLs) { _, _ in consumeIncoming() }
    }

    @ViewBuilder
    private var toolBody: some View {
        switch selectedTool {
        case .fileArchive:
            VStack(alignment: .leading, spacing: 12) {
                StudioDropZone(title: "Drop files or a .zip archive", subtitle: "Creates clean macOS archives via ditto or extracts ZIP files.", symbol: "archivebox.fill", accent: ToolCategory.files.color) { urls in
                    files = urls
                }
                HStack {
                    Button("Create ZIP…") {
                        let p = NSSavePanel(); p.allowedContentTypes = [.zip]; p.nameFieldStringValue = "archive.zip"
                        guard p.runModal() == .OK, let dest = p.url else { return }
                        switch createZipArchive(sources: files, destination: dest) {
                        case .success: statusMessage = "Created \(dest.lastPathComponent)."
                        case .failure(let e): statusMessage = e.message
                        }
                    }.buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.files.color)).disabled(files.isEmpty)
                    Button("Extract ZIP…") {
                        guard let zip = files.first, let dest = chooseFolderPanel(prompt: "Extract Here") else { return }
                        switch extractZipArchive(source: zip, destination: dest) {
                        case .success: statusMessage = "Extracted to \(dest.lastPathComponent)/"
                        case .failure(let e): statusMessage = e.message
                        }
                    }.buttonStyle(.bordered).disabled(files.first?.pathExtension.lowercased() != "zip")
                }
            }

        case .fileBulkRename:
            let previews = previewRename(names: files.map(\.lastPathComponent), rule: renameRule)
            VStack(alignment: .leading, spacing: 12) {
                StudioDropZone(title: "Drop files to batch rename", subtitle: "Live preview before anything on disk changes.", symbol: "pencil.and.list.clipboard", accent: ToolCategory.files.color) { urls in
                    files = urls
                }
                HStack(spacing: 8) {
                    TextField("Find", text: $renameRule.find).textFieldStyle(.roundedBorder)
                    TextField("Replace", text: $renameRule.replace).textFieldStyle(.roundedBorder)
                    Toggle("Regex", isOn: $renameRule.useRegex)
                }
                HStack(spacing: 8) {
                    TextField("Prefix", text: $renameRule.prefix).textFieldStyle(.roundedBorder)
                    TextField("Suffix", text: $renameRule.suffix).textFieldStyle(.roundedBorder)
                    Picker("Case", selection: $renameRule.caseMode) {
                        ForEach(RenameCase.allCases) { c in Text(c.rawValue).tag(c) }
                    }.frame(width: 140)
                    Toggle("Number", isOn: $renameRule.addNumber)
                }
                if !previews.isEmpty {
                    ForEach(Array(previews.enumerated()), id: \.offset) { _, p in
                        HStack {
                            Text(p.old).foregroundStyle(.secondary).lineLimit(1)
                            Image(systemName: "arrow.right").font(.caption).foregroundStyle(.tertiary)
                            Text(p.new).fontWeight(.medium).lineLimit(1)
                            Spacer()
                        }.font(.system(size: 12, design: .monospaced))
                    }
                    Button("Apply Rename (\(files.count) files)") {
                        var count = 0
                        for (url, pair) in zip(files, previews) where pair.old != pair.new {
                            let dest = url.deletingLastPathComponent().appendingPathComponent(pair.new)
                            if (try? FileManager.default.moveItem(at: url, to: dest)) != nil { count += 1 }
                        }
                        statusMessage = "Renamed \(count) file(s)."
                        files.removeAll()
                    }.buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.files.color))
                }
            }.glassCard()

        case .fileDuplicates:
            VStack(alignment: .leading, spacing: 12) {
                Button("Choose Folder to Scan for Duplicates…") {
                    guard let folder = chooseFolderPanel(prompt: "Scan Folder") else { return }
                    busy = true
                    DispatchQueue.global(qos: .userInitiated).async {
                        let found = findDuplicateFiles(in: folder)
                        DispatchQueue.main.async {
                            busy = false
                            dupGroups = found
                            statusMessage = found.isEmpty ? "No duplicates found." : "Found \(found.count) duplicate group(s)."
                        }
                    }
                }.buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.files.color))
                ForEach(dupGroups) { g in
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(formatBytes(g.size)) × \(g.urls.count) copies").font(.caption.bold()).foregroundStyle(.orange)
                        ForEach(g.urls, id: \.path) { u in
                            HStack {
                                Text(u.path).font(.system(size: 11, design: .monospaced)).lineLimit(1).truncationMode(.middle)
                                Spacer()
                                Button("Reveal") { NSWorkspace.shared.activateFileViewerSelecting([u]) }.buttonStyle(.bordered).controlSize(.mini)
                                Button("Trash") { try? FileManager.default.trashItem(at: u, resultingItemURL: nil) }.buttonStyle(.bordered).controlSize(.mini).tint(.red)
                            }
                        }
                    }.glassCard(radius: 12)
                }
            }

        case .fileChecksum:
            VStack(alignment: .leading, spacing: 12) {
                StudioDropZone(title: checksumURL?.lastPathComponent ?? "Drop any file to verify checksums", subtitle: "Computes MD5, SHA-1, SHA-256 & SHA-512 locally.", symbol: "checkmark.shield.fill", accent: ToolCategory.files.color) { urls in
                    guard let first = urls.first else { return }
                    checksumURL = first
                    busy = true
                    DispatchQueue.global(qos: .userInitiated).async {
                        let data = (try? Data(contentsOf: first)) ?? Data()
                        let bundle = computeHashes(data: data)
                        DispatchQueue.main.async { busy = false; checksumBundle = bundle }
                    }
                }
                TextField("Paste expected hash to compare (optional)", text: $expectedHash).textFieldStyle(.roundedBorder)
                if let b = checksumBundle {
                    let cleanExp = expectedHash.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    if !cleanExp.isEmpty {
                        let match = [b.md5, b.sha1, b.sha256, b.sha512].contains(cleanExp)
                        Label(match ? "Checksum MATCHES" : "Mismatch — file does not match hash", systemImage: match ? "checkmark.seal.fill" : "xmark.octagon.fill")
                            .foregroundStyle(match ? .green : .red).font(.headline)
                    }
                    ForEach([("MD5", b.md5), ("SHA-1", b.sha1), ("SHA-256", b.sha256), ("SHA-512", b.sha512)], id: \.0) { lbl, v in
                        HStack {
                            Text(lbl).frame(width: 72, alignment: .leading).foregroundStyle(.secondary).font(.caption.bold())
                            Text(v).font(.system(size: 11.5, design: .monospaced)).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                            Spacer()
                            CopyActionButton(title: "Copy", text: v)
                        }
                    }
                }
            }.glassCard()

        case .fileTree:
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Button("Choose Folder…") {
                        guard let u = chooseFolderPanel(prompt: "Generate Tree") else { return }
                        folderURL = u
                        treeOutput = buildDirectoryTree(url: u, maxDepth: treeDepth)
                    }.buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.files.color))
                    Stepper("Depth: \(treeDepth)", value: $treeDepth, in: 1...6)
                        .onChange(of: treeDepth) { _, _ in if let u = folderURL { treeOutput = buildDirectoryTree(url: u, maxDepth: treeDepth) } }
                    Spacer()
                    CopyActionButton(text: treeOutput)
                }
                MonoEditor(text: $treeOutput, placeholder: "ASCII tree appears here…", editable: false, minHeight: 240)
            }.glassCard()

        case .fileDisk:
            VStack(alignment: .leading, spacing: 12) {
                Button("Analyze Folder Sizes…") {
                    guard let u = chooseFolderPanel(prompt: "Analyze Folder") else { return }
                    busy = true
                    DispatchQueue.global(qos: .userInitiated).async {
                        let list = analyzeFolderSizes(url: u)
                        DispatchQueue.main.async { busy = false; diskEntries = list }
                    }
                }.buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.files.color))
                let maxSz = max(1, diskEntries.first?.size ?? 1)
                ForEach(diskEntries.prefix(30)) { e in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Image(systemName: e.isDirectory ? "folder.fill" : "doc.fill").foregroundStyle(e.isDirectory ? .blue : .secondary)
                            Text(e.name).lineLimit(1)
                            Spacer()
                            Text(formatBytes(e.size)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                        GeometryReader { geo in
                            RoundedRectangle(cornerRadius: 3).fill(ToolCategory.files.color.opacity(0.65))
                                .frame(width: max(4, geo.size.width * CGFloat(e.size) / CGFloat(maxSz)), height: 5)
                        }.frame(height: 5)
                    }
                }
            }.glassCard()

        case .keepAwake:
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    CategoryBadge(symbol: "cup.and.saucer.fill", color: awakeService.isActive ? .green : .secondary, size: 40)
                    VStack(alignment: .leading) {
                        Text(awakeService.isActive ? "Mac is staying awake" : "Normal sleep behavior").font(.headline)
                        if let end = awakeService.endsAt {
                            Text("Until \(end.formatted(date: .omitted, time: .shortened))").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Button(awakeService.isActive ? "Turn Off" : "Stay Awake") { awakeService.toggle() }
                        .buttonStyle(PrimaryGlassButtonStyle(color: awakeService.isActive ? .red : .green))
                }
                HStack(spacing: 8) {
                    ForEach([15, 30, 60, 120, 240], id: \.self) { mins in
                        Button(mins >= 60 ? "\(mins / 60)h" : "\(mins)m") { awakeService.start(minutes: mins) }
                            .buttonStyle(.bordered)
                    }
                }
            }.glassCard()

        case .dropShelf:
            VStack(alignment: .leading, spacing: 12) {
                Text("Open the always-on-top Floating Drop Shelf to collect files or snippets while moving between apps and Spaces.").foregroundStyle(.secondary)
                Button("Toggle Floating Drop Shelf") { AppDelegate.shared?.toggleShelf() }
                    .buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.files.color))
            }.glassCard()

        case .clipboardStack:
            VStack(alignment: .leading, spacing: 10) {
                Text("Recent Clipboard Items (click to copy)").font(.headline)
                ForEach(Array(model.history.items.prefix(25).enumerated()), id: \.element.id) { idx, clip in
                    HStack {
                        Text("\(idx + 1).").font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 24)
                        Text(displayTitle(clip)).lineLimit(1)
                        Spacer()
                        Button("Copy") { AppDelegate.shared?.writeClipboard(clip, plain: false) }.buttonStyle(.bordered).controlSize(.mini)
                    }
                    Divider()
                }
            }.glassCard()

        case .devPorts:
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("\(ports.count) listening TCP port(s)").font(.headline)
                    Spacer()
                    Button("Refresh") { ports = listListeningPorts() }.buttonStyle(.bordered).controlSize(.small)
                }
                ForEach(ports) { p in
                    HStack {
                        Text(":\(p.port)").font(.system(size: 13, weight: .bold, design: .monospaced)).foregroundStyle(ToolCategory.files.color).frame(width: 72, alignment: .leading)
                        Text(p.command).font(.system(size: 12.5, weight: .medium))
                        Text("PID \(p.pid)").font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        CopyActionButton(title: "URL", text: "http://localhost:\(p.port)")
                    }
                    Divider()
                }
            }.glassCard()

        default: EmptyView()
        }
    }

    private func consumeIncoming() {
        if !incomingURLs.isEmpty {
            files = incomingURLs
            if let first = incomingURLs.first, selectedTool == .fileChecksum {
                checksumURL = first
                let data = (try? Data(contentsOf: first)) ?? Data()
                checksumBundle = computeHashes(data: data)
            }
            incomingURLs.removeAll()
        }
    }
}
