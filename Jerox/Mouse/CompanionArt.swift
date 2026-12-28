import AppKit
import simd

/// A small 3D model (ellipsoids and tapered limbs) seen by a camera looking down at the desk, filled flat
/// with one sticker outline. Any facing works because nothing is drawn per side.
enum CompanionArt {
    static let canvas: CGFloat = 170
    static let dotCanvas: CGFloat = 24
    /// The panel sits this far above the ground point, which leaves room for the ears.
    static let lift: CGFloat = 24

    static let elevation = 0.6 // camera pitch, radians
    /// How much a step away from the viewer shrinks on screen.
    static let groundScale = sin(elevation)

    static let cream = CGColor(red: 1, green: 0.95, blue: 0.88, alpha: 1)
    static let belly = CGColor(red: 0.97, green: 0.88, blue: 0.78, alpha: 1)
    static let pink = CGColor(red: 0.88, green: 0.58, blue: 0.54, alpha: 1)
    static let ink = CGColor(red: 0.12, green: 0.08, blue: 0.08, alpha: 1)

    static func drawDot(in ctx: CGContext, at center: CGPoint, squash: CGFloat = 0) {
        for (radius, color) in [(6.5, cream), (4.6, CGColor(red: 0.36, green: 0.23, blue: 0.16, alpha: 1))] {
            let rx = radius * (1 + squash * 0.22), ry = radius * (1 - squash * 0.25)
            ctx.setFillColor(color)
            ctx.fillEllipse(in: CGRect(x: center.x - rx, y: center.y - ry, width: rx * 2, height: ry * 2))
        }
    }

    /// The normal pointer is the system's own, so there is nothing to draw for it.
    static func drawPointer(_ shape: PointerShape, in ctx: CGContext, at center: CGPoint, squash: CGFloat = 0) {
        switch shape {
        case .normal: break
        case .circle: drawDot(in: ctx, at: center, squash: squash)
        case .crosshair:
            let gap = 3 - squash * 1.5, reach = 10.5 - squash * 2
            for (width, extra, color) in [(4.2, 1.0, cream), (1.8, 0, ink)] {
                for (x, y) in [(1.0, 0.0), (-1, 0), (0, 1), (0, -1)] {
                    ctx.move(to: CGPoint(x: center.x + x * (gap - extra), y: center.y + y * (gap - extra)))
                    ctx.addLine(to: CGPoint(x: center.x + x * (reach + extra), y: center.y + y * (reach + extra)))
                }
                ctx.setLineCap(.butt)
                ctx.setLineWidth(width)
                ctx.setStrokeColor(color)
                ctx.strokePath()
            }
        }
    }

    /// `ground` is the point under the companion; y is up.
    static func draw(_ companion: Companion, _ frame: CompanionFrame, in ctx: CGContext, ground: CGPoint) {
        var frame = frame
        if frame.lift > 0 { frame.pose = frame.pose.raised(by: frame.lift) }
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.translateBy(x: ground.x, y: ground.y)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        var scene = CompanionScene(yaw: frame.yaw + frame.pose.twist)
        companion.build(frame, &scene)
        scene.render(in: ctx, outline: cream, crease: companion.crease)
        shadow(frame.pose, scene, ctx)
        ctx.setBlendMode(.normal)

        if frame.impact > 0 { impactDashes(ctx, frame) }
        if frame.snoring { snore(ctx, frame.time, from: scene.project(frame.pose.head + Vec(0, 0, 14))) }
    }

    // MARK: Effects

    private static func shadow(_ pose: CompanionPose, _ scene: CompanionScene, _ ctx: CGContext) {
        let middle = (pose.hip + pose.chest) / 2
        let height = max(0, (pose.footLeft.z + pose.pawRight.z) / 2 - 2.5)
        let shrink = 1 / (1 + height * 0.03)
        let long = (abs(pose.chest.x - pose.hip.x) / 2 + 13) * shrink
        ctx.setFillColor(CGColor(gray: 0, alpha: 0.16 * shrink))
        ctx.saveGState()
        ctx.translateBy(x: 5, y: -1)
        ctx.addPath(scene.ellipse(Vec(middle.x, 0, 0), [Vec(long, 0, 0), Vec(0, 14 * shrink, 0)]))
        ctx.fillPath()
        ctx.restoreGState()
    }

