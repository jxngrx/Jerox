import CoreAudio
import CoreMediaIO
import Foundation

/// Says whether any app is using the camera or a microphone. Listens for changes; no polling, no capture, no permission.
final class PrivacyMonitor {
    private weak var state: NotchState?
    private var watchedProcesses: Set<AudioObjectID> = []
    private var watchedCameras: Set<CMIOObjectID> = []
    private var started = false

    /// Listeners stay for the life of the app; they cost nothing while nothing changes.
    func start(state: NotchState) {
        self.state = state
        guard !started else { return refresh() }
        started = true
        var processes = Self.audio(kAudioHardwarePropertyProcessObjectList)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &processes, .main) { [weak self] _, _ in self?.refresh() }
        var cameras = Self.video(kCMIOHardwarePropertyDevices)
        CMIOObjectAddPropertyListenerBlock(CMIOObjectID(kCMIOObjectSystemObject), &cameras, .main) { [weak self] _, _ in self?.refresh() }
        refresh()
    }

    func refresh() {
        // Process and device objects come and go, so look again and watch the new ones.
        let processes = Self.audioProcesses()
        for id in processes where !watchedProcesses.contains(id) {
            var address = Self.audio(kAudioProcessPropertyIsRunningInput)
            AudioObjectAddPropertyListenerBlock(id, &address, .main) { [weak self] _, _ in self?.refresh() }
        }
        watchedProcesses = Set(processes)
        let cameras = Self.cameras()
        for id in cameras where !watchedCameras.contains(id) {
            var address = Self.video(kCMIODevicePropertyDeviceIsRunningSomewhere)
            CMIOObjectAddPropertyListenerBlock(id, &address, .main) { [weak self] _, _ in self?.refresh() }
        }
        watchedCameras = Set(cameras)

        guard let state else { return }
        let mic = processes.contains(where: Self.usesInput), camera = cameras.contains(where: Self.isRunning)
        if state.micInUse != mic { state.micInUse = mic }
        if state.cameraInUse != camera { state.cameraInUse = camera }
    }

    private static func audio(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }

    private static func video(_ selector: Int) -> CMIOObjectPropertyAddress {
        CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(selector),
                                  mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                                  mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
    }

    private static func audioProcesses() -> [AudioObjectID] {
        var address = audio(kAudioHardwarePropertyProcessObjectList), size: UInt32 = 0
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return Array(ids.prefix(Int(size) / MemoryLayout<AudioObjectID>.size))
    }

    private static func usesInput(_ id: AudioObjectID) -> Bool {
        var address = audio(kAudioProcessPropertyIsRunningInput), value: UInt32 = 0, size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr && value != 0
    }

    private static func cameras() -> [CMIOObjectID] {
        var address = video(kCMIOHardwarePropertyDevices), size: UInt32 = 0, used: UInt32 = 0
        let system = CMIOObjectID(kCMIOObjectSystemObject)
        guard CMIOObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
        guard CMIOObjectGetPropertyData(system, &address, 0, nil, size, &used, &ids) == noErr else { return [] }
        return Array(ids.prefix(Int(used) / MemoryLayout<CMIOObjectID>.size))
    }

    private static func isRunning(_ id: CMIOObjectID) -> Bool {
        var address = video(kCMIODevicePropertyDeviceIsRunningSomewhere), value: UInt32 = 0, used: UInt32 = 0
        return CMIOObjectGetPropertyData(id, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &used, &value) == noErr && value != 0
    }
}
