import CoreGraphics
import Foundation

/// Where the companion is and what it is doing: run after the dot, answer clicks, sit up, fall asleep.
struct CompanionMotion {
    enum Click {
        case left, right, middle
    }

    /// Distance on the ground from the dot at which it stops.
    static let rest = 36.0
    private static let slack = 6.0
    private static let sitAfter = 1.6
    private static let sleepAfter = 4.2
    private static let swingTime = 0.19 // paw up and down once
    private static let holdDelay = 0.35 // a button held this long keeps swinging
    private static let jumpTime = 0.55
    private static let jumpHeight = 32.0

    /// The point on screen under it.
    private(set) var position: CGPoint
    private(set) var frame = CompanionFrame()
    private var stride = 0.0
    private var idle = 0.0
    private var chasing = false
    /// Swings still to do, one per click; true uses both paws.
    private var swings: [Bool] = []
    private var swing = 0.0 // progress of the first one, 0 to 1
    private var jump = 1.0 // progress, 1 when on the ground
    /// The button that is down right now.
    var held: Click?
    private var heldFor = 0.0

    /// Can change at any time; the new body eases over from the old pose.
    var companion: Companion

    init(_ companion: Companion, position: CGPoint) {
        self.companion = companion
        self.position = position
        frame.pose = companion.stand
    }

    var asleep: Bool { frame.snoring }
    /// Only running, with nothing faster going on.
    var running: Bool { chasing && swings.isEmpty && jump >= 1 }
    /// Running, hitting or in the air: worth a full frame rate.
    var busy: Bool { chasing || !swings.isEmpty || jump < 1 }

    /// Left taps once, right hits with both paws, middle jumps.
    mutating func click(_ click: Click) {
        idle = 0
        if click == .middle {
            if jump >= 1 { jump = 0 }
            return
        }
        if swings.isEmpty { beginSwing() }
        // A short queue: fast clicking is matched, a burst does not play on long after.
        if swings.count < 3 { swings.append(click == .right) }
    }

    private mutating func beginSwing() {
        swing = 0.1 // paw already on its way up, so the hit lands at once
        frame.rightPaw = cos(frame.yaw) > 0 // the paw nearer the viewer, so the swing is never hidden
    }

    mutating func step(mouse: CGPoint, dt: TimeInterval) {
        // Work on the ground plane: screen height is foreshortened by the camera.
        let squeeze = CompanionArt.groundScale
        let dx = mouse.x - position.x, dy = (mouse.y - position.y) / squeeze
        let distance = hypot(dx, dy)
        frame.time += dt
        // Slack keeps small pointer jitter from waking it.
        if distance > Self.rest + Self.slack { chasing = true }
        if distance <= Self.rest + 1 { chasing = false }

        if distance > 8, chasing || idle < Self.sleepAfter {
            let turn = (atan2(dy, dx) - frame.yaw).remainder(dividingBy: 2 * .pi)
            frame.yaw += turn * (1 - exp(-13 * dt))
        }
        frame.impact = max(0, frame.impact - dt * 7)

        heldFor = held == nil ? 0 : heldFor + dt
        if let held, held != .middle, heldFor > Self.holdDelay, swings.isEmpty { click(held) }
        jump = min(1, jump + dt / Self.jumpTime)
        let air = min(max((jump - 0.12) / 0.76, 0), 1)
        frame.lift = 4 * air * (1 - air) * Self.jumpHeight

        if chasing {
            let move = (distance - Self.rest) * (1 - exp(-8 * dt))
            position.x += dx / distance * move
            position.y += dy / distance * move * squeeze
            idle = 0
            stride += dt / companion.strideTime
            // 0 curled up, 1 stretched out; short trips take small steps.
            let reach = 0.5 - 0.5 * cos(stride * 2 * .pi)
            let effort = min(1, 0.35 + (distance - Self.rest) / 40)
            let gallop = companion.gather.mixed(with: companion.stretch, reach)
            ease(to: companion.stand.mixed(with: gallop, effort), rate: 28, dt)
        } else if jump < 1 {
            idle = 0
            stride = 0
            // Arms go up in the air; knees bend on both ends.
            let grounded = jump < 0.15 || jump > 0.85
            ease(to: grounded ? companion.stand.crouched : companion.windUp.bothPaws, rate: 30, dt)
        } else if let both = swings.first {
            idle = 0
            stride = 0
            let before = swing
            swing += dt / Self.swingTime * (1 + 0.4 * Double(swings.count - 1)) // hurry when clicks pile up
            // First half: paw high. Second half: slam and hold for a moment.
            let down = swing >= 0.5
            if down, before < 0.5 { frame.impact = 1 }
            var target = down ? companion.strike : companion.windUp
            if sin(frame.yaw) > 0 { target.twist = -target.twist } // seen from behind, open the arm outward
            if down { target.pawLeft.x += min(max(distance, 16), Self.rest + Self.slack) - Self.rest }
            if both { target = target.bothPaws }
            ease(to: frame.rightPaw ? target.mirrored : target, rate: down ? 70 : 45, dt)
            if swing >= 1 {
                swings.removeFirst()
                if !swings.isEmpty { beginSwing() }
            }
        } else {
            idle += dt
            stride = 0
            if idle >= Self.sleepAfter {
                ease(to: companion.sleep, rate: 5, dt)
            } else {
                ease(to: idle >= Self.sitAfter ? companion.sit : companion.stand, rate: 9, dt)
            }
        }
        frame.snoring = idle > Self.sleepAfter + 0.6
        frame.toDot = CGVector(dx: mouse.x - position.x, dy: mouse.y - position.y)
    }

