import AppKit

enum MouseCursorStyle: String, CaseIterable, Identifiable {
    case system, rabbit, cat, penguin, miner

    static let key = "mouseCursor"
    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: "No pet"
        case .rabbit: "Rabbit"
        case .cat: "Cat"
        case .penguin: "Penguin"
        case .miner: "Block Miner"
        }
    }
    var detail: String {
        switch self {
        case .system: "Only the pointer"
        case .rabbit: "Gallops after the pointer and smacks it with a paw"
        case .cat: "An orange tabby that swipes at the pointer"
        case .penguin: "Slides on its belly and slaps the pointer with a flipper"
        case .miner: "A blocky dwarf who swings a pickaxe at the pointer"
        }
    }
    /// Who follows the pointer.
    var companion: Companion? {
        switch self {
        case .system: nil
        case .rabbit: Rabbit.companion
        case .cat: Cat.companion
        case .penguin: Penguin.companion
        case .miner: BlockMiner.companion
        }
    }
}

/// What the pointer itself looks like, with or without a pet.
enum PointerShape: String, CaseIterable, Identifiable {
    case normal, circle, crosshair

    static let key = "mousePointer"
    var id: String { rawValue }
    var title: String {
        switch self { case .normal: "Normal"; case .circle: "Circle"; case .crosshair: "Crosshair" }
    }
    /// Until one is chosen, a pet comes with the circle.
    static func chosen(_ saved: String, pet: String) -> PointerShape {
        PointerShape(rawValue: saved) ?? (MouseCursorStyle(rawValue: pet)?.companion == nil ? .normal : .circle)
    }
}

/// Hides the system pointer and draws the chosen one in click-through panels above everything.
final class MouseCursor: NSObject {
    static let shared = MouseCursor()

    private var companionPanel: NSPanel?
    private var dotPanel: NSPanel?
    private var link: CADisplayLink?
    private var motion = CompanionMotion(Rabbit.companion, position: .zero)
    private var lastTick: CFTimeInterval = 0
    private var lastMouse = CGPoint.zero
    private var still: TimeInterval = 0
    private var sinceHideCheck: TimeInterval = 0
    private var sinceDraw = 0.0
    private var drawnImpact = 0.0
    private var resting = false
    private var hasPet = false
    private var shape = PointerShape.circle
    private var clicks: [UInt32] = [0, 0, 0]

    /// Matches the screen to the saved choice. Safe to call repeatedly.
    func apply() {
        let saved = UserDefaults.standard.string(forKey: MouseCursorStyle.key) ?? ""
        let companion = MouseCursorStyle(rawValue: saved)?.companion
        shape = .chosen(UserDefaults.standard.string(forKey: PointerShape.key) ?? "", pet: saved)
        hasPet = companion != nil
        if hasPet || shape != .normal { start(companion ?? motion.companion) } else { stop() }
    }

    func stop() {
        link?.invalidate()
        link = nil
        companionPanel?.orderOut(nil)
        dotPanel?.orderOut(nil)
        companionPanel = nil
        dotPanel = nil
        SystemPointer.show()
    }

    private func start(_ companion: Companion) {
        motion.companion = companion
        guard link == nil else {
            companionPanel?.contentView?.needsDisplay = true
            dotPanel?.contentView?.needsDisplay = true
            return showPointer()
        }
        let mouse = NSEvent.mouseLocation
        motion = CompanionMotion(companion, position: CGPoint(x: mouse.x + 160, y: mouse.y))
        lastMouse = mouse
        lastTick = 0
        still = 0
        sinceHideCheck = 0
        sinceDraw = 1
        drawnImpact = 0
        resting = false
        clicks = Self.clickCounts()

        let figure = panel(size: CompanionArt.canvas) { [weak self] ctx, center in
            guard let self, self.hasPet else { return }
            CompanionArt.draw(self.motion.companion, self.motion.frame, in: ctx, ground: CGPoint(x: center.x, y: center.y - CompanionArt.lift))
        }
        let dot = panel(size: CompanionArt.dotCanvas) { [weak self] ctx, center in
            guard let self else { return }
            CompanionArt.drawPointer(self.shape, in: ctx, at: center, squash: self.motion.frame.impact)
        }
        companionPanel = figure
        dotPanel = dot
        place(figure, at: motion.position, lift: CompanionArt.lift)
        place(dot, at: mouse)
        figure.orderFrontRegardless()
        dot.orderFrontRegardless()
        showPointer()

        let link = dot.contentView?.displayLink(target: self, selector: #selector(tick(_:)))
        link?.preferredFrameRateRange = Self.awake
        link?.add(to: .main, forMode: .common)
        self.link = link
    }

    private func showPointer() {
        if shape == .normal { SystemPointer.show() } else { SystemPointer.hide() }
    }

    /// Every tick moves two windows, which costs far more than drawing: 120 a second doubled the CPU use for no visible gain.
    private static let awake = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)

