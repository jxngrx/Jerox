import AppKit
import CoreAudio
import CoreGraphics
import Foundation

/// Intercepts hardware Volume, Mute, and Brightness media keys via CGEventTap
/// so macOS never shows its native HUD overlay — Jerox handles the step and displays the Notch HUD.
final class NotchMediaKeyInterceptor {
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var trackedVolume: Double?
    private var trackedDeviceID: AudioDeviceID = 0
    private var lastKeyAt: Date = .distantPast

    var onVolumeChanged: ((NotchHUDInfo) -> Void)?
    var onBrightnessChanged: ((NotchHUDInfo) -> Void)?

    private static let keySoundUp = 0
    private static let keySoundDown = 1
    private static let keyBrightnessUp = 2
    private static let keyBrightnessDown = 3
    private static let keyMute = 7

    var isActive: Bool { eventTap != nil }

    func start() {
        guard eventTap == nil else { return }
        let mask: CGEventMask = 1 << 14 // NX_SYSDEFINED
        let userInfo = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, refcon -> Unmanaged<CGEvent>? in
                guard let refcon else { return Unmanaged.passUnretained(event) }
                let interceptor = Unmanaged<NotchMediaKeyInterceptor>.fromOpaque(refcon).takeUnretainedValue()
                if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                    if let tap = interceptor.eventTap {
                        CGEvent.tapEnable(tap: tap, enable: true)
                    }
                    return Unmanaged.passUnretained(event)
                }
                return interceptor.handle(event: event)
            },
            userInfo: userInfo
        ) else {
            return
        }
        eventTap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    func stop() {
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            runLoopSource = nil
        }
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            eventTap = nil
        }
    }

    private func handle(event: CGEvent) -> Unmanaged<CGEvent>? {
        guard let nsEvent = NSEvent(cgEvent: event),
              nsEvent.subtype.rawValue == 8 else {
            return Unmanaged.passUnretained(event)
        }
        let data1 = nsEvent.data1
        let keyCode = Int((data1 & 0xFFFF_0000) >> 16)
        let keyFlags = data1 & 0x0000_FFFF
        let keyState = (keyFlags & 0xFF00) >> 8
        let isKeyDown = (keyState == 0x0A)
        let isKeyUp = (keyState == 0x0B)
        guard isKeyDown || isKeyUp else {
            return Unmanaged.passUnretained(event)
        }

        let fineStep = nsEvent.modifierFlags.contains([.option, .shift])
        let step = fineStep ? (1.0 / 64.0) : (1.0 / 16.0)

        switch keyCode {
        case Self.keySoundUp:
            if isKeyDown { adjustVolume(delta: step) }
            return nil
        case Self.keySoundDown:
            if isKeyDown { adjustVolume(delta: -step) }
            return nil
        case Self.keyMute:
            if isKeyDown { toggleMute() }
            return nil
        case Self.keyBrightnessUp where SystemBrightnessControl.isSliderAvailable && NotchPreferences.brightnessHUDEnabled:
            if isKeyDown { adjustBrightness(delta: step) }
            return nil
        case Self.keyBrightnessDown where SystemBrightnessControl.isSliderAvailable && NotchPreferences.brightnessHUDEnabled:
            if isKeyDown { adjustBrightness(delta: -step) }
            return nil
        default:
            return Unmanaged.passUnretained(event)
        }
    }

    private func adjustVolume(delta: Double) {
        let deviceID = SystemAudioControl.defaultOutputDeviceID()
        let now = Date()
        let base: Double
        if deviceID == trackedDeviceID, let trackedVolume, now.timeIntervalSince(lastKeyAt) < 0.8 {
            base = trackedVolume
        } else {
            base = SystemAudioControl.isMuted() ? 0 : SystemAudioControl.getVolume()
        }
        let next = max(0, min(1, base + delta))
        trackedDeviceID = deviceID
        trackedVolume = next
        lastKeyAt = now
        SystemAudioControl.setVolume(next)
        if next <= 0.005 { SystemAudioControl.setMuted(true) }
        let info = NotchHUDInfo(symbol: volumeSymbol(next), value: next, label: "Volume")
        DispatchQueue.main.async { [weak self] in self?.onVolumeChanged?(info) }
    }

    private func toggleMute() {
        let muted = SystemAudioControl.toggleMute()
        let val = muted ? 0 : SystemAudioControl.getVolume()
        trackedDeviceID = SystemAudioControl.defaultOutputDeviceID()
        trackedVolume = val
        lastKeyAt = Date()
        let info = NotchHUDInfo(symbol: muted ? "speaker.slash.fill" : volumeSymbol(val), value: val, label: muted ? "Muted" : "Volume")
        DispatchQueue.main.async { [weak self] in self?.onVolumeChanged?(info) }
    }

    private func adjustBrightness(delta: Double) {
        let next = max(0, min(1, SystemBrightnessControl.getBrightness() + delta))
        SystemBrightnessControl.setBrightness(next)
        let symbol = next < 0.35 ? "sun.min.fill" : "sun.max.fill"
        let info = NotchHUDInfo(symbol: symbol, value: next, label: "Brightness")
        DispatchQueue.main.async { [weak self] in self?.onBrightnessChanged?(info) }
    }

    private func volumeSymbol(_ vol: Double) -> String {
        if vol <= 0.01 { return "speaker.slash.fill" }
        if vol < 0.35 { return "speaker.wave.1.fill" }
        if vol < 0.7 { return "speaker.wave.2.fill" }
        return "speaker.wave.3.fill"
    }
}
