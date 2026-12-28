import SwiftUI

/// Shared look of the notch pages: four text sizes, one accent, one card, one empty state.
enum NotchStyle {
    static let caption: CGFloat = 10
    static let body: CGFloat = 11.5
    static let title: CGFloat = 13
    static let figure: CGFloat = 18

    /// Jerox blue (DESIGN.md): selection, live state and the main action. Filled buttons use the darker
    /// shade so white text stays legible.
    static let accent = Color(red: 0.039, green: 0.518, blue: 1.0)
    static let button = Color(red: 0.0, green: 0.408, blue: 0.839)

    static let primary = Color.white.opacity(0.94)
    static let secondary = Color.white.opacity(0.62)
}

extension View {
    func notchCard(selected: Bool = false) -> some View {
        background(Color.white.opacity(selected ? 0.09 : 0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(selected ? NotchStyle.accent.opacity(0.7) : Color.white.opacity(0.08), lineWidth: selected ? 1 : 0.6)
            )
    }

    func notchField() -> some View {
        textFieldStyle(.plain)
            .font(.system(size: NotchStyle.body))
            .foregroundStyle(NotchStyle.primary)
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

/// The one main action of a page.
struct NotchPrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: NotchStyle.body, weight: .semibold))
            .foregroundStyle(.white.opacity(isEnabled ? 1 : 0.45))
            .padding(.horizontal, 12)
            .frame(height: 26)
            .background(isEnabled ? NotchStyle.button : Color.white.opacity(0.10), in: Capsule())
            .opacity(configuration.isPressed ? 0.8 : 1)
            .contentShape(Capsule())
    }
}

/// Every other button that carries text.
struct NotchQuietButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: NotchStyle.body, weight: .medium))
            .foregroundStyle(.white.opacity(isEnabled ? 0.86 : 0.35))
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(Color.white.opacity(configuration.isPressed ? 0.16 : 0.08), in: Capsule())
            .contentShape(Capsule())
    }
}

/// Nothing to show, still loading, or something went wrong: what it is, and what to do about it.
struct NotchMessage: View {
    var symbol: String
    var title: String
    var detail = ""
    var loading = false

    var body: some View {
        VStack(spacing: 5) {
            if loading {
                ProgressView().controlSize(.small).padding(.bottom, 2)
            } else {
                Image(systemName: symbol)
                    .font(.system(size: NotchStyle.figure))
                    .foregroundStyle(.white.opacity(0.45))
                    .accessibilityHidden(true)
            }
            Text(title)
                .font(.system(size: NotchStyle.title, weight: .semibold))
                .foregroundStyle(NotchStyle.primary)
            if !detail.isEmpty {
                Text(detail)
                    .font(.system(size: NotchStyle.body))
                    .foregroundStyle(NotchStyle.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}
