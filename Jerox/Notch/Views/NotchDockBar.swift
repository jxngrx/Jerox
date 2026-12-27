import SwiftUI

/// Fluid floating pill dock matching the reference video:
/// translucent indigo/blue matchedGeometryEffect capsule gliding between tabs with 120Hz spring physics.
struct NotchDockBar: View {
    @Bindable var state: NotchState
    var surfaceStyle: NotchSurfaceStyle
    var onSelectTab: (NotchTab) -> Void
    var onToggleControls: () -> Void

    @Namespace private var activePillNS
    @State private var hoveredTab: NotchTab?

    private let activeTint = Color(red: 0.34, green: 0.44, blue: 1.0)
    private let glideSpring = Animation.spring(response: 0.34, dampingFraction: 0.78, blendDuration: 0.08)

    var body: some View {
        HStack(spacing: 2) {
            ForEach(NotchTab.allCases) { tab in
                let isSelected = !state.showControlsOverlay && state.activeTab == tab
                let isHovered = hoveredTab == tab
                Button {
                    withAnimation(glideSpring) {
                        onSelectTab(tab)
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 10.5, weight: isSelected ? .bold : .semibold))
                        if isSelected {
                            Text(tab.rawValue)
                                .font(.system(size: 11, weight: .semibold))
                                .transition(.opacity.combined(with: .scale(scale: 0.88, anchor: .leading)))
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
                    .foregroundStyle(isSelected ? activeTint : .white.opacity(isHovered ? 0.86 : 0.48))
                    .padding(.horizontal, isSelected ? 9.5 : 7)
                    .padding(.vertical, 6)
                    .background {
                        if isSelected {
                            Capsule()
                                .fill(activeTint.opacity(0.20))
                                .overlay(Capsule().strokeBorder(activeTint.opacity(0.42), lineWidth: 0.7))
                                .matchedGeometryEffect(id: "activeDockPill", in: activePillNS)
                        } else if isHovered {
                            Capsule().fill(Color.white.opacity(0.06))
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .onHover { over in
                    withAnimation(.easeOut(duration: 0.14)) {
                        hoveredTab = over ? tab : (hoveredTab == tab ? nil : hoveredTab)
                    }
                }
                .help(tab.rawValue)
            }

            Rectangle()
                .fill(Color.white.opacity(0.12))
                .frame(width: 0.8, height: 14)
                .padding(.horizontal, 3)

            // Quick Sound & Display toggle right in the dock
            Button {
                withAnimation(glideSpring) { onToggleControls() }
            } label: {
                Image(systemName: state.showControlsOverlay ? "slider.horizontal.3" : "speaker.wave.2.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(state.showControlsOverlay ? activeTint : .white.opacity(0.56))
                    .padding(.horizontal, 8.5)
                    .padding(.vertical, 6)
                    .background {
                        if state.showControlsOverlay {
                            Capsule()
                                .fill(activeTint.opacity(0.20))
                                .overlay(Capsule().strokeBorder(activeTint.opacity(0.42), lineWidth: 0.7))
                                .matchedGeometryEffect(id: "activeDockPill", in: activePillNS)
                        }
                    }
            }
            .buttonStyle(.plain)
            .help("Sound & Display")
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(dockBackground)
        .overlay(Capsule().strokeBorder(Color.white.opacity(surfaceStyle == .liquidGlass ? 0.22 : 0.10), lineWidth: 0.7))
        .fixedSize(horizontal: true, vertical: false)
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
            Capsule().fill(Color(red: 0.04, green: 0.045, blue: 0.065).opacity(0.95))
        }
    }
}
