import AppKit
import AudioToolbox
import CoreAudio
import Darwin
import EventKit
import Foundation
import IOKit.ps
import SwiftUI

// MARK: - AirDrop Helper

enum AirDropService {
    static func send(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        guard let service = NSSharingService(named: .sendViaAirDrop) else {
            AppDelegate.shared?.showToast("AirDrop is unavailable on this Mac.")
            return
        }
        guard service.canPerform(withItems: urls) else {
            AppDelegate.shared?.showToast("AirDrop cannot share these items.")
            return
        }
        service.perform(withItems: urls)
    }
}

// MARK: - System Media Key Emitter (works for Apple Music, Spotify, YouTube Music, browsers, VLC)

enum SystemMediaKeys {
    static let playPause: Int32 = 16 // NX_KEYTYPE_PLAY
    static let next: Int32 = 17      // NX_KEYTYPE_NEXT
    static let previous: Int32 = 18  // NX_KEYTYPE_PREVIOUS

    static func send(_ keyType: Int32) -> Bool {
        guard AXIsProcessTrusted() else {
            AppDelegate.shared?.promptAccessibility()
            AppDelegate.shared?.showToast("Allow Accessibility in System Settings for media keys.")
            return false
        }
        func post(down: Bool) {
            let flags = NSEvent.ModifierFlags(rawValue: down ? 0xa00 : 0xb00)
            let data1 = Int((keyType << 16) | (down ? 0xa00 : 0xb00))
            guard let ev = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: flags,
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                subtype: 8,
                data1: data1,
                data2: -1
            ) else { return }
            ev.cgEvent?.post(tap: .cghidEventTap)
        }
        post(down: true)
        post(down: false)
        return true
    }
}

// MARK: - Universal Media Monitor (MediaRemote via /usr/bin/perl)
// Streams system-wide Now Playing metadata, artwork, playback state, and supported
// commands from Apple's private MediaRemote framework via MediaRemoteAdapter.

final class NotchMediaMonitor {
    private let provider: NowPlayingProvider
    private var tickTimer: Timer?
    private weak var state: NotchState?
    private var latestSnapshot: NowPlayingSnapshot?
    private var lastArtworkKey: String?
    private var lastArtworkImage: NSImage?
    private var lastArtworkAccent: Color = NotchPreferences.themePreset.defaultAccent
    private var lastTrackSignature: String = ""
    var onTrackChanged: ((NowPlayingInfo, NSImage?) -> Void)?

    init(provider: NowPlayingProvider = MediaRemoteAdapter()) {
        self.provider = provider
    }

