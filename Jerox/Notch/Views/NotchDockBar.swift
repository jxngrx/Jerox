import SwiftUI

/// Detached floating pill dock hovering beneath the expanded Notch (Images 3, 4, 5).
struct NotchDockBar: View {
    @Bindable var state: NotchState
    var surfaceStyle: NotchSurfaceStyle
    var onSelectTab: (NotchTab) -> Void
    var onToggleControls: () -> Void

    var body: some View {
        HStack(spacing: 3) {
            ForEach(NotchTab.allCases) { tab in
                let isSelected = !state.showControlsOverlay && state.activeTab == tab
                Button {
                    onSelectTab(tab)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 10.5, weight: .semibold))
                        if isSelected {
                            Text(tab.rawValue)
                                .font(.system(size: 11, weight: .semibold))
                        }
                        if tab == .shelf && !state.shelfItems.isEmpty {
                            Text("\(state.shelfItems.count)")
                                .font(.system(size: 8.5, weight: .bold).monospacedDigit())
                                .foregroundStyle(.black)
                                .padding(.horizontal, 4)
                                .background(Color.white.opacity(0.92), in: Capsule())
                        }
                        if tab == .ai && state.aiSessions.contains(where: \.isActive) {
                            Circle()
                                .fill(Color.green)
                                .frame(width: 5, height: 5)
                        }
                    }
                    .foregroundStyle(isSelected ? .white : .white.opacity(0.54))
                    .padding(.horizontal, isSelected ? 11 : 8)
                    .padding(.vertical, 6)
                    .background(isSelected ? Color.white.opacity(0.14) : .clear, in: Capsule())
                }
                .buttonStyle(.plain)
                .help(tab.rawValue)
            }

            Rectangle()
                .fill(Color.white.opacity(0.12))
                .frame(width: 0.8, height: 14)
                .padding(.horizontal, 3)

            // Quick Sound & Display toggle right in the dock
            Button(action: onToggleControls) {
                Image(systemName: state.showControlsOverlay ? "slider.horizontal.3" : "speaker.wave.2.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(state.showControlsOverlay ? .black : .white.opacity(0.60))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(state.showControlsOverlay ? Color.white.opacity(0.92) : .clear, in: Capsule())
            }
            .buttonStyle(.plain)
            .help("Sound & Display")
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(dockBackground)
        .overlay(Capsule().strokeBorder(Color.white.opacity(surfaceStyle == .liquidGlass ? 0.24 : 0.12), lineWidth: 0.7))
        .shadow(color: .black.opacity(0.45), radius: 14, y: 6)
    }

    @ViewBuilder
    private var dockBackground: some View {
        if surfaceStyle == .liquidGlass {
            if #available(macOS 26.0, *) {
                Capsule()
                    .fill(Color.black.opacity(0.40))
                    .glassEffect(.regular, in: Capsule())
            } else {
                Capsule().fill(.ultraThinMaterial)
            }
        } else {
            Capsule().fill(Color.black.opacity(0.94))
        }
    }
}
