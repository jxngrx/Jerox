import AppKit
import SwiftUI

/// Image 12-inspired Disk Storage card with real macOS capacity stats, dot-matrix bar, and quick cleanup actions.
struct NotchStorageView: View {
    var onBack: () -> Void
    @State private var usedGB: Double = 0
    @State private var totalGB: Double = 1
    @State private var freeGB: Double = 0

    private var usedFraction: Double {
        min(1, max(0, usedGB / max(1, totalGB)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: NotchStyle.body, weight: .bold))
                        .foregroundStyle(.white.opacity(0.65))
                        .frame(width: 22, height: 22)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back")

                Text(String(format: "%.1f GB used", usedGB))
                    .font(.system(size: 18, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
                Spacer()
                Text(String(format: "of %.0f GB", totalGB))
                    .font(.system(size: NotchStyle.body, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.55))
                Button { loadStats() } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: NotchStyle.body, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.65))
                        .frame(width: 24, height: 24)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
            }

            // Dot-matrix storage bar
            VStack(alignment: .leading, spacing: 6) {
                Text(String(format: "%.1f GB free", freeGB))
                    .font(.system(size: NotchStyle.body, weight: .medium))
                    .foregroundStyle(.white.opacity(0.55))

                let cols = 42
                let filled = Int((usedFraction * Double(cols)).rounded())
                HStack(spacing: 3) {
                    ForEach(0..<cols, id: \.self) { i in
                        VStack(spacing: 3) {
                            ForEach(0..<3, id: \.self) { _ in
                                RoundedRectangle(cornerRadius: 1.5)
                                    .fill(dotColor(index: i, filled: filled))
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 5)
                            }
                        }
                    }
                }
            }
            .padding(10)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            // 3 quick action cards
            HStack(spacing: 8) {
                actionCard("Caches", "Open the folder", "folder") {
                    NSWorkspace.shared.open(URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Caches"))
                }
                actionCard("Downloads", "Open the folder", "arrow.down.circle") {
                    if let dl = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first {
                        NSWorkspace.shared.open(dl)
                    }
                }
                actionCard("Files", "Find duplicates in Studio", "doc.on.doc") {
                    AppDelegate.shared?.studioState.category = .files
                    AppDelegate.shared?.openStudio()
                }
            }
        }
        .onAppear(perform: loadStats)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }

    private func dotColor(index: Int, filled: Int) -> Color {
        index < filled ? NotchStyle.accent : Color.white.opacity(0.10)
    }

    private func actionCard(_ title: String, _ sub: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Image(systemName: symbol).font(.system(size: NotchStyle.body, weight: .semibold)).foregroundStyle(NotchStyle.secondary)
                    Text(title).font(.system(size: NotchStyle.body, weight: .semibold)).foregroundStyle(.white)
                }
                Text(sub).font(.system(size: NotchStyle.caption)).foregroundStyle(.white.opacity(0.48)).lineLimit(1)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6))
        }
        .buttonStyle(.plain)
    }

    private func loadStats() {
        let root = URL(fileURLWithPath: "/")
        guard let vals = try? root.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]) else { return }
        let total = Double(vals.volumeTotalCapacity ?? 0) / 1_000_000_000.0
        let free = Double(vals.volumeAvailableCapacityForImportantUsage ?? 0) / 1_000_000_000.0
        totalGB = max(1, total)
        freeGB = max(0, free)
        usedGB = max(0, total - free)
    }
}
