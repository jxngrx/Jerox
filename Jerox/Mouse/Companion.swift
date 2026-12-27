import AppKit
import simd

typealias Vec = SIMD3<Double>

/// Joint positions of a companion in its own space: x forward, y to its left, z up, feet on z = 0.
/// Every pose is just numbers, so any two blend into each other.
struct CompanionPose {
    var hip = Vec(-9, 0, 13)
    var chest = Vec(5, 0, 12.5)
    var head = Vec(12, 0, 23)
    var pawLeft = Vec(12, 5.5, 2.5)
    var pawRight = Vec(12, -5.5, 2.5)
    var footLeft = Vec(-6, 8, 2.5)
    var footRight = Vec(-6, -8, 2.5)
    var nod = 0.15 // head tilt, down is positive
    var ears = 0.2 // 0 upright, 1.5 flat along the back
    var eyes = 1.0 // 0 closed
    var tail = Vec.zero // for long tails: starting rise, rise per joint, sideways bend per joint (radians)
    var grip = 0.0 // for tools: turn from the arm's direction, radians
    var twist = 0.0 // body turned away from the dot, radians, counterclockwise

    func mixed(with other: CompanionPose, _ t: Double) -> CompanionPose {
        func mix(_ a: Vec, _ b: Vec) -> Vec { a + (b - a) * t }
        func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * t }
        return CompanionPose(
            hip: mix(hip, other.hip), chest: mix(chest, other.chest), head: mix(head, other.head),
            pawLeft: mix(pawLeft, other.pawLeft), pawRight: mix(pawRight, other.pawRight),
            footLeft: mix(footLeft, other.footLeft), footRight: mix(footRight, other.footRight),
            nod: mix(nod, other.nod), ears: mix(ears, other.ears), eyes: mix(eyes, other.eyes),
            tail: mix(tail, other.tail), grip: mix(grip, other.grip), twist: mix(twist, other.twist))
    }

    /// A strike pose turned into a two-handed one: the right paw copies the left.
    var bothPaws: CompanionPose {
        var pose = self
        pose.pawLeft.y = max(pose.pawLeft.y, 3.5)
        pose.pawRight = pose.pawLeft * Vec(1, -1, 1)
        pose.twist = 0
        return pose
    }

    /// Knees bent, before a jump and on landing.
    var crouched: CompanionPose {
        var pose = self
        pose.hip.z *= 0.75
        pose.chest.z *= 0.75
        pose.head.z *= 0.8
        return pose
    }

    func raised(by height: Double) -> CompanionPose {
        var pose = self
        for joint in [\CompanionPose.hip, \.chest, \.head, \.pawLeft, \.pawRight, \.footLeft, \.footRight] {
            pose[keyPath: joint].z += height
        }
        return pose
    }

    /// The same pose with left and right swapped.
    var mirrored: CompanionPose {
        let flip = Vec(1, -1, 1)
        return CompanionPose(
            hip: hip * flip, chest: chest * flip, head: head * flip,
            pawLeft: pawRight * flip, pawRight: pawLeft * flip, footLeft: footRight * flip, footRight: footLeft * flip,
            nod: nod, ears: ears, eyes: eyes, tail: tail * Vec(1, 1, -1), grip: grip, twist: -twist)
    }
}

/// Everything one frame of a companion depends on.
struct CompanionFrame {
    var pose = CompanionPose()
    var yaw = -2.2 // direction it faces on the ground, counterclockwise from screen right
    var toDot = CGVector(dx: -22, dy: -18) // on screen, from the point under it
    var lift = 0.0 // height above the ground while jumping
    var impact = 0.0 // 1 the moment the paw lands, fading to 0
    var rightPaw = false // which one it strikes with
    var snoring = false
    var time: TimeInterval = 1 // blinks at 0; start with open eyes

    var breath: Double { snoring ? sin(time * 2.2) * 0.5 : 0 }
    var eyesOpen: Double { time.truncatingRemainder(dividingBy: 3.4) < 0.12 ? 0 : pose.eyes }
}

/// One character: its key poses and how to build its body from a pose.
struct Companion {
    var stand: CompanionPose
    /// The run swings between these two.
    var gather: CompanionPose
    var stretch: CompanionPose
    var strideTime = 0.3
    /// Strikes are authored for the left paw, with the dot `CompanionMotion.rest` ahead.
    var windUp: CompanionPose
    var strike: CompanionPose
    var sit: CompanionPose
    var sleep: CompanionPose
    var crease: CGColor
    var build: (CompanionFrame, inout CompanionScene) -> Void
}
