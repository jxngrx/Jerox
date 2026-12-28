import AppKit
import simd

/// Waddles upright, slides on its belly when it has to hurry, and slaps the dot with a flipper.
enum Penguin {
    static let companion = Companion(
        stand: stand, gather: gather, stretch: stretch, strideTime: 0.45, windUp: windUp, strike: strike, sit: sit, sleep: sleep,
        crease: .rgb(0.09, 0.11, 0.18), build: build)

    private static let coat = CGColor.rgb(0.22, 0.27, 0.40)
    private static let white = CGColor.rgb(1, 0.98, 0.95)
    private static let orange = CGColor.rgb(0.98, 0.65, 0.22)
    private static let scarf = CGColor.rgb(0.87, 0.30, 0.29)

    private static let stand = CompanionPose(
        hip: Vec(0, 0, 14), chest: Vec(1, 0, 23), head: Vec(2, 0, 36),
        pawLeft: Vec(1, 17, 13), pawRight: Vec(1, -17, 13), footLeft: Vec(4, 6, 1.8), footRight: Vec(4, -6, 1.8),
        nod: 0.1)
    private static let gather = CompanionPose(
        hip: Vec(-10, 0, 13), chest: Vec(5, 0, 12.5), head: Vec(17, 0, 17),
        pawLeft: Vec(-8, 15, 11), pawRight: Vec(-8, -15, 11), footLeft: Vec(-25, 5, 5), footRight: Vec(-25, -5, 5),
        nod: 0)
    private static let stretch = CompanionPose(
        hip: Vec(-9, 0, 14.5), chest: Vec(7, 0, 14.5), head: Vec(19, 0, 20),
        pawLeft: Vec(3, 25, 12), pawRight: Vec(3, -25, 12), footLeft: Vec(-26, 6, 8), footRight: Vec(-26, -6, 8),
        nod: -0.1)
    private static let windUp = CompanionPose(
        hip: Vec(0, 0, 14), chest: Vec(-2, 0, 24), head: Vec(-1, 0, 37),
        pawLeft: Vec(-1, 25, 40), pawRight: Vec(0, -20, 18), footLeft: Vec(4, 6, 1.8), footRight: Vec(4, -6, 1.8),
        nod: 0.1, twist: 0.4)
    private static let strike = CompanionPose(
        hip: Vec(1, 0, 14), chest: Vec(9, 0, 21), head: Vec(16, 0, 30),
        pawLeft: Vec(CompanionMotion.rest - 3, 0, 3), pawRight: Vec(-6, -17, 24), footLeft: Vec(4, 6, 1.8), footRight: Vec(4, -6, 1.8),
        nod: 0.45)
    private static let sit = CompanionPose(
        hip: Vec(-2, 0, 12), chest: Vec(-1, 0, 20), head: Vec(1, 0, 32),
        pawLeft: Vec(5, 15, 9), pawRight: Vec(5, -15, 9), footLeft: Vec(14, 6.5, 4), footRight: Vec(14, -6.5, 4),
        nod: 0)
    private static let sleep = CompanionPose(
        hip: Vec(-7, 0, 11.5), chest: Vec(5, 0, 10.5), head: Vec(15, 0, 11.5),
        pawLeft: Vec(0, 16, 4), pawRight: Vec(0, -16, 4), footLeft: Vec(-21, 6, 3), footRight: Vec(-21, -6, 3),
        nod: 0.2, eyes: 0)

    private static func build(_ frame: CompanionFrame, into scene: inout CompanionScene) {
        let pose = frame.pose
        let left = Vec(0, 1, 0)
        let breath = frame.breath

        let spine = simd_normalize(pose.chest - pose.hip)
        let front = simd_normalize(Vec(spine.z, 0, -spine.x))
        scene.limb(pose.hip, 13 + breath, pose.chest, 10.5 + breath, coat)
        scene.limb(pose.chest, 9, pose.head, 8.5, coat)
        scene.limb(pose.hip - spine * 9 - front * 8, 3.5, pose.hip - spine * 11 - front * 13, 1.5, coat)
        let middle = (pose.hip + pose.chest) / 2
        scene.disc(at: middle + front * 11.5, normal: front, spine * 14, left * 9.5, white, depthOf: middle + front * 4)

        for (side, foot, flipper) in [(1.0, pose.footLeft, pose.pawLeft), (-1.0, pose.footRight, pose.pawRight)] {
            // Toes point forward when upright and trail behind when sliding.
            let upright = min(max(spine.z, 0), 1)
            let toe = simd_normalize(front * upright - spine * (1 - upright) + Vec(0, side * 0.25, 0))
            scene.limb(foot - toe * 2, 2.4, foot + toe * 4, 3.2, orange)
            for gap in [-1.2, 1.2] {
                scene.line(foot + toe * 6.4 + left * gap, foot + toe * 4 + left * gap + Vec(0, 0, 2.2), orange.shaded(0.7), depthOf: foot + toe)
            }
            let shoulder = pose.chest + left * (side * 8.5) + spine * 1.5
            scene.limb(shoulder, 3.8, flipper, 2.6, coat, crease: true)
        }

        // Scarf, with one loose end.
        let neck = pose.chest + (pose.head - pose.chest) * 0.22
        let collar = simd_normalize(pose.head - pose.chest)
        let collarFront = simd_normalize(Vec(collar.z, 0, -collar.x))
        scene.ellipsoid(neck, collarFront * 12, left * 12, collar * 3.4, scarf, crease: true)
        let knot = neck + collarFront * 8.5 + left * 7.5
        scene.limb(knot, 2.8, knot + collarFront * 1.5 + left * 1.5 - collar * 7, 2.8, scarf, crease: true)

        let ahead = Vec(cos(pose.nod), 0, -sin(pose.nod))
        let up = Vec(sin(pose.nod), 0, cos(pose.nod))
        func local(_ x: Double, _ y: Double, _ z: Double) -> Vec { ahead * x + left * y + up * z }
        let skull = pose.head
        scene.ellipsoid(skull, ahead * 11.5, left * 12, up * 11, coat, crease: true)
        for side in [1.0, -1.0] {
            let cheek = simd_normalize(local(0.84, side * 0.48, -0.06))
            let across = simd_normalize(simd_cross(up, cheek))
            scene.disc(at: skull + cheek * 11, normal: cheek, across * 6, simd_cross(cheek, across) * 7, white, depthOf: skull)
        }
        scene.eyes(on: skull, ahead: ahead, up: up, radius: 11.4, gaze: Vec(0.84, 0.52, 0.12), open: frame.eyesOpen,
                   rim: white, depthOf: skull)
        for side in [1.0, -1.0] {
            let cheek = simd_normalize(local(0.74, side * 0.6, -0.32))
            scene.disc(at: skull + cheek * 11.3, normal: cheek, simd_normalize(simd_cross(up, cheek)) * 2.4, up * 1.6,
                       CompanionArt.pink.copy(alpha: 0.55) ?? CompanionArt.pink, depthOf: skull)
        }
        let beak = skull + local(10, 0, -2.5)
        scene.limb(beak, 3.4, beak + ahead * 6 - up * 0.8, 0.9, orange, crease: true)
    }
}
