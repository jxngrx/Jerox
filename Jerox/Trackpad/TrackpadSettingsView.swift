import SwiftUI

/// Dedicated Settings tab with an interactive glowing MacBook Trackpad visual editor
/// matching the reference control-panel layout.
struct TrackpadSettingsView: View {
    @Bindable private var service = TrackpadTouchService.shared
    @State private var selectedZoneID: String = "top0"

    private let orange = Color(red: 0.98, green: 0.48, blue: 0.16)
    private let yellow = Color(red: 0.98, green: 0.78, blue: 0.22)
    private let teal = Color(red: 0.16, green: 0.86, blue: 0.78)
    private let green = Color(red: 0.22, green: 0.92, blue: 0.46)

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            // Controls bar
            VStack(spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Trackpad Control Panel")
                            .font(.system(size: 13.5, weight: .semibold))
                        Text("Hold the trigger key and touch any glowing edge or top slot.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle("", isOn: $service.config.enabled)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }

                Divider().opacity(0.25)

                HStack {
                    Text("Trigger key")
                        .font(.system(size: 12.5))
                    Spacer()
                    Picker("", selection: $service.config.triggerKey) {
                        ForEach(TrackpadTriggerKey.allCases) { key in
                            Text(key.rawValue).tag(key)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 150)
                }

                HStack {
                    Text("Edge zone width")
                        .font(.system(size: 12.5))
                    Spacer()
                    Slider(value: $service.config.edgeThickness, in: 0.10...0.26)
                        .frame(width: 140)
                    Text("\(Int((service.config.edgeThickness * 100).rounded()))%")
                        .font(.system(size: 11, design: .monospaced).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 34, alignment: .trailing)
                }

                HStack {
                    Text("Show live Notch HUD feedback")
                        .font(.system(size: 12.5))
                    Spacer()
                    Toggle("", isOn: $service.config.showLiveFeedback)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }
            }
            .padding(14)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.7))

            // Interactive Visual Trackpad Diagram
            trackpadDiagram
                .frame(maxWidth: .infinity)

            // Zone Inspector Editor
            zoneEditor

