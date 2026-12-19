import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// App Center tab: pin favorite macOS apps and launch them directly from the Notch.
struct NotchAppsView: View {
    @State private var pinnedPaths: [String] = NotchAppsView.loadPinned()

    private static let key = "notchPinnedAppsV1"

    static func loadPinned() -> [String] {
        if let saved = UserDefaults.standard.stringArray(forKey: key), !saved.isEmpty {
            return saved
        }
        let defaults = [
            "/Applications/Safari.app",
            "/System/Applications/Notes.app",
            "/System/Applications/Utilities/Terminal.app",
            "/Applications/Google Chrome.app",
            "/Applications/Visual Studio Code.app"
        ]
        return defaults.filter { FileManager.default.fileExists(atPath: $0) }
    }

    private func save() {
        UserDefaults.standard.set(pinnedPaths, forKey: Self.key)
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Pinned Apps")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.62))
                Spacer()
                Button {
                    pickAppToPin()
                } label: {
                    Label("Pin App", systemImage: "plus")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.white.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)
            }

            if pinnedPaths.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "plus.app")
                        .font(.system(size: 22))
                        .foregroundStyle(.white.opacity(0.35))
                    Text("Pin apps to launch straight from the Notch")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.5))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 5), spacing: 10) {
                        ForEach(pinnedPaths, id: \.self) { path in
                            let url = URL(fileURLWithPath: path)
                            let name = url.deletingPathExtension().lastPathComponent
                            ZStack(alignment: .topTrailing) {
                                Button {
                                    NSWorkspace.shared.open(url)
                                    NotchSharePicker.performHaptic()
                                } label: {
                                    VStack(spacing: 5) {
                                        Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                                            .resizable()
                                            .scaledToFit()
                                            .frame(width: 44, height: 44)
                                        Text(name)
                                            .font(.system(size: 10, weight: .medium))
                                            .foregroundStyle(.white.opacity(0.88))
                                            .lineLimit(1)
                                    }
                                    .padding(.vertical, 8)
                                    .padding(.horizontal, 4)
                                    .frame(maxWidth: .infinity)
                                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                                .buttonStyle(.plain)

                                Button {
                                    pinnedPaths.removeAll { $0 == path }
                                    save()
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 12))
                                        .foregroundStyle(.white.opacity(0.55), Color.black.opacity(0.75))
                                }
                                .buttonStyle(.plain)
                                .offset(x: 3, y: -3)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func pickAppToPin() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Pin"
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK {
            for url in panel.urls where !pinnedPaths.contains(url.path) {
                pinnedPaths.append(url.path)
            }
            save()
            NotchSharePicker.performHaptic()
        }
    }
}
