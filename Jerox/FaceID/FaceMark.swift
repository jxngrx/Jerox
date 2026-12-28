import SwiftUI

/// The Face ID drawing: a face that looks around, blinks when you should, and turns into a circle with a tick.
struct FaceMark: View {
    var phase: FaceID.Phase
    static let blue = Color(red: 0.25, green: 0.6, blue: 1)

    @State private var closed: CGFloat = 0
    @State private var spin = 0.0
    @State private var tick: CGFloat = 0

    private var isKnown: Bool { if case .known = phase { true } else { false } }
    private var isFailed: Bool { if case .failed = phase { true } else { false } }
    private var isStill: Bool { !phase.isScanning || MotionTokens.shouldReduceMotion }

    var body: some View {
        let line = StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round)
        let swap = isKnown ? Animation.linear(duration: 0.05).delay(0.14) : nil
        ZStack {
            TimelineView(.animation(minimumInterval: 1 / 30, paused: isStill)) { time in
                let now = time.date.timeIntervalSinceReferenceDate
                FaceFeatures(turn: isStill || phase == .blink ? 0 : sin(now * 2.6), eyes: !isStill && phase == .blink && now.truncatingRemainder(dividingBy: 1.1) < 0.2 ? 0.1 : 1)
                    .stroke(style: line)
            }
            .opacity(1 - closed)
            FaceCorners(closed: closed).stroke(style: line)
                .animation(swap) { $0.opacity(spin > 0 ? 0 : 1) }
            // Three rings start and end as one circle and tumble in between.
            ForEach(0..<3, id: \.self) { ring in
                TumblingRing(turn: spin, axis: [.degrees(10), .degrees(75), .degrees(-45)][ring]).stroke(style: line)
                    .animation(swap) { $0.opacity(spin == 0 ? 0 : ring == 0 ? 1 : 0.45) }
            }
            Tick().trim(from: 0, to: tick).stroke(style: line)
        }
        .foregroundStyle(isFailed ? JeroxInk.danger : Self.blue)
        .onChange(of: isKnown, initial: true) { _, known in
            guard known, !MotionTokens.shouldReduceMotion else {
                (closed, spin, tick) = known ? (1, 0, 1) : (0, 0, 0)
                return
            }
            withAnimation(.easeIn(duration: 0.14)) { closed = 1 }
            withAnimation(.easeInOut(duration: 0.6).delay(0.14)) { spin = 1 }
            withAnimation(.easeOut(duration: 0.25).delay(0.7)) { tick = 1 }
        }
        .accessibilityHidden(true)
    }
}

/// Four corners that grow together into a circle.
private struct FaceCorners: Shape {
    var closed: CGFloat
    var animatableData: CGFloat { get { closed } set { closed = newValue } }

    func path(in rect: CGRect) -> Path {
        let half = min(rect.width, rect.height) / 2, radius = half * (0.5 + 0.5 * closed), leg = half * 0.12 + (half - radius - half * 0.12) * closed
        var corner = Path()
        corner.move(to: CGPoint(x: -half, y: -half + radius + leg))
        corner.addArc(tangent1End: CGPoint(x: -half, y: -half), tangent2End: CGPoint(x: 0, y: -half), radius: radius)
        corner.addLine(to: CGPoint(x: -half + radius + leg, y: -half))
        var all = Path()
        for quarter in 0..<4 {
            all.addPath(corner, transform: CGAffineTransform(translationX: rect.midX, y: rect.midY).rotated(by: .pi / 2 * CGFloat(quarter)))
        }
        return all
    }
}

/// A circle that turns once around an axis in its own plane; seen from the front that is an ellipse.
private struct TumblingRing: Shape {
    var turn: Double
    var axis: Angle
    var animatableData: Double { get { turn } set { turn = newValue } }

    func path(in rect: CGRect) -> Path {
        let half = min(rect.width, rect.height) / 2, width = half * abs(cos(turn * 2 * .pi))
        return Path(ellipseIn: CGRect(x: -width, y: -half, width: width * 2, height: half * 2))
            .applying(CGAffineTransform(translationX: rect.midX, y: rect.midY).rotated(by: axis.radians))
    }
}

/// Eyes, nose and mouth. `turn` goes from -1 (left) to 1 (right); the nose is nearest, so it moves most.
private struct FaceFeatures: Shape {
    var turn: CGFloat
    var eyes: CGFloat

    func path(in rect: CGRect) -> Path {
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height) }
        var path = Path()
        for x in [0.33, 0.67] {
            let x = x + turn * 0.07
            path.move(to: at(x, 0.36 - 0.06 * eyes))
            path.addLine(to: at(x, 0.36 + 0.06 * eyes))
        }
        let nose = 0.52 + turn * 0.13
        path.move(to: at(nose, 0.32))
        path.addLine(to: at(nose - 0.05, 0.57))
        path.addLine(to: at(nose + 0.02, 0.57))
        let mouth = 0.5 + turn * 0.05
        path.move(to: at(mouth - 0.2, 0.7))
        path.addQuadCurve(to: at(mouth + 0.2, 0.7), control: at(mouth, 0.86))
        return path
    }
}

struct Tick: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX + rect.width * 0.33, y: rect.minY + rect.height * 0.52))
            path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.46, y: rect.minY + rect.height * 0.65))
            path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.69, y: rect.minY + rect.height * 0.38))
        }
    }
}
