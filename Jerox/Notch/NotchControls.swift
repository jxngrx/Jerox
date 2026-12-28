import AppKit
import ApplicationServices
import AudioToolbox
import CoreAudio
import CoreGraphics
import Foundation

// MARK: - Bidirectional System Volume & Mute Controller (CoreAudio)

enum SystemAudioControl {
    static func defaultOutputDeviceID() -> AudioDeviceID {
        var deviceID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &deviceID) == noErr else {
            return 0
        }
        return deviceID
    }

    static func getVolume() -> Double {
        Double(NotchVolumeMonitor.systemOutputVolume() ?? 0.5)
    }

    static func isMuted() -> Bool {
        let deviceID = defaultOutputDeviceID()
        guard deviceID != 0 else { return false }
        var muted: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, &muted) == noErr else { return false }
        return muted != 0
    }

    static func setVolume(_ value: Double) {
        let deviceID = defaultOutputDeviceID()
        guard deviceID != 0 else { return }
        var vol = Float32(max(0, min(1, value)))
        let size = UInt32(MemoryLayout<Float32>.size)

        // Unmute automatically when user drags slider above 0
        if vol > 0.01 && isMuted() { setMuted(false) }

        var virtualMain = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var virtualSettable: DarwinBoolean = false
        if AudioObjectHasProperty(deviceID, &virtualMain),
           AudioObjectIsPropertySettable(deviceID, &virtualMain, &virtualSettable) == noErr,
           virtualSettable.boolValue {
            AudioObjectSetPropertyData(deviceID, &virtualMain, 0, nil, size, &vol)
            return
        }

        var master = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var settable: DarwinBoolean = false
        if AudioObjectIsPropertySettable(deviceID, &master, &settable) == noErr, settable.boolValue {
            AudioObjectSetPropertyData(deviceID, &master, 0, nil, size, &vol)
            return
        }
        // Stereo channels 1 & 2 fallback (common for AirPods / built-in MacBook speakers)
        for ch: UInt32 in [1, 2] {
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: ch
            )
            var chSettable: DarwinBoolean = false
            if AudioObjectIsPropertySettable(deviceID, &addr, &chSettable) == noErr, chSettable.boolValue {
                AudioObjectSetPropertyData(deviceID, &addr, 0, nil, size, &vol)
            }
        }
    }

    static func setMuted(_ muted: Bool) {
        let deviceID = defaultOutputDeviceID()
        guard deviceID != 0 else { return }
        var val: UInt32 = muted ? 1 : 0
        let size = UInt32(MemoryLayout<UInt32>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var settable: DarwinBoolean = false
        if AudioObjectIsPropertySettable(deviceID, &addr, &settable) == noErr, settable.boolValue {
            AudioObjectSetPropertyData(deviceID, &addr, 0, nil, size, &val)
        }
    }

    static func toggleMute() -> Bool {
        let next = !isMuted()
        setMuted(next)
        return next
    }
}

// MARK: - Display Brightness Controller (DisplayServices + Media Key Fallback)

enum SystemBrightnessControl {
    private typealias GetBrightnessFn = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetBrightnessFn = @convention(c) (CGDirectDisplayID, Float) -> Int32

    private static let handle: UnsafeMutableRawPointer? = {
        dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)
    }()

    private static let getFn: GetBrightnessFn? = {
        guard let handle, let sym = dlsym(handle, "DisplayServicesGetBrightness") else { return nil }
        return unsafeBitCast(sym, to: GetBrightnessFn.self)
    }()

    private static let setFn: SetBrightnessFn? = {
        guard let handle, let sym = dlsym(handle, "DisplayServicesSetBrightness") else { return nil }
        return unsafeBitCast(sym, to: SetBrightnessFn.self)
    }()

    static var isSliderAvailable: Bool {
        getFn != nil && setFn != nil
    }

    static func getBrightness() -> Double {
        guard let getFn else { return 0.7 }
        var value: Float = 0.7
        let displayID = CGMainDisplayID()
        guard getFn(displayID, &value) == 0 else { return 0.7 }
        return max(0, min(1, Double(value)))
    }

    static func setBrightness(_ value: Double) {
        guard let setFn else { return }
        let clamped = Float(max(0.0, min(1.0, value)))
        _ = setFn(CGMainDisplayID(), clamped)
    }

    static func stepUp() { _ = SystemMediaKeys.send(2) }   // NX_KEYTYPE_BRIGHTNESS_UP
    static func stepDown() { _ = SystemMediaKeys.send(3) } // NX_KEYTYPE_BRIGHTNESS_DOWN
}
