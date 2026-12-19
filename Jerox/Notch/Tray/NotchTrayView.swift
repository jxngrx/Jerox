import AppKit
import SwiftUI

/// Files Tray matching reference Image 6: Grid view shows all files at once;
/// List view switches to a Clipboard-sized vertically scrollable list.
struct NotchTrayView: View {
    @Bindable var state: NotchState
    var converter: NotchQuickConverter
    var onCollapse: () -> Void

    @State private var selectedFile: URL?
    @State private var hoveredAction: NotchQuickAction?

    var body: some View {
        switch state.conversionState {
        case .running(let fileName, let sourceURL, let progress):
            convertingView(fileName: fileName, sourceURL: sourceURL, progress: progress)
        case .completed(let outputURL, _):
            completedView(outputURL: outputURL)
        case .failed(let message):
            failedView(message: message)
        case .idle:
            if state.shelfItems.isEmpty {
                emptyDropZone
            } else {
                populatedTrayView
            }
        }
    }

    private var emptyDropZone: some View {
        VStack(spacing: 8) {
            Image(systemName: "tray.fill")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(state.isDropTargeted || state.isFileDragHovering ? Color.cyan : .white.opacity(0.88))
            Text("Files Tray")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.90))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(
                    state.isDropTargeted || state.isFileDragHovering ? Color.cyan.opacity(0.85) : Color.white.opacity(0.14),
                    style: StrokeStyle(lineWidth: 1.6, dash: [6, 6])
                )
        )
    }

    private var populatedTrayView: some View {
        let activeURL = selectedFile.flatMap { sel in state.shelfItems.contains(sel) ? sel : nil } ?? state.shelfItems.first

        return VStack(spacing: 10) {
            // Top bar: view toggle + Share all + Clear
            HStack(spacing: 8) {
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                        state.trayListMode.toggle()
                    }
                    NotchSharePicker.performHaptic()
                } label: {
                    Image(systemName: state.trayListMode ? "square.grid.2x2" : "list.bullet")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.82))
                        .frame(width: 26, height: 26)
                        .background(Color.white.opacity(0.10), in: Circle())
                }
                .buttonStyle(.plain)
                .help(state.trayListMode ? "Switch to Grid view" : "Switch to List view")

                if let url = activeURL, !state.trayListMode {
                    let actions = NotchQuickAction.actions(for: url).filter { $0 != .share }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(actions) { action in
                                Button {
                                    Task { @MainActor in
                                        converter.run(action, on: url, state: state)
                                    }
                                } label: {
                                    Text(action.rawValue)
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(.white.opacity(hoveredAction == action ? 1.0 : 0.84))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 5)
                                        .background(Color.white.opacity(hoveredAction == action ? 0.18 : 0.09), in: Capsule())
                                }
                                .buttonStyle(.plain)
                                .onHover { h in hoveredAction = h ? action : (hoveredAction == action ? nil : hoveredAction) }
                            }
                        }
                    }
                } else {
                    Spacer()
                }

                Button {
                    NotchSharePicker.show(for: state.shelfItems)
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 26, height: 26)
                        .background(Color(red: 0.44, green: 0.36, blue: 0.96), in: Circle())
                }
                .buttonStyle(.plain)
                .help("Share all files")

                Button {
                    state.shelfItems.removeAll()
                    selectedFile = nil
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.68))
                        .frame(width: 26, height: 26)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .help("Clear tray")
            }

            if state.trayListMode {
                // Scrollable List View (matches Clipboard width & height)
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 6) {
                        ForEach(state.shelfItems, id: \.path) { url in
                            let isSelected = url == activeURL
                            HStack(spacing: 10) {
                                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 26, height: 26)
                                    .onDrag { NSItemProvider(object: url as NSURL) }
                                VStack(alignment: .leading, spacing: 1.5) {
                                    Text(url.lastPathComponent)
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(.white.opacity(0.92))
                                        .lineLimit(1)
                                    Text(fileSubtitle(for: url))
                                        .font(.system(size: 9.5))
                                        .foregroundStyle(.white.opacity(0.42))
                                }
                                Spacer(minLength: 4)
                                Button { NotchSharePicker.revealInFinder(url) } label: {
                                    Image(systemName: "folder").font(.system(size: 10)).foregroundStyle(.white.opacity(0.6))
                                }.buttonStyle(.plain)
                                Button { NotchSharePicker.show(for: [url]) } label: {
                                    Image(systemName: "square.and.arrow.up").font(.system(size: 10)).foregroundStyle(.white.opacity(0.7))
                                }.buttonStyle(.plain)
                                Button {
                                    state.shelfItems.removeAll { $0 == url }
                                    if selectedFile == url { selectedFile = nil }
                                } label: {
                                    Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.4))
                                }.buttonStyle(.plain)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(Color.white.opacity(isSelected ? 0.11 : 0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(isSelected ? 0.18 : 0.07), lineWidth: 0.6))
                            .contentShape(Rectangle())
                            .onTapGesture { selectedFile = url }
                        }
                    }
                }
            } else {
                // Single-view Grid showing ALL parked files together (Image 6)
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 118), spacing: 10)], spacing: 10) {
                        ForEach(state.shelfItems, id: \.path) { url in
                            let isSelected = url == activeURL
                            ZStack(alignment: .topTrailing) {
                                VStack(spacing: 5) {
                                    Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                                        .resizable()
                                        .scaledToFit()
                                        .frame(width: 48, height: 48)
                                        .onDrag { NSItemProvider(object: url as NSURL) }
                                    Text(url.lastPathComponent)
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(.white.opacity(0.92))
                                        .lineLimit(1)
                                    Text(fileSubtitle(for: url))
                                        .font(.system(size: 9))
                                        .foregroundStyle(.white.opacity(0.48))
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 10)
                                .frame(maxWidth: .infinity)
                                .background(
                                    isSelected ? Color(red: 0.36, green: 0.40, blue: 0.96).opacity(0.32) : Color.white.opacity(0.06),
                                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .strokeBorder(isSelected ? Color(red: 0.46, green: 0.52, blue: 1.0).opacity(0.75) : Color.white.opacity(0.08), lineWidth: isSelected ? 1.2 : 0.6)
                                )
                                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .onTapGesture {
                                    selectedFile = url
                                    NotchSharePicker.performHaptic()
                                }

                                Button {
                                    state.shelfItems.removeAll { $0 == url }
                                    if selectedFile == url { selectedFile = nil }
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 12))
                                        .foregroundStyle(.white.opacity(0.65), Color.black.opacity(0.75))
                                }
                                .buttonStyle(.plain)
                                .offset(x: -4, y: 4)
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func convertingView(fileName: String, sourceURL: URL, progress: Double) -> some View {
        HStack(spacing: 16) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: sourceURL.path))
                .resizable()
                .scaledToFit()
                .frame(width: 52, height: 52)
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    Text(fileName).font(.system(size: 13.5, weight: .semibold)).lineLimit(1)
                    Spacer()
                    Text("\(Int((progress * 100).rounded()))%")
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.85))
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.14))
                        Capsule().fill(Color(red: 0.16, green: 0.50, blue: 0.98))
                            .frame(width: max(8, max(1, geo.size.width) * min(1, max(0.02, progress))))
                    }
                }.frame(height: 6)
            }
            Button {
                Task { @MainActor in converter.cancel(state: state) }
            } label: {
                Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 28, height: 28).background(Color(red: 0.92, green: 0.30, blue: 0.28), in: Circle())
            }.buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }

    private func completedView(outputURL: URL) -> some View {
        HStack(spacing: 16) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: outputURL.path))
                .resizable().scaledToFit().frame(width: 52, height: 52)
                .onDrag { NSItemProvider(object: outputURL as NSURL) }
            VStack(alignment: .leading, spacing: 3) {
                Text(outputURL.lastPathComponent).font(.system(size: 13.5, weight: .semibold)).lineLimit(1)
                Text("Saved to Downloads · Drag or share").font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.48))
            }
            Spacer()
            HStack(spacing: 8) {
                Button { NotchSharePicker.show(for: [outputURL]) } label: {
                    Image(systemName: "square.and.arrow.up").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.white)
                        .frame(width: 30, height: 30).background(Color(red: 0.45, green: 0.36, blue: 0.96), in: Circle())
                }.buttonStyle(.plain)
                Button { NotchSharePicker.revealInFinder(outputURL) } label: {
                    Image(systemName: "folder.fill").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.white)
                        .frame(width: 30, height: 30).background(Color(red: 0.14, green: 0.52, blue: 0.98), in: Circle())
                }.buttonStyle(.plain)
                Button { state.conversionState = .idle } label: {
                    Image(systemName: "checkmark").font(.system(size: 10.5, weight: .bold)).foregroundStyle(.white.opacity(0.75))
                        .frame(width: 28, height: 28).background(Color.white.opacity(0.10), in: Circle())
                }.buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }

    private func failedView(message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            Text(message).font(.system(size: 12, weight: .medium)).lineLimit(2)
            Spacer()
            Button("OK") { state.conversionState = .idle }
                .buttonStyle(.plain).font(.system(size: 11, weight: .semibold))
                .padding(.horizontal, 10).padding(.vertical, 4).background(Color.white.opacity(0.10), in: Capsule())
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }

    private func fileSubtitle(for url: URL) -> String {
        let ext = url.pathExtension.isEmpty ? "FILE" : url.pathExtension.uppercased()
        if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > 0 {
            return "\(ext) · \(ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file))"
        }
        return ext
    }
}
