import AppKit
import CoreGraphics
import Foundation
import Observation
import SwiftUI

/// Reads normalized finger positions (0...1) from Apple's MultitouchSupport private framework
/// and maps edge sliders & top tap zones while the configured trigger modifier key is held.
@Observable
final class TrackpadTouchService {
    static let shared = TrackpadTouchService()

    var config: TrackpadConfig = TrackpadConfig.load() {
        didSet { config.save() }
    }
    var liveFinger: CGPoint?
    var isTriggerHeld = false
    var activeZoneID: String?
    var isFrameworkAvailable: Bool { frameworkHandle != nil }

    // MARK: - Private MultitouchSupport ABI

    private struct MTPoint {
        var x: Float
        var y: Float
    }

    private struct MTVector {
        var position: MTPoint
        var velocity: MTPoint
    }

    private struct MTTouch {
        var frame: Int32
        var timestamp: Double
        var pathIndex: Int32
        var state: Int32
        var fingerID: Int32
        var handID: Int32
        var normalizedVector: MTVector
        var zTotal: Float
        var field9: Int32
        var angle: Float
        var majorAxis: Float
        var minorAxis: Float
        var absoluteVector: MTVector
        var field14: Int32
        var field15: Int32
        var zDensity: Float
    }

    private typealias MTContactCallback = @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, Int32, Double, Int32) -> Int32
    private typealias MTDeviceCreateListFn = @convention(c) () -> Unmanaged<CFArray>?
    private typealias MTRegisterCallbackFn = @convention(c) (UnsafeMutableRawPointer, MTContactCallback) -> Void
    private typealias MTDeviceStartFn = @convention(c) (UnsafeMutableRawPointer, Int32) -> Void
    private typealias MTDeviceStopFn = @convention(c) (UnsafeMutableRawPointer) -> Void

    private let frameworkHandle: UnsafeMutableRawPointer? = {
        dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_LAZY)
    }()

    private var devices: [UnsafeMutableRawPointer] = []
    private var flagsGlobalMonitor: Any?
    private var flagsLocalMonitor: Any?
    private var isStarted = false

    private var activeTapZoneID: String?
    private var activeSliderZoneID: String?
    private var lastSliderCoord: Double?
    private var lastHUDUpdate: Date = .distantPast
    private var lastTapAt: Date = .distantPast
    private var trackedSeekSeconds: Double?

    private init() {}

    func start() {
        guard !isStarted else { return }
        isStarted = true
        installModifierMonitors()
        startMultitouchDevices()
    }

    func stop() {
        isStarted = false
        if let m = flagsGlobalMonitor { NSEvent.removeMonitor(m); flagsGlobalMonitor = nil }
        if let m = flagsLocalMonitor { NSEvent.removeMonitor(m); flagsLocalMonitor = nil }
        stopMultitouchDevices()
        liveFinger = nil
        isTriggerHeld = false
        activeZoneID = nil
    }

    func resetToDefaults() {
        config = .defaults
    }

    // MARK: - Modifier Monitoring

    private func installModifierMonitors() {
        let handler: (NSEvent) -> Void = { [weak self] event in
            self?.updateTriggerState(event)
        }
        flagsGlobalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged, handler: handler)
        flagsLocalMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { event in
            handler(event)
            return event
        }
    }

    private func updateTriggerState(_ event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let keyCode = event.keyCode
        let held: Bool
        switch config.triggerKey {
        case .rightCommand:
            if keyCode == 54 {
                held = flags.contains(.command)
            } else {
                held = isTriggerHeld && flags.contains(.command)
            }
        case .leftCommand:
            if keyCode == 55 {
                held = flags.contains(.command)
            } else {
                held = isTriggerHeld && flags.contains(.command)
            }
        case .anyCommand:
            held = flags.contains(.command)
        case .option:
            held = flags.contains(.option)
        case .control:
            held = flags.contains(.control)
        }
        if held != isTriggerHeld {
            isTriggerHeld = held
            if !held {
                activeSliderZoneID = nil
                activeTapZoneID = nil
                lastSliderCoord = nil
                trackedSeekSeconds = nil
                activeZoneID = nil
            }
        }
    }

    // MARK: - MultitouchSupport Devices

    private func startMultitouchDevices() {
        guard let handle = frameworkHandle,
              let createListSym = dlsym(handle, "MTDeviceCreateList"),
              let regSym = dlsym(handle, "MTRegisterContactFrameCallback"),
              let startSym = dlsym(handle, "MTDeviceStart") else {
            return
        }
        let createList = unsafeBitCast(createListSym, to: MTDeviceCreateListFn.self)
        let registerCallback = unsafeBitCast(regSym, to: MTRegisterCallbackFn.self)
        let deviceStart = unsafeBitCast(startSym, to: MTDeviceStartFn.self)

        guard let cfList = createList()?.takeRetainedValue() else { return }
        let count = CFArrayGetCount(cfList)
        for i in 0..<count {
            guard let ptr = CFArrayGetValueAtIndex(cfList, i) else { continue }
            let dev = UnsafeMutableRawPointer(mutating: ptr)
            devices.append(dev)
            registerCallback(dev) { _, data, numFingers, _, _ in
                TrackpadTouchService.shared.handleTouches(data: data, count: Int(numFingers))
                return 0
            }
            deviceStart(dev, 0)
        }
    }

    private func stopMultitouchDevices() {
        guard let handle = frameworkHandle,
              let stopSym = dlsym(handle, "MTDeviceStop") else {
            devices.removeAll()
            return
        }
        let deviceStop = unsafeBitCast(stopSym, to: MTDeviceStopFn.self)
        for dev in devices { deviceStop(dev) }
        devices.removeAll()
    }

    // MARK: - Touch Handling

    private func handleTouches(data: UnsafeMutableRawPointer?, count: Int) {
        guard count > 0, let data else {
            DispatchQueue.main.async {
                self.liveFinger = nil
                self.activeSliderZoneID = nil
                self.lastSliderCoord = nil
                self.activeTapZoneID = nil
                self.activeZoneID = nil
                self.trackedSeekSeconds = nil
            }
            return
        }
        let touches = data.bindMemory(to: MTTouch.self, capacity: count)
        let first = touches[0]
        let x = Double(max(0, min(1, first.normalizedVector.position.x)))
        let y = Double(max(0, min(1, first.normalizedVector.position.y)))
        let state = first.state // 4 = touching

        DispatchQueue.main.async {
            self.liveFinger = CGPoint(x: x, y: y)
            guard self.config.enabled, self.isTriggerHeld, state >= 3 && state <= 5 else {
                self.activeSliderZoneID = nil
                self.lastSliderCoord = nil
                self.activeZoneID = nil
                return
            }
            self.processActiveTouch(x: x, y: y)
        }
    }

    private func processActiveTouch(x: Double, y: Double) {
        let edge = max(0.10, min(0.26, config.edgeThickness))

        // If already dragging an edge slider, keep tracking it smoothly
        if let activeID = activeSliderZoneID {
            if activeID == "left", config.leftZone.isEnabled {
                driveSlider(action: config.leftZone.action, coord: y, zoneID: "left", label: config.leftZone.label)
            } else if activeID == "right", config.rightZone.isEnabled {
                driveSlider(action: config.rightZone.action, coord: y, zoneID: "right", label: config.rightZone.label)
            } else if activeID == "bottom", config.bottomZone.isEnabled {
                driveSlider(action: config.bottomZone.action, coord: x, zoneID: "bottom", label: config.bottomZone.label)
            }
            return
        }

        // Top strip (5 customizable tap zones)
        if y > (1.0 - edge * 1.15) {
            let slot = max(0, min(config.topZones.count - 1, Int(x * Double(config.topZones.count))))
            let zone = config.topZones[slot]
            activeZoneID = zone.id
            guard zone.isEnabled, zone.action != .none else { return }
            let now = Date()
            if activeTapZoneID != zone.id || now.timeIntervalSince(lastTapAt) > 0.65 {
                activeTapZoneID = zone.id
                lastTapAt = now
                performAction(zone.action, label: zone.label)
            }
            return
        }

        // Left edge vertical slider
        if x < edge, config.leftZone.isEnabled, config.leftZone.action != .none {
            activeSliderZoneID = "left"
            activeZoneID = "left"
            lastSliderCoord = y
            return
        }

        // Right edge vertical slider
        if x > (1.0 - edge), config.rightZone.isEnabled, config.rightZone.action != .none {
            activeSliderZoneID = "right"
            activeZoneID = "right"
            lastSliderCoord = y
            return
        }

        // Bottom edge horizontal slider
        if y < edge, config.bottomZone.isEnabled, config.bottomZone.action != .none {
            activeSliderZoneID = "bottom"
            activeZoneID = "bottom"
            lastSliderCoord = x
            return
        }
    }

    private func driveSlider(action: TrackpadAction, coord: Double, zoneID: String, label: String) {
        activeZoneID = zoneID
        guard let prev = lastSliderCoord else { lastSliderCoord = coord; return }
        let delta = coord - prev
        guard abs(delta) > 0.006 else { return }
        lastSliderCoord = coord

        switch action {
        case .brightness:
            let next = max(0, min(1, SystemBrightnessControl.getBrightness() + delta * 1.25))
            SystemBrightnessControl.setBrightness(next)
            showSliderHUD(symbol: next < 0.35 ? "sun.min.fill" : "sun.max.fill", value: next, label: "Brightness")
        case .volume:
            let current = SystemAudioControl.isMuted() ? 0 : SystemAudioControl.getVolume()
            let next = max(0, min(1, current + delta * 1.25))
            SystemAudioControl.setVolume(next)
            let sym = next <= 0.01 ? "speaker.slash.fill" : (next < 0.35 ? "speaker.wave.1.fill" : (next < 0.7 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"))
            showSliderHUD(symbol: sym, value: next, label: "Volume")
        case .seekMedia:
            guard let notch = AppDelegate.shared?.notch else { return }
            let dur = notch.state.nowPlaying.duration
            if dur > 1 {
                let base = trackedSeekSeconds ?? notch.state.nowPlaying.position
                let next = max(0, min(dur, base + delta * min(dur, 90.0)))
                trackedSeekSeconds = next
                notch.media.seek(to: next)
                showSliderHUD(symbol: delta >= 0 ? "forward.fill" : "backward.fill", value: next / dur, label: label)
            } else if abs(delta) > 0.04 {
                sendKey(code: delta >= 0 ? 124 : 123) // Right/Left arrow fallback for videos
                showPeek(symbol: delta >= 0 ? "forward.fill" : "backward.fill", title: label, tint: .green)
            }
        default:
            break
        }
    }

    // MARK: - Actions

    func performAction(_ action: TrackpadAction, label: String) {
        NotchSharePicker.performHaptic()
        switch action {
        case .none:
            return
        case .notes:
            AppDelegate.shared?.notch.open(tab: .typewriter)
        case .screenshot:
            let item = NSMenuItem()
            item.representedObject = "region"
            AppDelegate.shared?.captureShotAction(item)
        case .showDesktop:
            sendKey(code: 103) // F11 Show Desktop
            showPeek(symbol: "macwindow", title: "Show Desktop", tint: .orange)
        case .playPause:
            AppDelegate.shared?.notch.media.playPause()
            showPeek(symbol: "playpause.fill", title: "Play / Pause", tint: .orange)
        case .mute:
            let muted = SystemAudioControl.toggleMute()
            showSliderHUD(symbol: muted ? "speaker.slash.fill" : "speaker.wave.2.fill", value: muted ? 0 : SystemAudioControl.getVolume(), label: muted ? "Muted" : "Volume")
        case .nextTrack:
            AppDelegate.shared?.notch.media.nextTrack()
            showPeek(symbol: "forward.fill", title: "Next Track", tint: .orange)
        case .previousTrack:
            AppDelegate.shared?.notch.media.previousTrack()
            showPeek(symbol: "backward.fill", title: "Previous Track", tint: .orange)
        case .clipboard:
            AppDelegate.shared?.notch.open(tab: .clipboard)
        case .jeroxHub:
            AppDelegate.shared?.notch.open(tab: .nook)
        case .keepAwake:
            KeepAwakeService.shared.toggle()
            let on = KeepAwakeService.shared.isActive
            showPeek(symbol: on ? "cup.and.saucer.fill" : "moon.zzz", title: on ? "Keep Awake On" : "Keep Awake Off", tint: .yellow)
        case .commandPalette:
            AppDelegate.shared?.notch.open(tab: .tools)
        case .brightness, .volume, .seekMedia:
            break
        }
    }

    private func showSliderHUD(symbol: String, value: Double, label: String) {
        guard config.showLiveFeedback, let notch = AppDelegate.shared?.notch else { return }
        let now = Date()
        guard now.timeIntervalSince(lastHUDUpdate) > 0.04 else { return }
        lastHUDUpdate = now
        notch.state.hud = NotchHUDInfo(symbol: symbol, value: value, label: label)
        if label == "Volume" || label == "Muted" {
            notch.state.volumeLevel = value
            notch.state.isMuted = value <= 0.01
        } else if label == "Brightness" {
            notch.state.brightnessLevel = value
        }
        notch.showPeek(.hudPeek, duration: 1.2)
    }

    private func showPeek(symbol: String, title: String, tint: Color) {
        guard config.showLiveFeedback, let notch = AppDelegate.shared?.notch else { return }
        notch.showNotificationPeek(NotchNotificationPeek(symbol: symbol, title: title, tint: tint), duration: 1.5)
    }

    private func sendKey(code: CGKeyCode) {
        let src = CGEventSource(stateID: .hidSystemState)
        CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: true)?.post(tap: .cghidEventTap)
        CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: false)?.post(tap: .cghidEventTap)
    }
}