    /// Short dashes that fly off both sides of the dot when the paw lands.
    private static func impactDashes(_ ctx: CGContext, _ frame: CompanionFrame) {
        let spread = 9 + (1 - frame.impact) * 8
        for side in [-1.0, 1.0] {
            for (start, length, rise) in [(0.0, 3.5, 1.5), (5.5, 2.0, 3.0)] {
                let from = CGPoint(x: frame.toDot.dx + side * (spread + start), y: frame.toDot.dy + rise)
                ctx.move(to: from)
                ctx.addLine(to: CGPoint(x: from.x + side * length, y: from.y + 0.8))
            }
        }
        strokeInk(ctx, width: 1.6, alpha: min(1, frame.impact * 1.6))
    }

    /// Ink with a cream edge, so it reads on dark windows too.
    private static func strokeInk(_ ctx: CGContext, width: CGFloat, alpha: CGFloat) {
        guard let path = ctx.path else { return }
        for (color, width) in [(cream, width + 2), (ink, width)] {
            ctx.beginPath()
            ctx.addPath(path)
            ctx.setStrokeColor(color.copy(alpha: alpha) ?? color)
            ctx.setLineWidth(width)
            ctx.strokePath()
        }
    }

    private static func snore(_ ctx: CGContext, _ time: TimeInterval, from origin: CGPoint) {
        for index in 0..<3 {
            let life = (time / 2.4 + Double(index) / 3).truncatingRemainder(dividingBy: 1)
            let size = 1.8 + life * 2.6
            let x = origin.x + 3 + life * 9 + sin(life * 7) * 1.5, y = origin.y + 2 + life * 24
            ctx.addLines(between: [
                CGPoint(x: x - size, y: y + size), CGPoint(x: x + size, y: y + size),
                CGPoint(x: x - size, y: y - size), CGPoint(x: x + size, y: y - size),
            ])
            strokeInk(ctx, width: 1.8, alpha: sin(life * .pi))
        }
    }
}

/// Projects solids to their exact 2D silhouettes and paints them back to front.
struct CompanionScene {
    private struct Item {
        var path: CGPath
        var depth: Double
        var color: CGColor
        var solid = true
        var crease = false
        var sealed = false // also stroke the edge, so no seam shows between touching faces
        var lineWidth: CGFloat = 0 // above 0: stroked detail
    }

    private var items: [Item] = []
    private let cosYaw: Double, sinYaw: Double

    init(yaw: Double) {
        cosYaw = cos(yaw)
        sinYaw = sin(yaw)
    }

    func project(_ p: Vec) -> CGPoint {
        CGPoint(x: p.x * cosYaw - p.y * sinYaw, y: away(p) * sin(CompanionArt.elevation) + p.z * cos(CompanionArt.elevation))
    }

    func nearer(_ a: Vec, _ b: Vec) -> Vec { depth(a) > depth(b) ? a : b }
    private func away(_ p: Vec) -> Double { p.x * sinYaw + p.y * cosYaw }
    /// Larger is closer to the viewer. For a direction: positive when it faces the viewer.
    private func depth(_ p: Vec) -> Double { p.z * sin(CompanionArt.elevation) - away(p) * cos(CompanionArt.elevation) }

    /// Silhouette of an ellipsoid (or flat disc) given its scaled axes: the 2D covariance of the
    /// projected axes, turned back into an ellipse by its Cholesky factor.
    func ellipse(_ center: Vec, _ axes: [Vec]) -> CGPath {
        let c = project(center)
        var xx = 0.0, xy = 0.0, yy = 0.0
        for axis in axes {
            let p = project(axis)
            xx += p.x * p.x; xy += p.x * p.y; yy += p.y * p.y
        }
        let a = max(xx, 1e-6).squareRoot(), b = xy / a, d = max(yy - b * b, 1e-6).squareRoot()
        var transform = CGAffineTransform(a: a, b: b, c: 0, d: d, tx: c.x, ty: c.y)
        return CGPath(ellipseIn: CGRect(x: -1, y: -1, width: 2, height: 2), transform: &transform)
    }

