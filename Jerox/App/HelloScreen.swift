import AppKit
import SwiftUI

/// "hello" written by hand over the blurred desktop when Jerox starts. A click or any key ends it.
final class HelloScreen {
    static let shared = HelloScreen()
    static var isOn: Bool { UserDefaults.standard.object(forKey: "helloAtStartup") as? Bool ?? true }
    private var window: NSWindow?
    private var monitor: Any?

    func show() {
        guard Self.isOn, window == nil else { return }
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.screens[0]
        let panel = NSPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: HelloView())
        panel.alphaValue = 0
        window = panel
        panel.orderFrontRegardless()
        fade(panel, to: 1, 0.5)
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.keyDown]) { [weak self] _ in self?.close() }
        DispatchQueue.main.asyncAfter(deadline: .now() + HelloView.length) { [weak self] in self?.close() }
    }

    func close() {
        guard let panel = window else { return }
        window = nil
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        fade(panel, to: 0, 0.6) { panel.close() }
    }

    private func fade(_ panel: NSWindow, to alpha: CGFloat, _ duration: Double, then: @escaping () -> Void = {}) {
        NSAnimationContext.runAnimationGroup({ $0.duration = duration; panel.animator().alphaValue = alpha }, completionHandler: then)
    }
}

struct HelloView: View {
    static let length = 4.3
    @State private var drawn = 0.0

    var body: some View {
        GeometryReader { geo in
            let width = min(geo.size.width * 0.5, 860)
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                Color.black.opacity(0.42)
                HelloShape()
                    .trim(from: 0, to: drawn)
                    .stroke(.white, style: StrokeStyle(lineWidth: width * 0.031, lineCap: .round, lineJoin: .round))
                    .shadow(color: .black.opacity(0.25), radius: 18, y: 6)
                    .frame(width: width, height: width / HelloShape.ratio)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .environment(\.colorScheme, .dark)
        .contentShape(Rectangle())
        .onTapGesture { HelloScreen.shared.close() }
        .onAppear {
            // Like a pen: a soft start, an even hand, a soft end.
            withAnimation(MotionTokens.shouldReduceMotion ? nil : .timingCurve(0.45, 0.05, 0.35, 1, duration: 2.7).delay(0.45)) { drawn = 1 }
        }
        .accessibilityLabel("hello")
    }
}

/// One line that writes "hello". Points on the line, y up from the baseline; smooth curves go through them.
struct HelloShape: Shape {
    static let ratio = 640.0 / 280.0
    /// The pen turns sharply between the two strokes, at the foot of the h.
    static let strokes: [[(Double, Double)]] = [
        [(0, 22), (48, 78), (88, 160), (103, 222), (94, 252), (74, 236), (62, 180), (55, 100), (50, 4)],
        [(50, 4), (58, 50), (80, 90), (107, 104), (126, 84), (127, 44), (136, 10), (160, 4), (186, 24),
         (210, 56), (223, 86), (211, 105), (190, 97), (178, 60), (190, 18), (224, 2), (262, 22),
         (304, 86), (334, 170), (342, 228), (330, 252), (312, 232), (302, 170), (299, 90), (306, 26), (330, 2), (358, 22),
         (398, 86), (428, 170), (436, 228), (424, 252), (406, 232), (396, 170), (393, 90), (400, 26), (424, 2), (452, 18),
         (472, 52), (485.5, 88.8), (518, 104), (550.5, 88.8), (564, 52), (550.5, 15.2), (518, 0), (485.5, 15.2), (472, 52), (485.5, 88.8), (518, 104), (558, 97), (598, 93), (634, 106)],
    ]

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width / 640, rect.height / 280)
        func place(_ p: (Double, Double)) -> CGPoint { CGPoint(x: rect.minX + (p.0 + 2) * scale, y: rect.maxY - (p.1 + 14) * scale) }
        var path = Path()
        for stroke in Self.strokes {
            let p = stroke.map(place)
            if path.isEmpty { path.move(to: p[0]) }
            for i in 0..<(p.count - 1) {
                let before = p[max(0, i - 1)], a = p[i], b = p[i + 1], after = p[min(p.count - 1, i + 2)]
                path.addCurve(to: b, control1: CGPoint(x: a.x + (b.x - before.x) / 6, y: a.y + (b.y - before.y) / 6),
                              control2: CGPoint(x: b.x - (after.x - a.x) / 6, y: b.y - (after.y - a.y) / 6))
            }
        }
        return path
    }
}
