import AppKit
import SwiftUI

/// Image 11-inspired Sound & Display Mixer with full-width tactile bars and quick-jump buttons for active media apps.
struct NotchMixerView: View {
    @Bindable var state: NotchState
    var onBack: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: NotchStyle.body, weight: .bold))
                        .foregroundStyle(.white.opacity(0.65))
                        .frame(width: 24, height: 24)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)

                Button {
                    let muted = SystemAudioControl.toggleMute()
                    state.isMuted = muted
                    if !muted { state.volumeLevel = SystemAudioControl.getVolume() }
                    NotchSharePicker.performHaptic()
                } label: {
                    Image(systemName: state.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.system(size: NotchStyle.body, weight: .semibold))
                        .foregroundStyle(state.isMuted ? .red : .white)
                        .frame(width: 26, height: 26)
                        .background(Color.white.opacity(0.10), in: Circle())
                }
                .buttonStyle(.plain)

                Text("Sound & Display")
                    .font(.system(size: NotchStyle.body, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.86))

                Spacer()

                Button {
                    state.volumeLevel = SystemAudioControl.getVolume()
                    state.isMuted = SystemAudioControl.isMuted()
                    state.brightnessLevel = SystemBrightnessControl.getBrightness()
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: NotchStyle.body, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.65))
                        .frame(width: 26, height: 26)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
            }

            NotchLevelBar(
                icon: state.isMuted || state.volumeLevel <= 0.01 ? "speaker.slash.fill" : "speaker.wave.2.fill",
                label: "Output Volume",
                value: Binding(
                    get: { state.volumeLevel },
                    set: { val in
                        state.volumeLevel = val
                        state.isMuted = val <= 0.01
                        SystemAudioControl.setVolume(val)
                    }
                ),
                isDimmed: state.isMuted || state.volumeLevel <= 0.01,
                onIconTap: {
                    let muted = SystemAudioControl.toggleMute()
                    state.isMuted = muted
                    if !muted { state.volumeLevel = SystemAudioControl.getVolume() }
                }
            )

            if SystemBrightnessControl.isSliderAvailable {
                NotchLevelBar(
                    icon: state.brightnessLevel < 0.35 ? "sun.min.fill" : "sun.max.fill",
                    label: "Display Brightness",
                    value: Binding(
                        get: { state.brightnessLevel },
                        set: { val in
                            state.brightnessLevel = val
                            SystemBrightnessControl.setBrightness(val)
                        }
                    )
                )
            }

            // Active audio/media source quick-switch row
            let mediaApps = NSWorkspace.shared.runningApplications.filter { app in
                guard let id = app.bundleIdentifier else { return false }
                return ["com.apple.Music", "com.spotify.client", "com.google.Chrome", "company.thebrowser.Browser", "com.apple.Safari", "org.videolan.vlc"].contains(id)
            }
            if !mediaApps.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(mediaApps, id: \.processIdentifier) { app in
                            Button {
                                app.activate()
                            } label: {
                                HStack(spacing: 5) {
                                    if let icon = app.icon {
                                        Image(nsImage: icon).resizable().frame(width: 14, height: 14)
                                    }
                                    Text(app.localizedName ?? "App")
                                        .font(.system(size: NotchStyle.body, weight: .medium))
                                        .foregroundStyle(.white.opacity(0.84))
                                }
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(Color.white.opacity(0.07), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }
}
