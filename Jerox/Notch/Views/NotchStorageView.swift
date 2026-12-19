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
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white.opacity(0.65))
                        .frame(width: 22, height: 22)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)

                Text(String(format: "%.1f GB", usedGB))
                    .font(.system(size: 18, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
                Spacer()
                Text(String(format: "of %.0f GB", totalGB))
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.55))
                Button { loadStats() } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.65))
                        .frame(width: 24, height: 24)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
            }

            // Dot-matrix storage bar
            VStack(alignment: .leading, spacing: 6) {
                Text(String(format: "%.1f GB available", freeGB))
                    .font(.system(size: 10.5, weight: .medium))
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
                actionCard("Caches", "Open ~/Library/Caches", "sparkles", .cyan) {
                    NSWorkspace.shared.open(URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Caches"))
                }
                actionCard("Large Files", "Open Downloads", "doc.text.magnifyingglass", .blue) {
                    if let dl = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first {
                        NSWorkspace.shared.open(dl)
                    }
                }
                actionCard("File Studio", "Duplicates & archives", "folder.badge.gearshape", .orange) {
                    AppDelegate.shared?.studioState.category = .files
                    AppDelegate.shared?.openStudio()
                }
            }
        }
        .onAppear(perform: loadStats)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }

    private func dotColor(index: Int, filled: Int) -> Color {
        guard index < filled else { return Color.white.opacity(0.10) }
        let ratio = Double(index) / Double(max(1, filled))
        if ratio < 0.25 { return Color(red: 0.20, green: 0.62, blue: 0.98) }
        if ratio < 0.58 { return Color(red: 0.98, green: 0.36, blue: 0.44) }
        if ratio < 0.82 { return Color(red: 0.72, green: 0.38, blue: 0.98) }
        return Color(red: 0.96, green: 0.72, blue: 0.22)
    }

    private func actionCard(_ title: String, _ sub: String, _ symbol: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Image(systemName: symbol).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(color)
                    Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white)
                }
                Text(sub).font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.48)).lineLimit(1)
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
