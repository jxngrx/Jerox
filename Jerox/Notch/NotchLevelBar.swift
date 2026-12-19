import SwiftUI

/// Minimal, Control Center-inspired horizontal capsule scrubber for volume and brightness.
struct NotchLevelBar: View {
    let icon: String
    let label: String
    @Binding var value: Double
    var isDimmed: Bool = false
    var onIconTap: (() -> Void)? = nil

    @State private var isDragging = false
    @State private var isHovering = false

    private var clampedValue: Double {
        min(1, max(0, isDimmed ? 0 : value))
    }

    var body: some View {
        HStack(spacing: 10) {
            if let onIconTap {
                Button(action: onIconTap) {
                    iconView
                }
                .buttonStyle(.plain)
                .help(label)
            } else {
                iconView
            }

            GeometryReader { geo in
                let width = max(1, geo.size.width)
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(isHovering || isDragging ? 0.14 : 0.10))

                    Capsule()
                        .fill(
                            isDimmed
                                ? Color.white.opacity(0.22)
                                : Color.white.opacity(isDragging ? 0.96 : 0.86)
                        )
                        .frame(width: max(clampedValue > 0.005 ? 6 : 0, width * clampedValue))
                }
                .contentShape(Capsule())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { gesture in
                            isDragging = true
                            let next = min(1, max(0, gesture.location.x / width))
                            value = next
                        }
                        .onEnded { _ in
                            isDragging = false
                        }
                )
            }
            .frame(height: isDragging || isHovering ? 10 : 7)
            .animation(.easeOut(duration: 0.14), value: isDragging)
            .animation(.easeOut(duration: 0.14), value: isHovering)

            Text("\(Int((clampedValue * 100).rounded()))")
                .font(.system(size: 10.5, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(.white.opacity(isDimmed ? 0.35 : 0.65))
                .frame(width: 24, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            Color.white.opacity(isHovering || isDragging ? 0.08 : 0.05),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.white.opacity(isHovering ? 0.14 : 0.07), lineWidth: 0.6)
        )
        .onHover { hovering in
            isHovering = hovering
        }
    }

    private var iconView: some View {
        Image(systemName: icon)
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundStyle(.white.opacity(isDimmed ? 0.42 : 0.86))
            .frame(width: 18, height: 18)
            .contentShape(Rectangle())
    }
}
