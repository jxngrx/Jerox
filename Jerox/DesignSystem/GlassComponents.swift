import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - 2026 Liquid Glass Surfaces

extension View {
    /// Soft matte Black Graymatter card surface with specular metallic rim.
    @ViewBuilder
    func glassCard(radius: CGFloat = 16, padded: Bool = true) -> some View {
        let content = padded ? AnyView(self.padding(16)) : AnyView(self)
        content
            .background(
                LinearGradient(
                    colors: [
                        Color(red: 0.095, green: 0.104, blue: 0.136).opacity(0.90),
                        Color(red: 0.068, green: 0.075, blue: 0.098).opacity(0.94),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: radius, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.18), Color.white.opacity(0.05)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.85
                    )
            )
            .shadow(color: .black.opacity(0.32), radius: 12, y: 5)
    }

    /// Interactive glass pill for toolbar actions and chips.
    @ViewBuilder
    func glassPill(tint: Color? = nil) -> some View {
        if #available(macOS 26, *) {
            if let tint {
                self.glassEffect(.regular.tint(tint).interactive(), in: Capsule())
            } else {
                self.glassEffect(.regular.interactive(), in: Capsule())
            }
        } else {
            self
                .background((tint ?? Color.primary).opacity(tint == nil ? 0.08 : 0.16), in: Capsule())
                .overlay(Capsule().strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.8))
        }
    }
}

struct StudioAmbientBackground: View {
    var body: some View {
        ZStack {
            // Pure Black + Graymatter Obsidian base
            LinearGradient(
                colors: [
                    Color(red: 0.025, green: 0.028, blue: 0.038),
                    Color(red: 0.045, green: 0.050, blue: 0.068),
                    Color(red: 0.032, green: 0.036, blue: 0.048),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            // Vivid colorful nebula accents behind matte Graymatter glass
            RadialGradient(
                colors: [JeroxInk.accent.opacity(0.20), .clear],
                center: .topTrailing,
                startRadius: 20,
                endRadius: 540
            )
            RadialGradient(
                colors: [JeroxInk.violet.opacity(0.16), .clear],
                center: .bottomLeading,
                startRadius: 30,
                endRadius: 500
            )
            RadialGradient(
                colors: [JeroxInk.cyan.opacity(0.09), .clear],
                center: .topLeading,
                startRadius: 10,
                endRadius: 420
            )
            RadialGradient(
                colors: [JeroxInk.magenta.opacity(0.08), .clear],
                center: .bottomTrailing,
                startRadius: 20,
                endRadius: 440
            )
        }
        .ignoresSafeArea()
    }
}

struct CategoryBadge: View {
    var symbol: String
    var color: Color
    var size: CGFloat = 28

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [color.opacity(0.95), color.opacity(0.7)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.28), lineWidth: 0.7)
                )
            Image(systemName: symbol)
                .font(.system(size: size * 0.48, weight: .semibold))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .shadow(color: color.opacity(0.28), radius: 6, y: 2)
    }
}

struct ToolHeader: View {
    var title: String
    var subtitle: String
    var symbol: String
    var color: Color
    var trailing: AnyView? = nil

    var body: some View {
        HStack(spacing: 14) {
            CategoryBadge(symbol: symbol, color: color, size: 42)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 22, weight: .semibold, design: .default))
                    .tracking(-0.4)
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            if let trailing { trailing }
        }
    }
}