    mutating func ellipsoid(_ center: Vec, _ x: Vec, _ y: Vec, _ z: Vec, _ color: CGColor, crease: Bool = false) {
        items.append(Item(path: ellipse(center, [x, y, z]), depth: depth(center), color: color, crease: crease))
    }

    mutating func ball(_ center: Vec, _ r: Double, _ color: CGColor, crease: Bool = false) {
        ellipsoid(center, Vec(r, 0, 0), Vec(0, r, 0), Vec(0, 0, r), color, crease: crease)
    }

    /// Two balls and everything between them.
    mutating func limb(_ from: Vec, _ r1: Double, _ to: Vec, _ r2: Double, _ color: CGColor, crease: Bool = false) {
        let a = project(from), b = project(to)
        let length = hypot(b.x - a.x, b.y - a.y)
        guard length > abs(r1 - r2) + 0.01 else {
            return r1 > r2 ? ball(from, r1, color, crease: crease) : ball(to, r2, color, crease: crease)
        }
        let heading = atan2(b.y - a.y, b.x - a.x), tangent = acos((r1 - r2) / length)
        let path = CGMutablePath()
        path.addArc(center: a, radius: r1, startAngle: heading + tangent, endAngle: heading - tangent + 2 * .pi, clockwise: false)
        path.addArc(center: b, radius: r2, startAngle: heading - tangent, endAngle: heading + tangent, clockwise: false)
        path.closeSubpath()
        items.append(Item(path: path, depth: depth((from + to) / 2), color: color, crease: crease))
    }

    /// A block given its center and half-size axes. Shows up to three faces, the top one lightest.
    mutating func box(_ center: Vec, _ x: Vec, _ y: Vec, _ z: Vec, _ color: CGColor) {
        for (n, u, v) in [(x, y, z), (y, z, x), (z, x, y)] {
            for sign in [-1.0, 1.0] {
                let out = n * sign, normal = simd_normalize(out)
                guard depth(normal) > 0.001 else { continue }
                let light = 0.82 + 0.18 * normal.z - 0.1 * project(Vec(normal.x, normal.y, 0)).x
                let c = center + out
                items.append(Item(path: polygon([c - u - v, c + u - v, c + u + v, c - u + v]), depth: depth(center),
                                  color: color.shaded(light), sealed: true))
            }
        }
    }

    /// A block running from one joint to another. `half` is its half-width front to back and side to side.
    mutating func beam(_ from: Vec, _ to: Vec, _ half: SIMD2<Double>, _ color: CGColor) {
        let axis = simd_normalize(to - from)
        let side = simd_normalize(simd_cross(abs(axis.y) > 0.9 ? Vec(1, 0, 0) : Vec(0, 1, 0), axis))
        box((from + to) / 2, side * half.x, simd_cross(axis, side) * half.y, (to - from) / 2, color)
    }

    /// A flat marking with corners, on the surface like `disc`.
    mutating func patch(_ corners: [Vec], normal: Vec, _ color: CGColor, depthOf owner: Vec) {
        guard depth(normal) > 0 else { return }
        items.append(Item(path: polygon(corners), depth: depth(owner) + 0.01, color: color, solid: false))
    }

    /// Wound one way whatever side it is seen from, so silhouettes stay a union.
    private func polygon(_ corners: [Vec]) -> CGPath {
        var points = corners.map(project)
        let area = zip(points, points.dropFirst() + points.prefix(1)).reduce(0) { $0 + $1.0.x * $1.1.y - $1.1.x * $1.0.y }
        if area < 0 { points.reverse() }
        let path = CGMutablePath()
        path.addLines(between: points)
        path.closeSubpath()
        return path
    }

    /// A marking on the surface: foreshortens as it turns away and vanishes once it faces backward.
    mutating func disc(at center: Vec, normal: Vec, _ x: Vec, _ y: Vec, _ color: CGColor, depthOf owner: Vec) {
        guard depth(normal) > 0 else { return }
        items.append(Item(path: ellipse(center, [x, y]), depth: depth(owner) + 0.01, color: color, solid: false))
    }

