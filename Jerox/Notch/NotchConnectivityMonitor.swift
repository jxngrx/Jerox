import CoreAudio
import Darwin
import Foundation
import Network

/// Monitors Wi-Fi/Ethernet status, live throughput (KB/s), and audio output device changes (AirPods/Bluetooth).
final class NotchConnectivityMonitor {
    private let pathMonitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.jxngrx.jerox.connectivity", qos: .utility)
    private var timer: Timer?
    private weak var state: NotchState?
    private var lastBytes: UInt64 = 0
    private var lastSampleTime: Date?
    private var lastNetStatus: String?
    private var lastOutputDeviceID: AudioDeviceID = 0
    var onConnectionChanged: ((NotchNotificationPeek) -> Void)?

    func start(state: NotchState) {
        self.state = state
        lastOutputDeviceID = SystemAudioControl.defaultOutputDeviceID()
        lastBytes = Self.totalInterfaceBytes()
        lastSampleTime = Date()

        pathMonitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            let connected = (path.status == .satisfied)
            let name: String
            if !connected { name = "Offline" }
            else if path.usesInterfaceType(.wifi) { name = "Wi-Fi" }
            else if path.usesInterfaceType(.wiredEthernet) { name = "Ethernet" }
            else { name = "Network" }

            DispatchQueue.main.async {
                self.state?.telemetry.netName = name
                self.state?.telemetry.netConnected = connected
                if let prev = self.lastNetStatus, prev != name {
                    self.onConnectionChanged?(NotchNotificationPeek(
                        symbol: connected ? (name == "Wi-Fi" ? "wifi" : "network") : "wifi.slash",
                        title: name,
                        subtitle: connected ? "Connected" : "Disconnected",
                        tint: connected ? .green : .orange,
                        badgeValue: connected ? 100 : nil
                    ))
                }
                self.lastNetStatus = name
            }
        }
        pathMonitor.start(queue: queue)

        timer?.invalidate()
        let t = Timer(timeInterval: 2.0, repeats: true) { [weak self] _ in
            self?.sample()
        }
        t.tolerance = 0.5
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        pathMonitor.cancel()
        timer?.invalidate()
        timer = nil
    }

    private func sample() {
        let now = Date()
        let bytes = Self.totalInterfaceBytes()
        var kbps = 0.0
        if let prevTime = lastSampleTime {
            let dt = max(0.5, now.timeIntervalSince(prevTime))
            if bytes >= lastBytes {
                kbps = Double(bytes - lastBytes) / 1024.0 / dt
            }
        }
        lastBytes = bytes
        lastSampleTime = now

        let currentOut = SystemAudioControl.defaultOutputDeviceID()
        var switchedDevice: NotchAudioOutputDevice?
        if lastOutputDeviceID != 0 && currentOut != 0 && currentOut != lastOutputDeviceID {
            switchedDevice = NotchAudioDevices.outputDevices().first { $0.id == currentOut }
        }
        lastOutputDeviceID = currentOut

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.state?.telemetry.netSpeedKBs = kbps
            if let dev = switchedDevice {
                let pct = self.state?.battery.hasBattery == true ? self.state?.battery.percent : nil
                self.onConnectionChanged?(NotchNotificationPeek(
                    symbol: dev.symbol,
                    title: dev.name,
                    subtitle: "Connected",
                    tint: .green,
                    targetTab: .home,
                    badgeValue: pct
                ))
            }
        }
    }

    private static func totalInterfaceBytes() -> UInt64 {
        var addrs: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addrs) == 0, let first = addrs else { return 0 }
        defer { freeifaddrs(addrs) }
        var total: UInt64 = 0
        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let cur = ptr {
            let name = String(cString: cur.pointee.ifa_name)
            if name.hasPrefix("en"), let data = cur.pointee.ifa_data?.assumingMemoryBound(to: if_data.self) {
                total &+= UInt64(data.pointee.ifi_ibytes) &+ UInt64(data.pointee.ifi_obytes)
            }
            ptr = cur.pointee.ifa_next
        }
        return total
    }
}
