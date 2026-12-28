import AppKit
import simd

/// An orange tabby that swipes at the dot.
enum Cat {
    static let companion = Companion(
        stand: stand, gather: gather, stretch: stretch, strideTime: 0.34, windUp: windUp, strike: strike, sit: sit, sleep: sleep,
        crease: stripe, build: build)

    private static let fur = CGColor.rgb(0.95, 0.66, 0.36)
    private static let stripe = CGColor.rgb(0.76, 0.42, 0.18)
    private static let white = CGColor.rgb(1, 0.96, 0.90)
    private static let iris = CGColor.rgb(0.52, 0.72, 0.36)
    private static let pink = CompanionArt.pink

    private static let stand = CompanionPose(
        hip: Vec(-11, 0, 14.5), chest: Vec(5, 0, 14.5), head: Vec(13, 0, 25),
        pawLeft: Vec(8, 4.5, 2.5), pawRight: Vec(8, -4.5, 2.5), footLeft: Vec(-12, 5.5, 2.5), footRight: Vec(-12, -5.5, 2.5),
        nod: 0.12, ears: 0, tail: Vec(0.7, 0.22, 0.05))
    private static let gather = CompanionPose(
        hip: Vec(-8, 0, 17), chest: Vec(4, 0, 15), head: Vec(13, 0, 23),
        pawLeft: Vec(1, 4.5, 3), pawRight: Vec(-1, -4.5, 3), footLeft: Vec(3, 6, 3), footRight: Vec(1, -6, 3),
        nod: 0.2, ears: 0.3, tail: Vec(0.1, 0.12, 0))
    private static let stretch = CompanionPose(
        hip: Vec(-14, 0, 17), chest: Vec(8, 0, 18), head: Vec(19, 0, 25),
        pawLeft: Vec(29, 4.5, 11), pawRight: Vec(26, -4.5, 9), footLeft: Vec(-32, 5, 9), footRight: Vec(-29, -5, 7),
        nod: 0, ears: 0.6, tail: Vec(0.35, -0.12, 0))
    private static let windUp = CompanionPose(
        hip: Vec(-7, 0, 12), chest: Vec(0, 0, 22), head: Vec(6, 0, 33),
        pawLeft: Vec(4, 23, 36), pawRight: Vec(9, -4.5, 2.5), footLeft: Vec(0, 8, 2.5), footRight: Vec(0, -8, 2.5),
        nod: 0.2, ears: 0.1, tail: Vec(0.1, 0.12, 0.4), twist: 0.4)
    /// Lands past the dot, so the paw rakes across it.
    private static let strike = CompanionPose(
        hip: Vec(-7, 0, 14), chest: Vec(9, 0, 14), head: Vec(16, 0, 23),
        pawLeft: Vec(CompanionMotion.rest - 3, -2, 3), pawRight: Vec(13, -5, 2.5), footLeft: Vec(-6, 7, 2.5), footRight: Vec(-6, -7, 2.5),
        nod: 0.35, ears: 0.55, tail: Vec(0.2, 0.1, 0.35))
    private static let sit = CompanionPose(
        hip: Vec(-6, 0, 11), chest: Vec(1, 0, 22), head: Vec(5, 0, 34),
        pawLeft: Vec(9, 3.5, 2.5), pawRight: Vec(9, -3.5, 2.5), footLeft: Vec(1, 8.5, 2.5), footRight: Vec(1, -8.5, 2.5),
        nod: 0.05, ears: 0, tail: Vec(-0.25, 0.05, 0.42))
    /// Curled up with the tail around the front.
    private static let sleep = CompanionPose(
        hip: Vec(-6, 0, 9.5), chest: Vec(4, 0, 8.5), head: Vec(10, 2, 10.5),
        pawLeft: Vec(13, 5, 2.5), pawRight: Vec(12, -6, 2.5), footLeft: Vec(1, 8, 2.5), footRight: Vec(1, -8, 2.5),
        nod: 0.3, ears: 0.5, eyes: 0, tail: Vec(-0.25, 0.04, 0.5))