    func start(state: NotchState) {
        self.state = state

        provider.onSnapshot = { [weak self] snapshot in
            self?.handleSnapshot(snapshot)
        }
        provider.onStatusChange = { [weak self] status in
            self?.handleStatus(status)
        }
        provider.start()

        // Smooth 1-second local progress bar tick extrapolated from MediaRemote timestamp.
        tickTimer?.invalidate()
        let tt = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self, let state = self.state,
                  let snapshot = self.latestSnapshot,
                  snapshot.isPlaying, snapshot.duration > 0 else { return }
            state.playbackPosition = snapshot.estimatedPosition(at: Date())
        }
        RunLoop.main.add(tt, forMode: .common)
        tickTimer = tt
    }

    func stop() {
        tickTimer?.invalidate()
        tickTimer = nil
        provider.stop()
        provider.onSnapshot = nil
        provider.onStatusChange = nil
        latestSnapshot = nil
        lastArtworkKey = nil
        lastArtworkImage = nil
    }

    func poll() {
        provider.refresh()
    }

    func playPause() {
        state?.nowPlaying.isPlaying.toggle()
        provider.send(.togglePlayPause)
    }

    func nextTrack() {
        provider.send(.nextTrack)
    }

    func previousTrack() {
        provider.send(.previousTrack)
    }

    func seek(to seconds: Double) {
        let clamped = max(0, seconds)
        state?.playbackPosition = clamped
        provider.seek(to: clamped)
    }

    /// The position right now. `state.playbackPosition` moves once a second, too coarse for lyrics.
    var position: Double? { latestSnapshot?.estimatedPosition(at: Date()) }

    private func handleStatus(_ status: MediaRemoteAdapterStatus) {
        let hint: String
        switch status {
        case .idle, .starting, .streaming, .stopped:
            hint = ""
        case .unavailable(let message):
            hint = message
        }
        DispatchQueue.main.async { [weak self] in
            self?.state?.mediaHint = hint
        }
    }

    private func handleSnapshot(_ snapshot: NowPlayingSnapshot) {
        // Decode artwork and dominant accent off the main thread.
        let artworkKey = snapshot.artworkIdentifier
        let resolvedImage: NSImage?
        let resolvedAccent: Color

        if snapshot.hasTrack {
            if snapshot.artworkUnchanged, let artworkKey, artworkKey == lastArtworkKey {
                resolvedImage = lastArtworkImage
                resolvedAccent = lastArtworkAccent
            } else if let data = snapshot.artworkData, let img = NSImage(data: data) {
                resolvedImage = img
                resolvedAccent = Self.dominantColor(of: img)
                lastArtworkKey = artworkKey
                lastArtworkImage = img
                lastArtworkAccent = resolvedAccent
            } else {
                resolvedImage = nil
                resolvedAccent = NotchPreferences.themePreset.defaultAccent
                lastArtworkKey = nil
                lastArtworkImage = nil
                lastArtworkAccent = resolvedAccent
            }
        } else {
            resolvedImage = nil
            resolvedAccent = NotchPreferences.themePreset.defaultAccent
            lastArtworkKey = nil
            lastArtworkImage = nil
            lastArtworkAccent = resolvedAccent
        }

        let info: NowPlayingInfo
        if snapshot.hasTrack {
            info = NowPlayingInfo(
                source: snapshot.displayApplicationName,
                bundleIdentifier: snapshot.bundleIdentifier ?? "",
                title: snapshot.title ?? "",
                artist: snapshot.artist ?? "",
                album: snapshot.album ?? "",
                isPlaying: snapshot.isPlaying,
                duration: snapshot.duration,
                canSeek: snapshot.canSeek
            )
        } else {
            info = NowPlayingInfo()
        }

        DispatchQueue.main.async { [weak self] in
            guard let self, let state = self.state else { return }
            let prevSig = self.lastTrackSignature
            let newSig = info.hasTrack ? "\(info.bundleIdentifier)|\(info.title)|\(info.artist)" : ""
            self.lastTrackSignature = newSig
            self.latestSnapshot = snapshot.hasTrack ? snapshot : nil
            if state.nowPlaying != info {
                state.nowPlaying = info
                LyricsService.shared.songChanged(to: info)
            }
            state.playbackPosition = snapshot.hasTrack ? snapshot.estimatedPosition(at: Date()) : 0
            state.artwork = resolvedImage
            state.artworkAccent = resolvedAccent
            if !prevSig.isEmpty && !newSig.isEmpty && newSig != prevSig && info.isPlaying && NotchPreferences.trackPeekEnabled {
                self.onTrackChanged?(info, resolvedImage)
            }
        }
    }

    private static func dominantColor(of image: NSImage) -> Color {
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff) else { return NotchPreferences.themePreset.defaultAccent }
        let cx = max(0, rep.pixelsWide / 2)
        let cy = max(0, rep.pixelsHigh / 2)
        guard let color = rep.colorAt(x: cx, y: cy)?.usingColorSpace(.sRGB) else { return NotchPreferences.themePreset.defaultAccent }
        return Color(nsColor: NSColor(
            hue: color.hueComponent,
            saturation: max(0.5, min(0.92, color.saturationComponent)),
            brightness: max(0.65, min(0.96, color.brightnessComponent)),
            alpha: 1
        ))
    }
}

// MARK: - Live CPU / Memory / Uptime Telemetry Monitor

