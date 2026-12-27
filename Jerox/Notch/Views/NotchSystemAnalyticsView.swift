import SwiftUI

/// Processor use first, then memory, disk, network and battery. A dash means "not measured yet".
struct NotchSystemAnalyticsView: View {
    @Bindable var state: NotchState

    var body: some View {
        let t = state.telemetry
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                label("Processor", "cpu")
                Text(percent(t.cpu))
                    .font(.system(size: 34, weight: .semibold).monospacedDigit())
                    .foregroundStyle(NotchStyle.primary)
                Spacer(minLength: 0)
                bar(t.cpu)
            }
            .padding(12)
            .frame(width: 180)
            .frame(maxHeight: .infinity, alignment: .topLeading)
            .notchCard()

            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    tile("Memory", "memorychip", percent(t.memory),
                         t.memory == nil ? "" : String(format: "%.1f of %.0f GB used", t.memoryUsedGB, t.memoryTotalGB), t.memory)
                    tile("Disk", "internaldrive", percent(t.disk),
                         t.disk == nil ? "" : String(format: "%.0f GB free", t.diskFreeGB), t.disk)
                }
                HStack(spacing: 8) {
                    tile("Network", t.netSymbol, t.netName.isEmpty ? "—" : t.netName, t.netConnected ? speed(t.netSpeedKBs) : "", nil)
                    tile("Battery", state.battery.isPluggedIn ? "battery.100.bolt" : "battery.75",
                         state.battery.hasBattery ? "\(state.battery.percent)%" : "—",
                         state.battery.hasBattery ? state.battery.statusText : "No battery found",
                         state.battery.hasBattery ? Double(state.battery.percent) : nil, low: true)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func label(_ title: String, _ symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.system(size: NotchStyle.body, weight: .medium))
            .foregroundStyle(NotchStyle.secondary)
    }

    private func tile(_ title: String, _ symbol: String, _ value: String, _ detail: String, _ fill: Double?, low: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                label(title, symbol)
                Spacer(minLength: 6)
                Text(value)
                    .font(.system(size: NotchStyle.title, weight: .semibold).monospacedDigit())
                    .foregroundStyle(NotchStyle.primary)
            }
            Text(detail.isEmpty ? " " : detail)
                .font(.system(size: NotchStyle.caption).monospacedDigit())
                .foregroundStyle(NotchStyle.secondary)
                .lineLimit(1)
            Spacer(minLength: 0)
            if fill != nil { bar(fill, low: low) }
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .notchCard()
        .accessibilityElement(children: .combine)
    }

    /// Orange only when it needs attention: nearly full, or for the battery nearly empty.
    private func bar(_ value: Double?, low: Bool = false) -> some View {
        let v = min(100, max(0, value ?? 0))
        let warn = value != nil && (low ? v <= 20 : v >= 90)
        return Capsule()
            .fill(Color.white.opacity(0.12))
            .frame(height: 4)
            .overlay(alignment: .leading) {
                GeometryReader { geo in
                    Capsule().fill(warn ? Color.orange : NotchStyle.accent).frame(width: geo.size.width * v / 100)
                }
            }
            .accessibilityHidden(true)
    }

    private func percent(_ v: Double?) -> String { v.map { "\(Int($0.rounded()))%" } ?? "—" }

    private func speed(_ kbps: Double) -> String {
        kbps >= 1024 ? String(format: "%.1f MB/s", kbps / 1024) : String(format: "%.0f KB/s", max(0, kbps))
    }
}
