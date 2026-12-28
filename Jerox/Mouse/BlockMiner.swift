import AppKit
import simd

/// A little block-built dwarf with a hard hat, a big beard and a pickaxe.
enum BlockMiner {
    static let companion = Companion(
        stand: stand, gather: gather, stretch: stretch, strideTime: 0.42, windUp: windUp, strike: strike, sit: sit, sleep: sleep,
        crease: .rgb(0.2, 0.15, 0.1), build: build)

    private static let skin = CGColor.rgb(0.95, 0.76, 0.62)
    private static let beard = CGColor.rgb(0.84, 0.40, 0.18)
    private static let shirt = CGColor.rgb(0.36, 0.56, 0.38)
    private static let overalls = CGColor.rgb(0.45, 0.34, 0.27)
    private static let boot = CGColor.rgb(0.27, 0.22, 0.21)
    private static let hat = CGColor.rgb(1, 0.79, 0.22)
    private static let lamp = CGColor.rgb(1, 0.98, 0.82)
    private static let wood = CGColor.rgb(0.62, 0.44, 0.27)
    private static let steel = CGColor.rgb(0.66, 0.71, 0.78)

    // Paws are hands here. The pickaxe is held at `grip` from the forearm.
    private static let stand = CompanionPose(
        hip: Vec(0, 0, 11), chest: Vec(0, 0, 24), head: Vec(1, 0, 35),
        pawLeft: Vec(5, 11, 14), pawRight: Vec(3, -11, 13), footLeft: Vec(0, 4, 0), footRight: Vec(0, -4, 0),
        nod: 0, grip: 1.9)
    private static let gather = CompanionPose(
        hip: Vec(0, 0, 12), chest: Vec(4, 0, 25), head: Vec(6, 0, 36),
        pawLeft: Vec(-6, 11, 16), pawRight: Vec(15, -11, 20), footLeft: Vec(10, 4, 3), footRight: Vec(-11, -4, 4),
        nod: 0.05, grip: 1.9)
    private static let stretch = CompanionPose(
        hip: Vec(0, 0, 12), chest: Vec(4, 0, 25), head: Vec(6, 0, 36),
        pawLeft: Vec(15, 11, 20), pawRight: Vec(-6, -11, 16), footLeft: Vec(-11, 4, 4), footRight: Vec(10, -4, 3),
        nod: 0.05, grip: 1.5)
    private static let windUp = CompanionPose(
        hip: Vec(-1, 0, 11), chest: Vec(-3, 0, 24), head: Vec(-2, 0, 35),
        pawLeft: Vec(-2, 14, 39), pawRight: Vec(7, -11, 20), footLeft: Vec(3, 5, 0), footRight: Vec(-4, -5, 0),
        nod: -0.05, grip: 0.7, twist: 0.35)
    private static let strike = CompanionPose(
        hip: Vec(0, 0, 10), chest: Vec(6, 0, 21), head: Vec(11, 0, 31),
        pawLeft: Vec(CompanionMotion.rest - 18, 5, 12), pawRight: Vec(-3, -11, 14), footLeft: Vec(4, 5, 0), footRight: Vec(-6, -5, 0),
        nod: 0.35, grip: 0.15)
    private static let sit = CompanionPose(
        hip: Vec(-4, 0, 4), chest: Vec(-4, 0, 17), head: Vec(-3, 0, 28),
        pawLeft: Vec(4, 11, 8), pawRight: Vec(3, -10, 7), footLeft: Vec(12, 4.5, 3), footRight: Vec(12, -4.5, 3),
        nod: 0, grip: 2.0)
    private static let sleep = CompanionPose(
        hip: Vec(-4, 0, 4), chest: Vec(-2, 0, 16), head: Vec(2, 0, 25),
        pawLeft: Vec(4, 10, 4), pawRight: Vec(4, -10, 4), footLeft: Vec(12, 5.5, 3), footRight: Vec(12, -5.5, 3),
        nod: 0.45, eyes: 0, grip: 1.3)