final class NotchTelemetryMonitor {
    private var timer: Timer?
    private weak var state: NotchState?
    private var prevCPUInfo: processor_info_array_t?
    private var prevCPUCount: mach_msg_type_number_t = 0
    private var skipped = 0

    func start(state: NotchState) {
        self.state = state
        sample()
        timer?.invalidate()
        let t = Timer(timeInterval: 2.5, repeats: true) { [weak self] _ in
            guard let self, let state = self.state else { return }
            // Closed, nobody sees the numbers; a slow beat keeps the graph from starting empty.
            self.skipped += 1
            guard state.mode == .open || NotchPreferences.standbyMode == .cpu || self.skipped >= 6 else { return }
            self.skipped = 0
            self.sample()
        }
        t.tolerance = 0.5
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func sample() {
        let cpu = readCPUPercent()
        let (usedGB, totalGB) = readMemoryGB()
        let uptimeHours = ProcessInfo.processInfo.systemUptime / 3600.0
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let root = URL(fileURLWithPath: "/")
            let diskVals = try? root.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityKey])
            let dTotal = Double(diskVals?.volumeTotalCapacity ?? 0) / 1_000_000_000.0
            let dFree = Double(diskVals?.volumeAvailableCapacity ?? 0) / 1_000_000_000.0
            let dUsed = max(0, dTotal - dFree)

            DispatchQueue.main.async { [weak self] in
                guard let self, let state = self.state else { return }
                state.telemetry.cpuPercent = cpu
                state.telemetry.memoryUsedGB = usedGB
                state.telemetry.memoryTotalGB = totalGB
                state.telemetry.uptimeHours = uptimeHours
                if dTotal > 0 {
                    state.telemetry.diskTotalGB = dTotal
                    state.telemetry.diskFreeGB = dFree
                    state.telemetry.diskUsedGB = dUsed
                }
                state.history.add(cpu: cpu, memory: state.telemetry.memory, disk: state.telemetry.disk,
                                  battery: state.battery.hasBattery ? Double(state.battery.percent) : nil)
            }
        }
    }

    private func readCPUPercent() -> Double {
        var numCPUs: natural_t = 0
        var cpuInfo: processor_info_array_t?
        var numCPUInfo: mach_msg_type_number_t = 0
        let result = host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &numCPUs, &cpuInfo, &numCPUInfo)
        guard result == KERN_SUCCESS, let info = cpuInfo else { return 0 }
        var totalUsed: Double = 0
        var totalTicks: Double = 0
        if let prev = prevCPUInfo, prevCPUCount == numCPUInfo {
            for i in 0..<Int(numCPUs) {
                let offset = Int(CPU_STATE_MAX) * i
                let user = Double(info[offset + Int(CPU_STATE_USER)] - prev[offset + Int(CPU_STATE_USER)])
                let sys = Double(info[offset + Int(CPU_STATE_SYSTEM)] - prev[offset + Int(CPU_STATE_SYSTEM)])
                let nice = Double(info[offset + Int(CPU_STATE_NICE)] - prev[offset + Int(CPU_STATE_NICE)])
                let idle = Double(info[offset + Int(CPU_STATE_IDLE)] - prev[offset + Int(CPU_STATE_IDLE)])
                totalUsed += user + sys + nice
                totalTicks += user + sys + nice + idle
            }
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: prev), vm_size_t(Int(prevCPUCount) * MemoryLayout<integer_t>.stride))
        }
        prevCPUInfo = info
        prevCPUCount = numCPUInfo
        guard totalTicks > 0 else { return 0 }
        return max(0, min(100, (totalUsed / totalTicks) * 100.0))
    }

    private func readMemoryGB() -> (Double, Double) {
        let total = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824.0
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let res = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard res == KERN_SUCCESS else { return (0, total) }
        var pageSize: vm_size_t = 0
        host_page_size(mach_host_self(), &pageSize)
        let usedPages = Double(stats.active_count + stats.wire_count + stats.compressor_page_count)
        let usedGB = usedPages * Double(pageSize) / 1_073_741_824.0
        return (min(total, usedGB), total)
    }
}