    private mutating func ease(to target: CompanionPose, rate: Double, _ dt: TimeInterval) {
        let ears = frame.pose.ears
        frame.pose = frame.pose.mixed(with: target, 1 - exp(-rate * dt))
        // Ears trail behind the body.
        frame.pose.ears = ears + (target.ears - ears) * (1 - exp(-min(rate, 14) * dt))
    }

    #if DEBUG
    static func selfCheck() {
        var rabbit = CompanionMotion(Rabbit.companion, position: .zero)
        let mouse = CGPoint(x: 600, y: 0)
        func run(_ seconds: Double, _ to: CGPoint) { for _ in 0..<Int(seconds * 60) { rabbit.step(mouse: to, dt: 1 / 60) } }
        run(2, mouse)
        assert(abs(600 - rabbit.position.x - rest) < 2, "rabbit stops beside the dot")
        assert(abs(rabbit.frame.yaw.remainder(dividingBy: 2 * .pi)) < 0.05, "and faces it")

        func hits(_ seconds: Double) -> Int {
            (0..<Int(seconds * 60)).reduce(0) { count, _ in
                rabbit.step(mouse: mouse, dt: 1 / 60)
                return count + (rabbit.frame.impact == 1 ? 1 : 0)
            }
        }
        rabbit.click(.left)
        assert(hits(1) == 1, "one click, one tap")
        for _ in 0..<3 { rabbit.click(.left) }
        assert(hits(1) == 3, "three clicks, three taps")
        rabbit.click(.right)
        run(0.15, mouse)
        assert(min(rabbit.frame.pose.pawLeft.x, rabbit.frame.pose.pawRight.x) > 28, "right click lands both paws")
        run(0.5, mouse)
        rabbit.held = .left
        assert(hits(1.2) >= 4, "holding keeps going")
        rabbit.held = nil
        run(0.5, mouse)
        rabbit.click(.middle)
        run(0.27, mouse)
        assert(rabbit.frame.lift > 25, "middle click jumps")
        run(0.4, mouse)
        assert(rabbit.frame.lift == 0 && hits(0.5) == 0, "and lands, without a tap")
        run(6, mouse)
        assert(rabbit.asleep && rabbit.frame.impact == 0)
        run(0.1, CGPoint(x: 602, y: 0))
        assert(rabbit.asleep, "jitter does not wake it")
        rabbit.click(.left)
        run(0.1, mouse)
        assert(!rabbit.asleep, "a click does")
        run(2, CGPoint(x: 564, y: 300))
        assert(abs(rabbit.frame.yaw.remainder(dividingBy: 2 * .pi) - .pi / 2) < 0.2, "turns to face away")
    }
    #endif
}