struct StudioDropZone: View {
    var title: String
    var subtitle: String
    var symbol: String = "arrow.down.doc.fill"
    var accent: Color = JeroxInk.accent
    var allowedTypes: [UTType] = [.item]
    var onDropURLs: ([URL]) -> Void
    @State private var isTargeted = false

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(accent.opacity(isTargeted ? 0.24 : 0.12))
                    .frame(width: 52, height: 52)
                Image(systemName: symbol)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(accent)
                    .scaleEffect(isTargeted ? 1.12 : 1.0)
            }
            Text(title)
                .font(.system(size: 14, weight: .semibold))
            Text(subtitle)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Choose Files…") {
                let panel = NSOpenPanel()
                panel.canChooseFiles = true
                panel.canChooseDirectories = allowedTypes.contains(.folder)
                panel.allowsMultipleSelection = true
                if !allowedTypes.contains(.item) && !allowedTypes.contains(.folder) {
                    panel.allowedContentTypes = allowedTypes
                }
                if panel.runModal() == .OK, !panel.urls.isEmpty {
                    onDropURLs(panel.urls)
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .padding(.horizontal, 16)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(accent.opacity(isTargeted ? 0.1 : 0.035))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(
                    isTargeted ? accent : Color.primary.opacity(0.14),
                    style: StrokeStyle(lineWidth: isTargeted ? 2 : 1.2, dash: [6, 5])
                )
        )
        .animation(.spring(response: 0.24, dampingFraction: 0.78), value: isTargeted)
        .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
            loadDroppedURLs(providers, onDone: onDropURLs)
            return true
        }
    }
}

func loadDroppedURLs(_ providers: [NSItemProvider], onDone: @escaping ([URL]) -> Void) {
    let group = DispatchGroup()
    let lock = NSLock()
    var urls: [URL] = []
    for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
        group.enter()
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            defer { group.leave() }
            if let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) {
                lock.lock(); urls.append(url); lock.unlock()
            } else if let url = item as? URL {
                lock.lock(); urls.append(url); lock.unlock()
            }
        }
    }
    group.notify(queue: .main) {
        if !urls.isEmpty { onDone(urls) }
    }
}

struct CopyActionButton: View {
    var title: String = "Copy"
    var text: String
    @State private var copied = false

    var body: some View {
        Button {
            AppDelegate.shared?.publish(text)
            copied = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) { copied = false }
        } label: {
            Label(copied ? "Copied" : title, systemImage: copied ? "checkmark" : "doc.on.doc")
                .font(.system(size: 12, weight: .medium))
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .tint(copied ? .green : JeroxInk.accent)
        .disabled(text.isEmpty)
    }
}

struct StatPill: View {
    var label: String
    var value: String
    var tint: Color = JeroxInk.accent

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label.uppercased())
                .font(.system(size: 9.5, weight: .semibold))
                .tracking(0.5)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 14, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(.primary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            LinearGradient(
                colors: [tint.opacity(0.20), tint.opacity(0.08)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
        )
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(tint.opacity(0.32), lineWidth: 0.8))
    }
}

struct MonoEditor: View {
    @Binding var text: String
    var placeholder: String = ""
    var editable: Bool = true
    var minHeight: CGFloat = 140

    var body: some View {
        ZStack(alignment: .topLeading) {
            if text.isEmpty && !placeholder.isEmpty {
                Text(placeholder)
                    .font(.system(size: 12.5, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .allowsHitTesting(false)
            }
            if editable {
                TextEditor(text: $text)
                    .font(.system(size: 12.5, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(6)
            } else {
                ScrollView {
                    Text(text)
                        .font(.system(size: 12.5, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .padding(10)
                }
            }
        }
        .frame(minHeight: minHeight)
        .background(JeroxInk.field.opacity(0.92), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 0.85))
    }
}

struct PrimaryGlassButtonStyle: ButtonStyle {
    var color: Color = JeroxInk.accent

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(
                LinearGradient(
                    colors: [color, color.opacity(0.84)],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.24), lineWidth: 0.7)
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .opacity(configuration.isPressed ? 0.9 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

func saveDataPanel(data: Data, defaultName: String, contentTypes: [UTType]) -> URL? {
    let panel = NSSavePanel()
    panel.nameFieldStringValue = defaultName
    panel.allowedContentTypes = contentTypes
    guard panel.runModal() == .OK, let url = panel.url else { return nil }
    do {
        try data.write(to: url, options: .atomic)
        return url
    } catch {
        AppDelegate.shared?.showToast("Save failed: \(error.localizedDescription)")
        return nil
    }
}

func chooseFolderPanel(prompt: String = "Choose Destination Folder") -> URL? {
    let panel = NSOpenPanel()
    panel.canChooseFiles = false
    panel.canChooseDirectories = true
    panel.canCreateDirectories = true
    panel.prompt = prompt
    guard panel.runModal() == .OK else { return nil }
    return panel.url
}

func formatBytes(_ bytes: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
}
