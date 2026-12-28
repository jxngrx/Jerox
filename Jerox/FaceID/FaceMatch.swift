import Foundation

/// One enrolled person. Only numbers are kept, never a picture.
struct Face: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var prints: [[Float]]
    /// How open the eyes look when open and when shut, measured while adding the face.
    var openEyes: Double
    var shutEyes: Double
    /// Prints of another macOS face model cannot be compared.
    var model: Int
    var added = Date()

    var blinkLimit: Double { shutEyes + (openEyes - shutEyes) * 0.45 }
    func likeness(_ print: [Float]) -> Float { prints.map { FaceMatch.likeness($0, print) }.max() ?? 0 }
}

/// What the camera saw in one picture. Angles are in radians.
struct FaceFrame {
    var time: TimeInterval
    var print: [Float]
    var eyes: Double
    var yaw = 0.0
    var pitch = 0.0
}

/// Decides whether a known person is there and alive: the same face, without a break, with eyes open, shut, and open again.
/// A still picture never blinks. A good video of the person can still pass; a Mac camera has no depth sensor.
struct FaceMatch {
    enum Answer: Equatable { case nobody, stranger, blink, known(UUID) }

    static let limit: Float = 0.86
    /// Shut eyes change a face a little.
    static let shutLimit: Float = 0.78
    static let longestBlink = 0.8, longestGap = 0.6

    let faces: [Face]
    private var current: UUID?
    private var last = 0.0
    private var openBefore = 0, openAfter = 0
    private var shutSince: Double?
    private var openPitch = 0.0
    private var strangers = 0
    /// A face that is not enrolled was clearly seen.
    private(set) var sawStranger = false

    init(faces: [Face]) { self.faces = faces }

    static func likeness(_ a: [Float], _ b: [Float]) -> Float {
        guard a.count == b.count, !a.isEmpty else { return 0 }
        var dot: Float = 0, x: Float = 0, y: Float = 0
        for (p, q) in zip(a, b) { dot += p * q; x += p * p; y += q * q }
        return x > 0 && y > 0 ? dot / (x * y).squareRoot() : 0
    }

    mutating func add(_ frame: FaceFrame?) -> Answer {
        guard let frame else { return .nobody }
        if frame.time - last > Self.longestGap { restart() }
        last = frame.time
        guard let (face, likeness) = faces.map({ ($0, $0.likeness(frame.print)) }).max(by: { $0.1 < $1.1 }) else { return .stranger }
        let isShut = frame.eyes < face.blinkLimit
        guard likeness >= (isShut && openBefore >= 3 ? Self.shutLimit : Self.limit) else {
            restart()
            strangers += 1
            if strangers >= 12 { sawStranger = true }
            return strangers >= 12 ? .stranger : .nobody
        }
        if current != face.id { restart(); current = face.id }
        strangers = 0

        if isShut {
            // Tilting a photo also narrows the eyes, but then the head moves too.
            guard openBefore >= 3, abs(frame.pitch - openPitch) < 0.2, abs(frame.yaw) < 0.45 else { restart(); return .blink }
            if openAfter > 0 { shutSince = nil; openAfter = 0 }
            shutSince = shutSince ?? frame.time
            if frame.time - (shutSince ?? 0) > Self.longestBlink { restart() }
        } else if shutSince != nil {
            openAfter += 1
            if openAfter >= 2 { return .known(face.id) }
        } else {
            openBefore += 1
            openPitch = frame.pitch
        }
        return .blink
    }

    private mutating func restart() {
        current = nil; openBefore = 0; openAfter = 0; shutSince = nil
    }

    static func selfCheck() {
        func vector(_ angle: Float) -> [Float] { [cos(angle), sin(angle)] }
        let me = Face(name: "Me", prints: [vector(0)], openEyes: 0.3, shutEyes: 0.1, model: 1)
        /// Eyes per frame at 20 frames a second.
        func run(_ eyes: [Double], angle: (Int) -> Float = { _ in 0.1 }, pitch: (Int) -> Double = { _ in 0 }, step: Double = 0.05) -> Bool {
            var match = FaceMatch(faces: [me])
            for (i, e) in eyes.enumerated() {
                if case .known(let id) = match.add(FaceFrame(time: 100 + Double(i) * step, print: vector(angle(i)), eyes: e, pitch: pitch(i))) { return id == me.id }
            }
            return false
        }
        let open = [Double](repeating: 0.3, count: 5), shut = [0.12, 0.1, 0.12]
        req(run(open + shut + open), "a known face that blinks is let in")
        req(!run([Double](repeating: 0.3, count: 200)), "a still photo is not")
        req(!run([Double](repeating: 0.1, count: 60) + open), "nor a face with its eyes shut first")
        req(!run(open + [Double](repeating: 0.1, count: 30) + open.prefix(2)), "nor eyes that stay shut")
        req(!run(open + shut + open, angle: { _ in 1 }), "nor a stranger who blinks")
        req(!run(open + shut + open, angle: { $0 < 5 ? 0.1 : 1 }), "nor a stranger behind a photo")
        req(!run(open + shut + open.prefix(2), pitch: { (5..<8).contains($0) ? 0.6 : 0 }), "nor a photo that is tilted")
        req(!run(open + shut + open, step: 1), "nor pictures with gaps")
        var match = FaceMatch(faces: [me])
        for i in 0..<20 { _ = match.add(FaceFrame(time: 100 + Double(i) * 0.05, print: vector(1), eyes: 0.3)) }
        req(match.sawStranger, "a stranger is noticed")
        req(FaceMatch(faces: []).faces.isEmpty && likeness([1], [1, 2]) == 0, "different models never match")
    }
}