            HStack {
                HStack(spacing: 6) {
                    Circle()
                        .fill(service.isTriggerHeld ? green : (service.isFrameworkAvailable ? .orange : .red))
                        .frame(width: 7, height: 7)
                    Text(
                        !service.isFrameworkAvailable
                        ? "MultitouchSupport unavailable on this Mac"
                        : (service.isTriggerHeld ? "Trigger active (\(service.config.triggerKey.rawValue))" : "Hold \(service.config.triggerKey.rawValue) to test live")
                    )
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Reset to Defaults") {
                    service.resetToDefaults()
                    NotchSharePicker.performHaptic()
                }
                .controlSize(.small)
            }
        }
    }

    private var trackpadDiagram: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let pad: CGFloat = 10
            let topH: CGFloat = 48
            let edgeW: CGFloat = 46
            let bottomH: CGFloat = 42

            ZStack {
                // Dark aluminum MacBook trackpad body
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.05, green: 0.055, blue: 0.07), Color(red: 0.02, green: 0.024, blue: 0.032)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
                    )

                VStack(spacing: 8) {
                    // Top Strip (5 orange glowing zones)
                    HStack(spacing: 4) {
                        ForEach(service.config.topZones) { zone in
                            let selected = selectedZoneID == zone.id
                            let active = service.activeZoneID == zone.id
                            Button {
                                selectedZoneID = zone.id
                                NotchSharePicker.performHaptic()
                            } label: {
                                VStack(spacing: 3) {
                                    Image(systemName: zone.action.symbol)
                                        .font(.system(size: 12, weight: .semibold))
                                    Text(zone.label)
                                        .font(.system(size: 9, weight: .medium))
                                        .lineLimit(1)
                                }
                                .foregroundStyle(zone.isEnabled ? .white.opacity(0.92) : .white.opacity(0.32))
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .background(
                                    (selected || active ? orange.opacity(0.34) : orange.opacity(zone.isEnabled ? 0.14 : 0.04)),
                                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .strokeBorder(selected ? .white : orange.opacity(zone.isEnabled ? 0.55 : 0.18), lineWidth: selected ? 1.5 : 0.8)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .frame(height: topH)

                    HStack(spacing: 8) {
                        // Left edge vertical slider (yellow)
                        sliderZoneButton(
                            zone: service.config.leftZone,
                            tint: yellow,
                            width: edgeW,
                            isVertical: true
                        )

                        // Center area + active hint pill
                        VStack {
                            Spacer()
                            let selectedLabel = selectedZoneTitle
                            Text(selectedLabel)
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 6)
                                .background(selectedZoneTint.opacity(0.32), in: Capsule())
                                .overlay(Capsule().strokeBorder(selectedZoneTint.opacity(0.85), lineWidth: 1))
                                .shadow(color: selectedZoneTint.opacity(0.45), radius: 10)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                        // Right edge vertical slider (teal)
                        sliderZoneButton(
                            zone: service.config.rightZone,
                            tint: teal,
                            width: edgeW,
                            isVertical: true
                        )
                    }

                    // Bottom horizontal slider (green)
                    sliderZoneButton(
                        zone: service.config.bottomZone,
                        tint: green,
                        height: bottomH,
                        isVertical: false
                    )
                }
                .padding(pad)

                // Live finger dot preview from MultitouchSupport
                if let finger = service.liveFinger {
                    Circle()
                        .fill(Color.white.opacity(0.85))
                        .frame(width: 14, height: 14)
                        .shadow(color: green.opacity(0.8), radius: 8)
                        .position(
                            x: finger.x * w,
                            y: (1.0 - finger.y) * h
                        )
                        .allowsHitTesting(false)
                }
            }
        }
        .frame(height: 270)
    }

    private func sliderZoneButton(zone: TrackpadZone, tint: Color, width: CGFloat? = nil, height: CGFloat? = nil, isVertical: Bool) -> some View {
        let selected = selectedZoneID == zone.id
        let active = service.activeZoneID == zone.id
        return Button {
            selectedZoneID = zone.id
            NotchSharePicker.performHaptic()
        } label: {
            Group {
                if isVertical {
                    VStack {
                        Spacer()
                        Image(systemName: zone.action.symbol)
                            .font(.system(size: 13, weight: .semibold))
                            .padding(.bottom, 8)
                    }
                } else {
                    HStack {
                        Image(systemName: "backward.fill").font(.system(size: 11))
                        Spacer()
                        Text(zone.label)
                            .font(.system(size: 10.5, weight: .semibold))
                        Spacer()
                        Image(systemName: "forward.fill").font(.system(size: 11))
                    }
                    .padding(.horizontal, 14)
                }
            }
            .foregroundStyle(zone.isEnabled ? .white.opacity(0.92) : .white.opacity(0.32))
            .frame(maxWidth: width == nil ? .infinity : width, maxHeight: height == nil ? .infinity : height)
            .background(
                LinearGradient(
                    colors: [
                        tint.opacity(selected || active ? 0.42 : (zone.isEnabled ? 0.18 : 0.04)),
                        tint.opacity(selected || active ? 0.24 : (zone.isEnabled ? 0.08 : 0.02))
                    ],
                    startPoint: isVertical ? .bottom : .leading,
                    endPoint: isVertical ? .top : .trailing
                ),
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(selected ? .white : tint.opacity(zone.isEnabled ? 0.72 : 0.2), lineWidth: selected ? 1.6 : 0.9)
            )
            .shadow(color: tint.opacity(selected || active ? 0.42 : 0.14), radius: 10)
        }
        .buttonStyle(.plain)
    }

    private var selectedZoneTint: Color {
        if selectedZoneID == "left" { return yellow }
        if selectedZoneID == "right" { return teal }
        if selectedZoneID == "bottom" { return green }
        return orange
    }

    private var selectedZoneTitle: String {
        selectedZoneBinding.wrappedValue.label
    }

    private var isSelectedSlider: Bool {
        selectedZoneID == "left" || selectedZoneID == "right" || selectedZoneID == "bottom"
    }

    private var selectedZoneBinding: Binding<TrackpadZone> {
        if selectedZoneID == "left" {
            return $service.config.leftZone
        }
        if selectedZoneID == "right" {
            return $service.config.rightZone
        }
        if selectedZoneID == "bottom" {
            return $service.config.bottomZone
        }
        let idx = service.config.topZones.firstIndex(where: { $0.id == selectedZoneID }) ?? 0
        return $service.config.topZones[idx]
    }

    private var zoneEditor: some View {
        let zone = selectedZoneBinding
        let options = isSelectedSlider ? TrackpadAction.sliderActions : TrackpadAction.tapActions
        return HStack(spacing: 12) {
            Circle().fill(selectedZoneTint).frame(width: 9, height: 9)

            TextField("Label", text: zone.label)
                .textFieldStyle(.roundedBorder)
                .frame(width: 140)

            Picker("Action", selection: Binding(
                get: { zone.wrappedValue.action },
                set: { next in
                    zone.wrappedValue.action = next
                    zone.wrappedValue.label = next == .seekMedia ? "Move through a video" : next.displayName
                }
            )) {
                ForEach(options) { act in
                    Text(act.displayName).tag(act)
                }
            }
            .labelsHidden()
            .frame(width: 165)

            Spacer()

            Toggle("Enabled", isOn: zone.isEnabled)
                .toggleStyle(.switch)
                .controlSize(.small)
        }
        .padding(12)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.7))
    }
}