// MARK: - Battery & Charging Monitor

final class NotchBatteryMonitor {
    private var timer: Timer?
    private weak var state: NotchState?
    private var lastCharging: Bool?
    var onChargingChanged: ((BatteryStatus) -> Void)?

    func start(state: NotchState) {
        self.state = state
        poll()
        timer?.invalidate()
        let t = Timer(timeInterval: 8.0, repeats: true) { [weak self] _ in
            self?.poll()
        }
        t.tolerance = 2
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func poll() {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef],
              let first = list.first,
              let desc = IOPSGetPowerSourceDescription(snapshot, first)?.takeUnretainedValue() as? [String: Any] else {
            DispatchQueue.main.async { self.state?.battery.hasBattery = false }
            return
        }
        let current = desc[kIOPSCurrentCapacityKey as String] as? Int ?? 100
        let maxCap = max(1, desc[kIOPSMaxCapacityKey as String] as? Int ?? 100)
        let pct = max(0, min(100, Int((Double(current) / Double(maxCap) * 100.0).rounded())))
        let charging = (desc[kIOPSIsChargingKey as String] as? Bool) ?? false
        let powerState = desc[kIOPSPowerSourceStateKey as String] as? String
        let pluggedIn = powerState == (kIOPSACPowerValue as String)
        let rawTime = desc[kIOPSTimeToEmptyKey as String] as? Int
        let timeMin = (rawTime != nil && rawTime! > 0) ? rawTime : nil

        let status = BatteryStatus(
            percent: pct,
            isCharging: charging,
            isPluggedIn: pluggedIn,
            timeRemainingMinutes: timeMin,
            hasBattery: true
        )
        DispatchQueue.main.async { [weak self] in
            guard let self, let state = self.state else { return }
            let changed = (self.lastCharging != nil && self.lastCharging != pluggedIn)
            self.lastCharging = pluggedIn
            state.battery = status
            if changed { self.onChargingChanged?(status) }
        }
    }
}

// MARK: - Lightweight Volume HUD Monitor

final class NotchVolumeMonitor {
    private var lastVolume: Float?
    private var device = AudioDeviceID(0)
    private var listener: AudioObjectPropertyListenerBlock?
    var onVolumeChanged: ((NotchHUDInfo) -> Void)?

    private static func address(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
    private static let system = AudioObjectID(kAudioObjectSystemObject)
    private static let defaultDevice = address(kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal)
    private static let volumeAndMute = [
        address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyScopeOutput),
        address(kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput),
    ]

    /// The system calls back on every change, so nothing runs while the volume stays put.
    func start() {
        stop()
        lastVolume = Self.systemOutputVolume()
        let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.changed() }
        self.listener = listener
        var addr = Self.defaultDevice
        AudioObjectAddPropertyListenerBlock(Self.system, &addr, .main, listener)
        watch(SystemAudioControl.defaultOutputDeviceID())
    }

    func stop() {
        guard let listener else { return }
        watch(0)
        var addr = Self.defaultDevice
        AudioObjectRemovePropertyListenerBlock(Self.system, &addr, .main, listener)
        self.listener = nil
    }

    private func watch(_ new: AudioDeviceID) {
        guard let listener, new != device else { return }
        for var addr in Self.volumeAndMute {
            if device != 0 { AudioObjectRemovePropertyListenerBlock(device, &addr, .main, listener) }
            if new != 0, AudioObjectHasProperty(new, &addr) { AudioObjectAddPropertyListenerBlock(new, &addr, .main, listener) }
        }
        device = new
    }

    private func changed() {
        watch(SystemAudioControl.defaultOutputDeviceID())
        guard let vol = Self.systemOutputVolume() else { return }
        if let prev = lastVolume, abs(vol - prev) > 0.015 {
            let symbol = vol <= 0.01 ? "speaker.slash.fill" : (vol < 0.35 ? "speaker.wave.1.fill" : (vol < 0.7 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"))
            onVolumeChanged?(NotchHUDInfo(symbol: symbol, value: Double(vol), label: "Volume"))
        }
        lastVolume = vol
    }

    static func systemOutputVolume() -> Float? {
        var deviceID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &deviceID) == noErr,
              deviceID != 0 else { return nil }
        var muted: UInt32 = 0
        var muteSize = UInt32(MemoryLayout<UInt32>.size)
        var muteAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectGetPropertyData(deviceID, &muteAddr, 0, nil, &muteSize, &muted) == noErr, muted != 0 {
            return 0
        }
        var vol: Float32 = 0
        var volSize = UInt32(MemoryLayout<Float32>.size)
        // VirtualMainVolume works reliably across built-in speakers, AirPods, and Bluetooth headsets.
        var virtualAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectGetPropertyData(deviceID, &virtualAddr, 0, nil, &volSize, &vol) == noErr { return vol }
        var volAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioObjectPropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectGetPropertyData(deviceID, &volAddr, 0, nil, &volSize, &vol) == noErr { return vol }
        volAddr.mElement = 1
        if AudioObjectGetPropertyData(deviceID, &volAddr, 0, nil, &volSize, &vol) == noErr { return vol }
        return nil
    }
}