/// Collects what is needed to know a face: from the front, both sides, a nod, and three blinks.
struct FaceLesson {
    enum Step: Int, CaseIterable { case front, side, otherSide, nod, blink, done }

    private(set) var step = Step.front
    private(set) var prints: [[Float]] = []
    private(set) var isSomeoneElse = false
    private var count = 0
    private var open: [Double] = []
    private var firstSide = 0.0, frontPitch = 0.0
    private var dip: Double?
    private var dips: [Double] = []
    private static let needed: [Step: Int] = [.front: 6, .side: 4, .otherSide: 4, .nod: 4, .blink: 3]

    var progress: Double {
        let total = Self.needed.values.reduce(0, +), before = Step.allCases.prefix(step.rawValue).reduce(0) { $0 + (Self.needed[$1] ?? 0) }
        return Double(before + count) / Double(total)
    }
    var openEyes: Double { Self.middle(open) }
    var shutEyes: Double { Self.middle(dips) }

    mutating func add(_ frame: FaceFrame) {
        guard step != .done else { return }
        // Everything has to come from the person who started.
        isSomeoneElse = prints.map { FaceMatch.likeness($0, frame.print) }.max().map { $0 < 0.7 } ?? false
        guard !isSomeoneElse else { return }
        switch step {
        case .front:
            guard abs(frame.yaw) < 0.2 else { return }
            open.append(frame.eyes); frontPitch = frame.pitch
            keep(frame)
        case .side:
            guard (0.25...0.65).contains(abs(frame.yaw)) else { return }
            firstSide = frame.yaw
            keep(frame)
        case .otherSide:
            guard (0.25...0.65).contains(abs(frame.yaw)), frame.yaw * firstSide < 0 else { return }
            keep(frame)
        case .nod:
            guard abs(frame.yaw) < 0.25, abs(frame.pitch - frontPitch) > 0.12 else { return }
            keep(frame)
        case .blink:
            guard abs(frame.yaw) < 0.25 else { return }
            if frame.eyes < openEyes * 0.72 {
                dip = min(dip ?? 1, frame.eyes)
            } else if let low = dip, frame.eyes > openEyes * 0.82 {
                dips.append(low); dip = nil; count += 1
            }
        case .done: return
        }
        if count >= Self.needed[step] ?? 0 { count = 0; step = Step(rawValue: step.rawValue + 1) ?? .done }
    }

    private mutating func keep(_ frame: FaceFrame) { prints.append(frame.print); count += 1 }
    private static func middle(_ values: [Double]) -> Double { values.isEmpty ? 0 : values.sorted()[values.count / 2] }

    static func selfCheck() {
        var lesson = FaceLesson()
        func show(_ times: Int, yaw: Double = 0, pitch: Double = 0, eyes: Double = 0.3, print: [Float] = [1, 0]) {
            for _ in 0..<times { lesson.add(FaceFrame(time: 0, print: print, eyes: eyes, yaw: yaw, pitch: pitch)) }
        }
        show(6); req(lesson.step == .side, "front first")
        show(9); req(lesson.step == .side, "waits for the turn")
        show(4, yaw: 0.4); show(4, yaw: 0.4); req(lesson.step == .otherSide, "the same side does not count twice")
        show(4, yaw: -0.4, print: [0, 1]); req(lesson.step == .otherSide && lesson.isSomeoneElse, "someone else is not mixed in")
        show(4, yaw: -0.4); show(4, pitch: 0.2); req(lesson.step == .blink, "then the blinks")
        for _ in 0..<3 { show(2, eyes: 0.1); show(2) }
        req(lesson.step == .done && lesson.prints.count == 18 && lesson.progress == 1, "complete")
        req(lesson.openEyes == 0.3 && lesson.shutEyes == 0.1, "eyes measured")
    }
}