    @objc private func tick(_ link: CADisplayLink) {
        guard let companionPanel, let dotPanel else { return }
        let dt = lastTick == 0 ? 1 / 60 : min(max(link.timestamp - lastTick, 0), 0.15)
        lastTick = link.timestamp

        let mouse = NSEvent.mouseLocation
        still = mouse == lastMouse ? still + dt : 0
        lastMouse = mouse
        // A tap can begin and end between two frames, so go by the system's click counters.
        let counts = Self.clickCounts()
        for (index, click) in Self.clickKinds.enumerated() {
            for _ in 0..<min(counts[index] &- clicks[index], 3) { motion.click(click.kind) }
        }
        clicks = counts
        let buttons = NSEvent.pressedMouseButtons
        motion.held = buttons & 1 != 0 ? .left : buttons & 2 != 0 ? .right : nil
        motion.step(mouse: mouse, dt: dt)
        place(dotPanel, at: mouse)
        place(companionPanel, at: motion.position, lift: CompanionArt.lift)
        // The figure needs all frames only for a hit or a jump; a run reads well at 30.
        let impact = motion.frame.impact
        if impact != drawnImpact {
            drawnImpact = impact
            dotPanel.contentView?.needsDisplay = true
        }
        sinceDraw += dt
        let calm = still > 1 && !motion.busy
        if hasPet, sinceDraw >= (resting ? 0.25 : calm ? 1 / 20 : motion.running ? 1 / 32 : 1 / 65) {
            sinceDraw = 0
            companionPanel.contentView?.needsDisplay = true
        }

        // Asleep and untouched: only the breathing moves, so stop burning a full frame rate on it.
        let rest = motion.asleep && still > 1
        if rest != resting {
            resting = rest
            link.preferredFrameRateRange = rest
                ? CAFrameRateRange(minimum: 8, maximum: 15, preferred: 12)
                : Self.awake
        }

        // macOS can bring its pointer back (display sleep, fast user switching).
        sinceHideCheck += dt
        if sinceHideCheck > 0.5 {
            sinceHideCheck = 0
            showPointer()
        }
    }

    // "Other" is the middle button, plus any side buttons a mouse may have.
    private static let clickKinds: [(event: CGEventType, kind: CompanionMotion.Click)] = [
        (.leftMouseDown, .left), (.rightMouseDown, .right), (.otherMouseDown, .middle),
    ]

    private static func clickCounts() -> [UInt32] {
        clickKinds.map { CGEventSource.counterForEventType(.combinedSessionState, eventType: $0.event) }
    }

    private func place(_ panel: NSPanel, at center: CGPoint, lift: CGFloat = 0) {
        let size = panel.frame.size
        // Half points are whole pixels on Retina; smaller steps would move the window for nothing.
        func snap(_ value: CGFloat) -> CGFloat { (value * 2).rounded() / 2 }
        let origin = CGPoint(x: snap(center.x - size.width / 2), y: snap(center.y + lift - size.height / 2))
        if panel.frame.origin != origin { panel.setFrameOrigin(origin) }
    }

    private func panel(size: CGFloat, draw: @escaping (CGContext, CGPoint) -> Void) -> NSPanel {
        let rect = NSRect(x: 0, y: 0, width: size, height: size)
        let panel = NSPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.cursorWindow)))
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.animationBehavior = .none
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = CursorCanvas(frame: rect, draw: draw)
        panel.contentView?.setAccessibilityElement(false)
        return panel
    }
}

private final class CursorCanvas: NSView {
    private let drawing: (CGContext, CGPoint) -> Void

    init(frame: NSRect, draw: @escaping (CGContext, CGPoint) -> Void) {
        drawing = draw
        super.init(frame: frame)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("not used") }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        drawing(ctx, CGPoint(x: bounds.midX, y: bounds.midY))
    }
}

/// Public API only hides the pointer for the active app. The WindowServer's `SetsCursorInBackground`
/// property lifts that; it is private, so look it up at run time and leave the pointer alone if it is gone.
/// The WindowServer restores the pointer by itself when the process exits, even on a crash.
private enum SystemPointer {
    private typealias Connection = @convention(c) () -> Int32
    private typealias SetProperty = @convention(c) (Int32, Int32, CFString, CFTypeRef) -> Int32
    private typealias IsVisible = @convention(c) () -> UInt32

    private static let process = UnsafeMutableRawPointer(bitPattern: -2) // RTLD_DEFAULT
    private static var hides = 0

    private static let allowed: Bool = {
        guard let connection = dlsym(process, "CGSMainConnectionID"),
              let setProperty = dlsym(process, "CGSSetConnectionProperty") else { return false }
        let id = unsafeBitCast(connection, to: Connection.self)()
        return unsafeBitCast(setProperty, to: SetProperty.self)(id, id, "SetsCursorInBackground" as CFString, kCFBooleanTrue) == 0
    }()

    private static let isVisible: IsVisible? = dlsym(process, "CGCursorIsVisible").map { unsafeBitCast($0, to: IsVisible.self) }

    /// Hides are counted by the system, so only add one while the pointer is really showing.
    static func hide() {
        guard allowed, hides == 0 || isVisible?() == 1 else { return }
        if CGDisplayHideCursor(CGMainDisplayID()) == .success { hides += 1 }
    }

    static func show() {
        while hides > 0 {
            CGDisplayShowCursor(CGMainDisplayID())
            hides -= 1
        }
    }
}