    private static func build(_ frame: CompanionFrame, into scene: inout CompanionScene) {
        let pose = frame.pose
        let left = Vec(0, 1, 0)
        let breath = frame.breath

        let spine = simd_normalize(pose.chest - pose.hip)
        let front = simd_normalize(Vec(spine.z, 0, -spine.x))
        scene.limb(pose.hip, 10 + breath, pose.chest, 8.8 + breath, fur)
        scene.limb(pose.chest, 7.5, pose.head, 8, fur)
        scene.disc(at: pose.chest - spine * 3 + front * 9, normal: front, spine * 10, left * 6.5, white, depthOf: pose.chest + front * 5)
        // Tabby bands over the back.
        let middle = (pose.hip + pose.chest) / 2
        for along in [-0.55, 0.0, 0.55] {
            let spot = middle + (pose.chest - pose.hip) * along
            for side in [1.0, -1.0] {
                let out = simd_normalize(left * (side * 0.75) - front)
                scene.disc(at: spot + out * 9.4, normal: out, spine * 1.1, simd_cross(out, spine) * 5.5, stripe, depthOf: middle)
            }
        }

        // Tail: a chain of joints that bends and sways.
        var joint = pose.hip - spine * 8 - front * 2
        var rise = pose.tail.x, bend = Double.pi
        for index in 0..<7 {
            let sway = frame.snoring ? 0 : sin(frame.time * 3 - Double(index) * 0.6) * 0.09
            let next = joint + Vec(cos(rise) * cos(bend), cos(rise) * sin(bend), sin(rise)) * 5.5
            let end = Vec(next.x, next.y, max(next.z, 2.8))
            scene.limb(joint, 3.2, end, index == 6 ? 2.6 : 3.1, index == 6 ? white : index % 2 == 1 ? stripe : fur)
            joint = end
            rise += pose.tail.y
            bend += pose.tail.z + sway
        }

        for (side, foot, paw) in [(1.0, pose.footLeft, pose.pawLeft), (-1.0, pose.footRight, pose.pawRight)] {
            let haunch = pose.hip + Vec(1, side * 5, -2)
            scene.ball(haunch, 7.2, fur, crease: true)
            scene.limb(haunch, 5, foot, 3, fur)
            scene.limb(foot, 3, foot + Vec(3.5, 0, 0), 2.9, white)
            let shoulder = pose.chest + Vec(1.5, side * 4.8, -1)
            scene.limb(shoulder, 4.2, paw, 3.2, fur, crease: true)
            scene.ball(paw + Vec(0.8, 0, 0), 3.5, white)
            for gap in [-1.1, 1.1] {
                scene.line(paw + Vec(4, gap, 0.6), paw + Vec(2.8, gap, 2.6), stripe, depthOf: paw + Vec(1, 0, 0))
            }
        }

        let ahead = Vec(cos(pose.nod), 0, -sin(pose.nod))
        let up = Vec(sin(pose.nod), 0, cos(pose.nod))
        func local(_ x: Double, _ y: Double, _ z: Double) -> Vec { ahead * x + left * y + up * z }
        let skull = pose.head
        let snout = skull + local(7, 0, -4)
        scene.ellipsoid(skull, ahead * 11.5, left * 13.5, up * 11, fur, crease: true)
        scene.ellipsoid(snout, ahead * 5.5, left * 6.5, up * 4.8, white)

        for side in [1.0, -1.0] {
            // Pointed ears that flatten sideways and back.
            let along = simd_normalize(local(-pose.ears * 0.8, side * (0.42 + pose.ears * 0.6), 1))
            let base = skull + local(-0.5, side * 7.2, 6.5)
            let outward = simd_normalize(ahead + left * (side * 0.35))
            let across = simd_normalize(simd_cross(along, outward))
            let open = simd_cross(across, along)
            let tip = base + along * 12.5
            scene.limb(base, 5.2, tip, 1.1, fur)
            let inner = base + open * 4
            scene.patch([inner - across * 3 + along * 2.5, inner + across * 3 + along * 2.5, tip - along * 2 + open], normal: open, pink,
                        depthOf: (base + tip) / 2)
        }

        let face = scene.nearer(skull, snout)
        // Forehead marks.
        for (y, long) in [(-3.6, 2.4), (0.0, 3.4), (3.6, 2.4)] {
            let out = simd_normalize(local(0.6, y / 11, 0.8))
            let around = simd_normalize(simd_cross(left, out))
            scene.disc(at: skull + out * 11.2, normal: out, around * long, left * 0.9, stripe, depthOf: face)
        }
        scene.eyes(on: skull, ahead: ahead, up: up, radius: 12, gaze: Vec(0.84, 0.54, 0.14), open: frame.eyesOpen,
                   rim: white, iris: iris, depthOf: face)
        let nose = snout + local(5.2, 0, 1.8)
        scene.disc(at: nose, normal: simd_normalize(local(1, 0, 0.4)), left * 1.7, up * 1.1, pink.shaded(0.85), depthOf: face)
        for side in [1.0, -1.0] {
            scene.arc(nose - up * 1, nose + local(0, side * 0.9, -3.2), nose + local(-0.5, side * 2.6, -2), stripe.shaded(0.6),
                      normal: ahead, width: 0.8, depthOf: face)
            for tilt in [-0.8, 0.8] {
                let root = skull + local(8, side * 8.2, -3 + tilt)
                scene.arc(root, root + local(0, side * 2, tilt * 0.5), root + local(-1, side * 4.2, tilt * 1.4), stripe.shaded(0.8),
                          normal: simd_normalize(local(0.8, side * 0.6, 0)), width: 0.6, depthOf: face)
            }
        }
    }
}
