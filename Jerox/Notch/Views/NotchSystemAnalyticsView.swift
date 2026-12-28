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
                SparklineView(values: state.history.cpu, color: NotchStyle.accent).frame(height: 44)
            }
            .padding(12)
            .frame(width: 180)
            .frame(maxHeight: .infinity, alignment: .topLeading)
            .notchCard()

            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    tile("Memory", "memorychip", percent(t.memory),
                         t.memory == nil ? "" : String(format: "%.1f of %.0f GB used", t.memoryUsedGB, t.memoryTotalGB), t.memory, state.history.memory)
                    tile("Disk", "internaldrive", percent(t.disk),
                         t.disk == nil ? "" : String(format: "%.0f GB free", t.diskFreeGB), t.disk, state.history.disk)
                }
                HStack(spacing: 8) {
                    tile("Network", t.netSymbol, t.netName.isEmpty ? "—" : t.netName, t.netConnected ? speed(t.netSpeedKBs) : "", nil)
                    tile("Battery", state.battery.isPluggedIn ? "battery.100.bolt" : "battery.75",
                         state.battery.hasBattery ? "\(state.battery.percent)%" : "—",
                         state.battery.hasBattery ? state.battery.statusText : "No battery found",
                         state.battery.hasBattery ? Double(state.battery.percent) : nil, state.history.battery, low: true)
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

    private func tile(_ title: String, _ symbol: String, _ value: String, _ detail: String, _ fill: Double?, _ history: [Double] = [], low: Bool = false) -> some View {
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
            if let fill {
                // Orange only when it needs attention: nearly full, or for the battery nearly empty.
                SparklineView(values: history.isEmpty ? [fill] : history, color: (low ? fill <= 20 : fill >= 90) ? .orange : NotchStyle.accent)
                    .accessibilityHidden(true)
            } else {
                Spacer(minLength: 0)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .notchCard()
        .accessibilityElement(children: .combine)
    }

    private func percent(_ v: Double?) -> String { v.map { "\(Int($0.rounded()))%" } ?? "—" }

    private func speed(_ kbps: Double) -> String {
        kbps >= 1024 ? String(format: "%.1f MB/s", kbps / 1024) : String(format: "%.0f KB/s", max(0, kbps))
    }
}
