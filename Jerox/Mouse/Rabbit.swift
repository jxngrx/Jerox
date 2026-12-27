import AppKit
import simd

enum Rabbit {
    static let companion = Companion(
        stand: CompanionPose(), gather: gather, stretch: stretch, windUp: windUp, strike: strike, sit: sit, sleep: sleep,
        crease: furShade, build: build)

    private static let fur = CGColor.rgb(0.61, 0.43, 0.32)
    private static let furShade = CGColor.rgb(0.42, 0.27, 0.19)
    private static let belly = CompanionArt.belly
    private static let pink = CompanionArt.pink

    private static let gather = CompanionPose(
        hip: Vec(-5, 0, 16), chest: Vec(5, 0, 14), head: Vec(12, 0, 21),
        pawLeft: Vec(6, 5, 3), pawRight: Vec(4, -5, 3), footLeft: Vec(4, 8, 3), footRight: Vec(2, -8, 3),
        nod: 0.35, ears: 0.35)
    private static let stretch = CompanionPose(
        hip: Vec(-13, 0, 17), chest: Vec(8, 0, 19), head: Vec(19, 0, 27),
        pawLeft: Vec(29, 5, 12), pawRight: Vec(26, -5, 10), footLeft: Vec(-29, 7, 9), footRight: Vec(-26, -7, 7),
        nod: -0.1, ears: 1.15)
    private static let windUp = CompanionPose(
        hip: Vec(-6, 0, 13), chest: Vec(0, 0, 23), head: Vec(5, 0, 34),
        pawLeft: Vec(-5, 22, 43), pawRight: Vec(12, -6, 13), footLeft: Vec(3, 8, 2.5), footRight: Vec(3, -8, 2.5),
        nod: 0.2, ears: 0.05, twist: 0.45)
    private static let strike = CompanionPose(
        hip: Vec(-4, 0, 16), chest: Vec(12, 0, 14), head: Vec(18, 0, 23),
        pawLeft: Vec(CompanionMotion.rest - 3, 0, 3), pawRight: Vec(17, -6, 2.5), footLeft: Vec(-4, 8, 2.5), footRight: Vec(-4, -8, 2.5),
        nod: 0.4, ears: 0.45)
    private static let sit = CompanionPose(
        hip: Vec(-5, 0, 13), chest: Vec(0, 0, 25), head: Vec(4, 0, 38),
        pawLeft: Vec(10, 4, 21), pawRight: Vec(10, -4, 21), footLeft: Vec(6, 8, 2.5), footRight: Vec(6, -8, 2.5),
        nod: 0, ears: 0)
    private static let sleep = CompanionPose(
        hip: Vec(-6, 0, 11), chest: Vec(4, 0, 9.5), head: Vec(11, 0, 11),
        pawLeft: Vec(14, 6, 2.5), pawRight: Vec(14, -6, 2.5), footLeft: Vec(1, 9, 2.5), footRight: Vec(1, -9, 2.5),
        nod: 0.25, ears: 1.45, eyes: 0)

    private static func build(_ frame: CompanionFrame, into scene: inout CompanionScene) {
        let pose = frame.pose
        let left = Vec(0, 1, 0)
        let breath = frame.breath

        // Torso, neck and tail.
        let spine = simd_normalize(pose.chest - pose.hip)
        let front = Vec(spine.z, 0, -spine.x) // belly side of the torso
        scene.limb(pose.hip, 12.5 + breath, pose.chest, 10 + breath, fur)
        scene.limb(pose.chest, 9, pose.head, 9, fur)
        scene.ball(pose.hip - spine * 11.5 - front * 3, 4.3, belly)

        // Bib: under the body while on all fours, in view once it rears up.
        scene.disc(at: pose.chest - spine * 5 + front * 10.5, normal: front, spine * 11, left * 8, belly,
                   depthOf: pose.chest + front * 5)

        for (side, foot, paw) in [(1.0, pose.footLeft, pose.pawLeft), (-1.0, pose.footRight, pose.pawRight)] {
            // Hind leg: round haunch, then a long foot with toes.
            let haunch = pose.hip + Vec(0, side * 6, -3)
            scene.ball(haunch, 9, fur, crease: true)
            scene.limb(haunch, 6, foot, 3.4, fur)
            let toe = foot + Vec(5, side * 0.6, 0)
            scene.limb(foot, 3.3, toe, 3, fur)
            for gap in [-1.0, 1.0] {
                scene.line(toe + Vec(2.6, gap, 1.4), toe + Vec(1.2, gap, 2.8), furShade, depthOf: toe)
            }
            // Front leg.
            let shoulder = pose.chest + Vec(2, side * 6, -2)
            scene.limb(shoulder, 4.8, paw, 3.7, fur, crease: true)
            for gap in [-1.0, 1.0] {
                scene.line(paw + Vec(3, gap, 0.8), paw + Vec(1.8, gap, 2.8), furShade, depthOf: paw)
            }
        }

        // Head: skull and snout share one tilted frame.
        let ahead = Vec(cos(pose.nod), 0, -sin(pose.nod))
        let up = Vec(sin(pose.nod), 0, cos(pose.nod))
        func local(_ x: Double, _ y: Double, _ z: Double) -> Vec { ahead * x + left * y + up * z }
        let skull = pose.head
        let snout = skull + local(6, 0, -3.5)
        scene.ellipsoid(skull, ahead * 12, left * 12.5, up * 11.5, fur, crease: true)
        scene.ellipsoid(snout, ahead * 7, left * 8.5, up * 6.5, fur)

        for side in [1.0, -1.0] {
            // Ears lean outward and fold back from their base.
            let lean = pose.ears + side * 0.03
            let along = simd_normalize(up * cos(lean) - ahead * sin(lean) + left * (side * 0.24))
            // The pink side looks forward and a little outward.
            let outward = simd_normalize(ahead + left * (side * 0.6))
            let across = simd_normalize(simd_cross(along, outward))
            let open = simd_cross(across, along)
            let ear = skull + local(-1, side * 5.6, 8.5) + along * 11
            scene.ellipsoid(ear, along * 13, across * 4.5, open * 2.2, fur)
            scene.disc(at: ear + open * 2, normal: open, along * 9.8, across * 2.5, pink, depthOf: ear)
        }

        // Face, in paint order on top of the head.
        let face = scene.nearer(skull, snout)
        scene.disc(at: snout + local(4.6, 0, -1), normal: simd_normalize(local(1, 0, -0.1)), left * 8, up * 4.6, belly, depthOf: face)
        for side in [1.0, -1.0] {
            let cheek = simd_normalize(local(0.62, side * 0.78, -0.35))
            scene.disc(at: skull + cheek * 11.6, normal: cheek, simd_normalize(simd_cross(up, cheek)) * 3, up * 1.9,
                       pink.copy(alpha: 0.45) ?? pink, depthOf: face)
        }
        scene.eyes(on: skull, ahead: ahead, up: up, radius: 11.8, open: frame.eyesOpen, rim: belly, depthOf: face)
        let nose = snout + local(6.8, 0, 1.4)
        scene.disc(at: nose, normal: simd_normalize(local(1, 0, 0.4)), left * 1.7, up * 1.2, furShade, depthOf: face)
        for side in [1.0, -1.0] {
            scene.arc(nose - up * 1.2, nose + local(0, side * 0.8, -3.2), nose + local(-0.6, side * 2.4, -2.2), furShade,
                      normal: ahead, width: 0.7, depthOf: face)
        }
    }
}
