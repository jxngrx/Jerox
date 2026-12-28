import Foundation

final class NotchBrightnessMonitor {
    private var timer: Timer?
    private var lastBrightness: Double?
    var onBrightnessChanged: ((NotchHUDInfo) -> Void)?

    func start() {
        guard SystemBrightnessControl.isSliderAvailable else { return }
        lastBrightness = SystemBrightnessControl.getBrightness()
        timer?.invalidate()
        // The brightness keys report at once through NotchMediaKeyInterceptor; this catches Control Center and auto-brightness.
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            guard let self, NotchPreferences.brightnessHUDEnabled else { return }
            let val = SystemBrightnessControl.getBrightness()
            if let prev = self.lastBrightness, abs(val - prev) > 0.015 {
                let symbol = val < 0.35 ? "sun.min.fill" : "sun.max.fill"
                self.onBrightnessChanged?(NotchHUDInfo(symbol: symbol, value: val, label: "Brightness"))
            }
            self.lastBrightness = val
        }
        t.tolerance = 0.3
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }
}
