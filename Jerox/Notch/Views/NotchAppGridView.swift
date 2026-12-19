import SwiftUI

/// Image 3 & 7-inspired 5x2 rounded-square Launcher Grid for instant navigation across all Notch views.
struct NotchAppGridView: View {
    var onSelectTab: (NotchTab) -> Void
    var onOpenMixer: () -> Void
    var onOpenStorage: () -> Void
    var onToggleMirror: () -> Void
    var onOpenPalette: () -> Void

    private struct Tile: Identifiable {
        let id: String
        let title: String
        let symbol: String
        let gradient: [Color]
        let action: () -> Void
    }

    private var tiles: [Tile] {
        [
            Tile(id: "media", title: "Now Playing", symbol: "music.note", gradient: [Color(red: 0.45, green: 0.38, blue: 0.96), Color(red: 0.24, green: 0.20, blue: 0.62)]) { onSelectTab(.home) },
            Tile(id: "cal", title: "Calendar", symbol: "calendar", gradient: [Color(red: 0.96, green: 0.42, blue: 0.38), Color(red: 0.72, green: 0.20, blue: 0.22)]) { onSelectTab(.calendar) },
            Tile(id: "nook", title: "Focus", symbol: "timer", gradient: [Color(red: 0.96, green: 0.64, blue: 0.22), Color(red: 0.68, green: 0.36, blue: 0.10)]) { onSelectTab(.nook) },
            Tile(id: "cam", title: "Camera", symbol: "camera.aperture", gradient: [Color(red: 0.22, green: 0.28, blue: 0.38), Color(red: 0.10, green: 0.13, blue: 0.20)], action: onToggleMirror),
            Tile(id: "clip", title: "Clipboard", symbol: "doc.on.clipboard.fill", gradient: [Color(red: 0.24, green: 0.74, blue: 0.86), Color(red: 0.12, green: 0.42, blue: 0.56)]) { onSelectTab(.clipboard) },
            Tile(id: "tray", title: "Files Tray", symbol: "tray.fill", gradient: [Color(red: 0.36, green: 0.84, blue: 0.62), Color(red: 0.14, green: 0.50, blue: 0.38)]) { onSelectTab(.shelf) },
            Tile(id: "ai", title: "Agents", symbol: "bubble.left.and.text.bubble.right.fill", gradient: [Color(red: 0.92, green: 0.50, blue: 0.32), Color(red: 0.56, green: 0.24, blue: 0.14)]) { onSelectTab(.ai) },
            Tile(id: "mixer", title: "Mixer", symbol: "slider.horizontal.3", gradient: [Color(red: 0.56, green: 0.58, blue: 0.66), Color(red: 0.26, green: 0.28, blue: 0.34)], action: onOpenMixer),
            Tile(id: "storage", title: "Storage", symbol: "internaldrive.fill", gradient: [Color(red: 0.38, green: 0.56, blue: 0.98), Color(red: 0.18, green: 0.30, blue: 0.66)], action: onOpenStorage),
            Tile(id: "palette", title: "Palette", symbol: "magnifyingglass", gradient: [Color(red: 0.64, green: 0.40, blue: 0.96), Color(red: 0.34, green: 0.18, blue: 0.62)], action: onOpenPalette)
        ]
    }

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 5), spacing: 10) {
            ForEach(tiles) { tile in
                Button {
                    NotchSharePicker.performHaptic()
                    tile.action()
                } label: {
                    VStack(spacing: 5) {
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .fill(LinearGradient(colors: tile.gradient, startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 48, height: 48)
                            .overlay(
                                RoundedRectangle(cornerRadius: 15, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.20), lineWidth: 0.7)
                            )
                            .overlay(
                                Image(systemName: tile.symbol)
                                    .font(.system(size: 19, weight: .semibold))
                                    .foregroundStyle(.white)
                            )
                            .shadow(color: tile.gradient[0].opacity(0.28), radius: 8, y: 4)

                        Text(tile.title)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.86))
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }
}
