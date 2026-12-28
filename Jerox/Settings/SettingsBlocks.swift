import SwiftUI

/// Large picture buttons to move between the parts of a page.
struct SectionBar<Item: Hashable>: View {
    @Binding var selection: Item
    var items: [(item: Item, title: String, symbol: String)]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(items, id: \.item) { entry in
                let on = entry.item == selection
                Button { selection = entry.item } label: {
                    VStack(spacing: 5) {
                        Image(systemName: entry.symbol).font(.system(size: 17, weight: .medium)).frame(height: 20)
                        Text(entry.title).font(.system(size: 12, weight: .medium))
                    }
                    .foregroundStyle(on ? AnyShapeStyle(.white) : AnyShapeStyle(JeroxInk.textSecondary))
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(on ? JeroxInk.accent : JeroxInk.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

/// The titled card and the rows that every settings page is built from.
protocol SettingsBlocks: View {}

extension SettingsBlocks {
    func group<Content: View>(_ title: String, hint: String? = nil, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 4)
            if let hint {
                Text(hint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }
            Color.clear.frame(height: 4)
            VStack(spacing: 0) { content() }
                .padding(.bottom, -1)
                .padding(.top, 2)
                .glassCard(radius: 12, padded: false)
        }
    }

    /// Label leading, control trailing: every settings row shares this grid.
    func row<Control: View>(_ title: String, @ViewBuilder control: () -> Control) -> some View {
        line {
            HStack(spacing: 12) {
                Text(title).frame(maxWidth: .infinity, alignment: .leading)
                control()
            }
        }
    }

    func switchToggle(_ isOn: Binding<Bool>) -> some View {
        Toggle("", isOn: isOn).labelsHidden().toggleStyle(.switch).controlSize(.mini)
    }

    func line<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .overlay(alignment: .bottom) {
                Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 1).padding(.horizontal, 14)
            }
    }
}