    private static func build(_ frame: CompanionFrame, into scene: inout CompanionScene) {
        let pose = frame.pose
        let left = Vec(0, 1, 0)

        // Torso: overalls below, shirt above, bib and straps on the front.
        let spine = simd_normalize(pose.chest - pose.hip)
        let front = simd_normalize(Vec(spine.z, 0, -spine.x))
        let waist = pose.hip + (pose.chest - pose.hip) * 0.45
        scene.box((pose.hip + waist) / 2, front * 5.5, left * 8, (waist - pose.hip) / 2, overalls)
        scene.box((waist + pose.chest) / 2, front * 5.5, left * 8, (pose.chest - waist) / 2 + spine * frame.breath * 0.5, shirt)
        func panel(_ center: Vec, _ normal: Vec, _ u: Vec, _ v: Vec, _ color: CGColor, depthOf owner: Vec) {
            scene.patch([center - u - v, center + u - v, center + u + v, center - u + v], normal: normal, color, depthOf: owner)
        }
        let upper = (waist + pose.chest) / 2
        for face in [1.0, -1.0] {
            for side in [1.0, -1.0] {
                panel(upper + front * (5.6 * face) + left * (side * 4.8), front * face, left * 1.3, (pose.chest - waist) / 2, overalls, depthOf: upper)
            }
        }
        panel(upper + front * 5.6 - spine * 1.2, front, left * 4.6, spine * 2.4, overalls.shaded(1.08), depthOf: upper)

        for (side, foot, hand) in [(1.0, pose.footLeft, pose.pawLeft), (-1.0, pose.footRight, pose.pawRight)] {
            let hip = pose.hip + left * (side * 4)
            let ankle = foot + (hip - foot) * 0.35
            scene.beam(ankle, hip, SIMD2(3.9, 3.9), overalls)
            scene.beam(foot, ankle, SIMD2(4.3, 4.1), boot)
            let shoulder = pose.chest + left * (side * 11) - spine * 2.5
            let cuff = shoulder + (hand - shoulder) * 0.6
            scene.beam(cuff, shoulder + simd_normalize(shoulder - hand) * 2, SIMD2(3.4, 3.2), shirt)
            scene.beam(hand, cuff, SIMD2(3.1, 2.9), skin)

            guard (side < 0) == frame.rightPaw else { continue }
            // Pickaxe, swung in the plane of the arm.
            let arm = simd_normalize(hand - shoulder)
            let flat = simd_normalize(Vec(arm.x, 0, arm.z))
            let lifted = Vec(-flat.z, 0, flat.x) // a quarter turn from down toward forward
            let shaft = flat * cos(pose.grip) + lifted * sin(pose.grip)
            let across = Vec(shaft.z, 0, -shaft.x)
            let top = hand + shaft * 15
            scene.beam(hand - shaft * 4, top, SIMD2(1.2, 1.2), wood)
            scene.box(top, across * 4, left * 1.8, shaft * 1.8, steel)
            for end in [1.0, -1.0] {
                scene.box(top + across * (end * 6.3) - shaft * 1.4, across * 2.6, left * 1.4, shaft * 1.4, steel.shaded(0.92))
            }
        }

        // Head: skin cube, beard and hat.
        let ahead = Vec(cos(pose.nod), 0, -sin(pose.nod))
        let up = Vec(sin(pose.nod), 0, cos(pose.nod))
        func local(_ x: Double, _ y: Double, _ z: Double) -> Vec { ahead * x + left * y + up * z }
        let skull = pose.head
        scene.box(skull, ahead * 9, left * 10, up * 9, skin)
        // Hair behind and beside the face.
        panel(skull - ahead * 9.1, -ahead, left * 10, up * 9, beard, depthOf: skull)
        for side in [1.0, -1.0] {
            panel(skull + local(-3.5, side * 10.1, 0), left * side, ahead * 5.5, up * 9, beard, depthOf: skull)
            panel(skull + local(5, side * 10.1, -5.5), left * side, ahead * 4, up * 3.5, beard, depthOf: skull)
        }
        for side in [1.0, -1.0] {
            let eye = skull + local(9.1, side * 4.6, 1)
            if frame.eyesOpen > 0.3 {
                panel(eye, ahead, left * 2.2, up * 2.6, .white, depthOf: skull)
                panel(eye - left * (side * 0.6), ahead, left * 1.6, up * 2.6, CompanionArt.ink, depthOf: skull)
                panel(eye + local(0, -side * 0.6 + 0.6, 1.4), ahead, left * 0.6, up * 0.8, .white, depthOf: skull)
            } else {
                panel(eye - up * 1.2, ahead, left * 2.2, up * 0.6, CompanionArt.ink, depthOf: skull)
            }
            panel(eye + up * 3.7, ahead, left * 2.5, up * 0.8, beard.shaded(0.8), depthOf: skull)
        }
        let chin = skull + local(9.6, 0, -7)
        scene.box(chin, ahead * 2.2, left * 8.5, up * 4.2, beard)
        scene.box(skull + local(10.4, 0, -1.6), ahead * 1.8, left * 2, up * 1.7, skin.shaded(0.94))
        panel(chin + local(2.3, 0, 1.8), ahead, left * 2.4, up * 0.8, boot, depthOf: chin)

        let brim = skull + up * 8.6
        scene.box(brim + ahead * 1.5, ahead * 12, left * 11.2, up * 1.1, hat)
        scene.box(brim + up * 4.2, ahead * 8.6, left * 9.2, up * 3.4, hat)
        let light = brim + local(9.4, 0, 4)
        scene.box(light, ahead * 1.4, left * 2.8, up * 2.4, boot)
        panel(light + ahead * 1.5, ahead, left * 2, up * 1.7, lamp, depthOf: light)
    }
}