// MARK: - Calendar Service (EventKit)

final class NotchCalendarService {
    private let store = EKEventStore()
    private weak var state: NotchState?

    func attach(state: NotchState) {
        self.state = state
        let status = EKEventStore.authorizationStatus(for: .event)
        state.calendarAuthorized = (status == .fullAccess)
        if state.calendarAuthorized { refresh() }
    }

    func requestAccess() {
        store.requestFullAccessToEvents { [weak self] granted, _ in
            DispatchQueue.main.async {
                guard let self, let state = self.state else { return }
                state.calendarAuthorized = granted
                if granted { self.refresh() }
            }
        }
    }

    func refresh(dayOffset: Int = 0) {
        guard let state, state.calendarAuthorized else { return }
        let cal = Calendar.current
        let base = cal.date(byAdding: .day, value: dayOffset, to: cal.startOfDay(for: Date())) ?? Date()
        let end = cal.date(byAdding: .day, value: 1, to: base) ?? base.addingTimeInterval(86400)
        let pred = store.predicateForEvents(withStart: base, end: end, calendars: nil)
        let events = store.events(matching: pred)
            .sorted { $0.startDate < $1.startDate }
            .prefix(8)
            .map { ev in
                let meetingURL = Self.detectMeetingURL(in: "\(ev.url?.absoluteString ?? "") \(ev.location ?? "") \(ev.notes ?? "")")
                return NotchCalendarEvent(
                    id: ev.eventIdentifier ?? UUID().uuidString,
                    title: ev.title ?? "Untitled Event",
                    startDate: ev.startDate,
                    endDate: ev.endDate,
                    isAllDay: ev.isAllDay,
                    colorHex: "#0a84ff",
                    meetingURL: meetingURL
                )
            }
        let monthStart = cal.date(from: cal.dateComponents([.year, .month], from: Date())) ?? base
        let monthEnd = cal.date(byAdding: .month, value: 1, to: monthStart) ?? end
        let monthPred = store.predicateForEvents(withStart: monthStart, end: monthEnd, calendars: nil)
        let eventDays = Set(store.events(matching: monthPred).map { cal.component(.day, from: $0.startDate) })

        DispatchQueue.main.async {
            state.events = Array(events)
            state.monthEventDays = eventDays
        }
    }

    private static func detectMeetingURL(in text: String) -> URL? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        let matches = detector.matches(in: text, range: NSRange(text.startIndex..., in: text))
        let hosts = ["zoom.us", "meet.google.com", "teams.microsoft.com", "webex.com", "facetime.apple.com"]
        for m in matches {
            if let url = m.url, let host = url.host?.lowercased(), hosts.contains(where: { host.contains($0) }) {
                return url
            }
        }
        return nil
    }
}