    mutating func arc(_ from: Vec, _ control: Vec, _ to: Vec, _ color: CGColor, normal: Vec, width: CGFloat = 1.5, depthOf owner: Vec) {
        guard depth(normal) > 0.1 else { return }
        let path = CGMutablePath()
        path.move(to: project(from))
        path.addQuadCurve(to: project(to), control: project(control))
        items.append(Item(path: path, depth: depth(owner) + 0.01, color: color, solid: false, lineWidth: width))
    }

    mutating func line(_ from: Vec, _ to: Vec, _ color: CGColor, depthOf owner: Vec) {
        arc(from, (from + to) / 2, to, color, normal: Vec(1, 0, 0.6), width: 0.7, depthOf: owner)
    }

    /// Expects an empty canvas: blend modes keep creases and markings on the body and put the outline (and then
    /// the shadow) behind it. Clipping to the body's shape for every part looked the same and cost far more.
    func render(in ctx: CGContext, outline: CGColor, crease: CGColor) {
        let softCrease = crease.copy(alpha: 0.55) ?? crease
        // Swift's sort is not promised to be stable; the index keeps markings in paint order.
        let ordered = items.enumerated().sorted { ($0.element.depth, $0.offset) < ($1.element.depth, $1.offset) }
        for (_, item) in ordered {
            if item.crease { stroke(item.path, softCrease, 2, .sourceAtop, ctx) }
            if item.lineWidth > 0 {
                stroke(item.path, item.color, item.lineWidth, .sourceAtop, ctx)
            } else {
                ctx.setBlendMode(item.solid ? .normal : .sourceAtop)
                ctx.setFillColor(item.color)
                ctx.addPath(item.path)
                ctx.fillPath()
                if item.sealed { stroke(item.path, item.color, 0.6, .normal, ctx) }
            }
        }
        let silhouette = CGMutablePath()
        for item in items where item.solid { silhouette.addPath(item.path) }
        stroke(silhouette, outline, 4.5, .destinationOver, ctx)
    }

    private func stroke(_ path: CGPath, _ color: CGColor, _ width: CGFloat, _ mode: CGBlendMode, _ ctx: CGContext) {
        ctx.setBlendMode(mode)
        ctx.setStrokeColor(color)
        ctx.setLineWidth(width)
        ctx.addPath(path)
        ctx.strokePath()
    }
}

/// Shared face parts.
extension CompanionScene {
    /// Two round eyes set into a head of the given radius; closed ones become lashes.
    mutating func eyes(on skull: Vec, ahead: Vec, up: Vec, radius: Double, gaze direction: Vec = Vec(0.82, 0.57, 0.12),
                       open: Double, rim: CGColor, iris: CGColor? = nil, depthOf face: Vec) {
        let ink = CompanionArt.ink
        for side in [1.0, -1.0] {
            let gaze = simd_normalize(ahead * direction.x + Vec(0, side * direction.y, 0) + up * direction.z)
            let across = simd_normalize(simd_cross(up, gaze))
            let eye = skull + gaze * radius
            if open > 0.3 {
                disc(at: eye, normal: gaze, across * 3.6, up * (4.1 * open), rim, depthOf: face)
                if let iris {
                    disc(at: eye, normal: gaze, across * 2.9, up * (3.4 * open), iris, depthOf: face)
                    disc(at: eye, normal: gaze, across * 1.7, up * (3.0 * open), ink, depthOf: face)
                } else {
                    disc(at: eye, normal: gaze, across * 2.7, up * (3.3 * open), ink, depthOf: face)
                }
                disc(at: eye + up * 1.3 + across * 0.8, normal: gaze, across * 0.95, up * (1.05 * open), .white, depthOf: face)
            } else {
                arc(eye - across * 2.8, eye - up * 2.4, eye + across * 2.8, ink, normal: gaze, depthOf: face)
            }
        }
    }
}

extension CGColor {
    static func rgb(_ red: Double, _ green: Double, _ blue: Double) -> CGColor {
        CGColor(red: red, green: green, blue: blue, alpha: 1)
    }

    /// The same color, darker or lighter.
    func shaded(_ amount: Double) -> CGColor {
        guard let c = components, c.count >= 3 else { return self }
        return .rgb(min(1, c[0] * amount), min(1, c[1] * amount), min(1, c[2] * amount))
    }
}
