import Foundation

final class NotchBrightnessMonitor {
    private var timer: Timer?
    private var lastBrightness: Double?
    var onBrightnessChanged: ((NotchHUDInfo) -> Void)?

    func start() {
        guard SystemBrightnessControl.isSliderAvailable else { return }
        lastBrightness = SystemBrightnessControl.getBrightness()
        timer?.invalidate()
        let t = Timer(timeInterval: 0.22, repeats: true) { [weak self] _ in
            guard let self, NotchPreferences.brightnessHUDEnabled else { return }
            let val = SystemBrightnessControl.getBrightness()
            if let prev = self.lastBrightness, abs(val - prev) > 0.015 {
                let symbol = val < 0.35 ? "sun.min.fill" : "sun.max.fill"
                self.onBrightnessChanged?(NotchHUDInfo(symbol: symbol, value: val, label: "Brightness"))
            }
            self.lastBrightness = val
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }
}
