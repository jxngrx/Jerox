import SwiftUI

/// Image 2-inspired System Analytics dashboard: Resources rings (CPU/RAM), Connectivity, and Storage ring.
struct NotchSystemAnalyticsView: View {
    @Bindable var state: NotchState

    private var ramPercent: Double {
        min(100, max(0, (state.telemetry.memoryUsedGB / max(1, state.telemetry.memoryTotalGB)) * 100.0))
    }

    private var diskPercent: Double {
        min(100, max(0, (state.telemetry.diskUsedGB / max(1, state.telemetry.diskTotalGB)) * 100.0))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 7) {
                Image(systemName: "chart.bar.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color(red: 0.24, green: 0.56, blue: 1.0))
                Text("System Analytics")
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundStyle(.white)
                Spacer()
            }

            HStack(alignment: .top, spacing: 18) {
                // 1. Resources (CPU + RAM rings)
                VStack(alignment: .leading, spacing: 8) {
                    sectionHeader("cpu", "RESOURCES", Color(red: 0.28, green: 0.56, blue: 1.0))
                    HStack(spacing: 14) {
                        gaugeRing(
                            value: state.telemetry.cpuPercent,
                            label: "CPU",
                            icon: "cpu",
                            tint: Color(red: 0.28, green: 0.86, blue: 0.44)
                        )
                        gaugeRing(
                            value: ramPercent,
                            label: "RAM",
                            icon: "memorychip",
                            tint: Color(red: 0.98, green: 0.34, blue: 0.28)
                        )
                    }
                }

                Spacer(minLength: 6)

                // 2. Connectivity (Wi-Fi/Ethernet + Battery)
                VStack(alignment: .leading, spacing: 8) {
                    sectionHeader("wifi", "CONNECTIVITY", .cyan)
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 9) {
                            Image(systemName: state.telemetry.netConnected ? (state.telemetry.netName == "Wi-Fi" ? "wifi" : "network") : "wifi.slash")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(state.telemetry.netConnected ? .green : .orange)
                                .frame(width: 28, height: 28)
                                .background((state.telemetry.netConnected ? Color.green : Color.orange).opacity(0.16), in: Circle())
                            VStack(alignment: .leading, spacing: 1) {
                                Text(state.telemetry.netName)
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(.white)
                                Text(formatSpeed(state.telemetry.netSpeedKBs))
                                    .font(.system(size: 10, design: .rounded).monospacedDigit())
                                    .foregroundStyle(.white.opacity(0.55))
                            }
                        }

                        HStack(spacing: 9) {
                            Image(systemName: state.battery.isPluggedIn ? "battery.100.bolt" : "battery.75")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.cyan)
                                .frame(width: 28, height: 28)
                                .background(Color.cyan.opacity(0.16), in: Circle())
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Battery")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(.white)
                                Text(state.battery.isPluggedIn ? "Charging" : "Not Charging")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.white.opacity(0.55))
                            }
                            Spacer(minLength: 8)
                            Text("\(state.battery.percent)%")
                                .font(.system(size: 11.5, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(.cyan)
                        }
                    }
                }
                .frame(minWidth: 180)

                Spacer(minLength: 6)

                // 3. Storage ring
                VStack(alignment: .leading, spacing: 8) {
                    sectionHeader("internaldrive", "STORAGE", .orange)
                    VStack(spacing: 4) {
                        gaugeRing(
                            value: diskPercent,
                            label: "Disk",
                            icon: "internaldrive",
                            tint: .orange
                        )
                        Text(String(format: "%.1f GB free", state.telemetry.diskFreeGB))
                            .font(.system(size: 9.5, weight: .medium, design: .rounded).monospacedDigit())
                            .foregroundStyle(.white.opacity(0.52))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }

    private func sectionHeader(_ symbol: String, _ title: String, _ color: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 9.5, weight: .semibold)).foregroundStyle(color)
            Text(title).font(.system(size: 9.5, weight: .bold, design: .monospaced)).tracking(1.0).foregroundStyle(.white.opacity(0.60))
        }
    }

    private func gaugeRing(value: Double, label: String, icon: String, tint: Color) -> some View {
        let frac = min(1, max(0, value / 100.0))
        return VStack(spacing: 4) {
            ZStack {
                Circle().stroke(tint.opacity(0.18), lineWidth: 3.6)
                Circle()
                    .trim(from: 0, to: max(0.03, frac))
                    .stroke(tint, style: StrokeStyle(lineWidth: 3.6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 1) {
                    Image(systemName: icon)
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(tint)
                    Text("\(Int(value.rounded()))%")
                        .font(.system(size: 11.5, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white)
                }
            }
            .frame(width: 50, height: 50)
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.68))
        }
    }

    private func formatSpeed(_ kbps: Double) -> String {
        if kbps >= 1024 { return String(format: "%.2f MB/s", kbps / 1024.0) }
        return String(format: "%.2f KB/s", max(0, kbps))
    }
}
