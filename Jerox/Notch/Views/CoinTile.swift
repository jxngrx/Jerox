import SceneKit
import SwiftUI

/// Tap to toss a coin. It is real 3D, so the edge and the light are right from every side.
struct CoinTile: View {
    @State private var isHeads = true
    @State private var isFlying = false
    @State private var tosses = 0

    var body: some View {
        Button(action: toss) {
            CoinView(isHeads: isHeads, tosses: tosses, floats: !MotionTokens.shouldReduceMotion)
                .allowsHitTesting(false)
                .frame(maxWidth: .infinity)
                .frame(height: WidgetMetrics.height)
                .contentShape(Rectangle())
        }
        .buttonStyle(WidgetPressStyle())
        .help("Tap to flip the coin")
        .accessibilityLabel("Coin")
        .accessibilityValue(isFlying ? "In the air" : isHeads ? "Heads" : "Tails")
        .accessibilityHint("Flips the coin")
    }

    private func toss() {
        guard !isFlying else { return }
        isFlying = true
        isHeads = Bool.random()
        tosses += 1
        NotchSharePicker.performHaptic()
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(MotionTokens.shouldReduceMotion ? 0 : CoinScene.flight))
            isFlying = false
            NotchSharePicker.performHaptic()
        }
    }
}

struct CoinView: NSViewRepresentable {
    var isHeads = true
    var tosses = 0
    var floats = false

    func makeCoordinator() -> CoinScene { CoinScene() }

    func makeNSView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = context.coordinator.scene
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 60
        view.wantsLayer = true
        view.layer?.cornerRadius = WidgetMetrics.radius
        view.layer?.cornerCurve = .continuous
        view.layer?.masksToBounds = true
        view.setAccessibilityElement(false)
        if floats { context.coordinator.float() }
        return view
    }

    func updateNSView(_ view: SCNView, context: Context) {
        guard context.coordinator.tosses != tosses else { return }
        context.coordinator.tosses = tosses
        context.coordinator.toss(toHeads: isHeads, animated: floats)
    }
}

/// The coin faces the camera on z; its radius is about 1.
final class CoinScene {
    static let flight = 1.5
    let scene = SCNScene()
    var tosses = 0
    private let coin = SCNNode()    // turns
    private let holder = SCNNode()  // rises
    private let floater = SCNNode() // drifts a little at rest
    private let shadow = SCNNode()
    private var angle = 0.0

    init() {
        scene.background.contents = NSColor(srgbRed: 1, green: 0.65, blue: 0, alpha: 1)
        scene.lightingEnvironment.contents = Self.studio
        scene.lightingEnvironment.intensity = 1.5

        let gold = SCNMaterial()
        gold.lightingModel = .physicallyBased
        gold.diffuse.contents = NSColor(srgbRed: 0.93, green: 0.7, blue: 0.2, alpha: 1)
        gold.metalness.contents = 1.0
        gold.roughness.contents = 0.24
        let ribs = gold.copy() as! SCNMaterial
        ribs.diffuse.contents = Self.ribs
        ribs.diffuse.wrapS = .repeat
        ribs.diffuse.contentsTransform = SCNMatrix4MakeScale(110, 1, 1)

        let body = SCNCylinder(radius: 0.96, height: 0.17)
        body.radialSegmentCount = 96
        body.materials = [ribs, gold, gold]
        let bodyNode = SCNNode(geometry: body)
        bodyNode.eulerAngles.x = .pi / 2
        coin.addChildNode(bodyNode)
        // Tails is mounted with a half turn, so its word is upright when the coin lands on it.
        for (picture, z, turn) in [(Self.headsFace, 0.087, 0.0), (Self.tailsFace, -0.087, .pi)] {
            let face = SCNPlane(width: 1.92, height: 1.92)
            face.cornerRadius = 0.96
            face.cornerSegmentCount = 24
            face.materials = [Self.enamel(picture)]
            let node = SCNNode(geometry: face)
            node.position.z = z
            node.eulerAngles.x = turn
            coin.addChildNode(node)
        }
        for z in [-0.095, 0.095] {
            let rim = SCNTorus(ringRadius: 0.965, pipeRadius: 0.062)
            rim.ringSegmentCount = 96
            rim.materials = [gold]
            let node = SCNNode(geometry: rim)
            node.eulerAngles.x = .pi / 2
            node.position.z = z
            coin.addChildNode(node)
        }
        holder.addChildNode(coin)
        floater.addChildNode(holder)
        floater.position.y = -0.16
        scene.rootNode.addChildNode(floater)

        let floor = SCNPlane(width: 3, height: 1.1)
        floor.firstMaterial?.lightingModel = .constant
        floor.firstMaterial?.diffuse.contents = Self.shade
        shadow.geometry = floor
        shadow.position = SCNVector3(0, -1.62, -1.3)
        scene.rootNode.addChildNode(shadow)

        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.fieldOfView = 17.4
        camera.position.z = 9
        scene.rootNode.addChildNode(camera)
        // From above and in front: a face turned up lights up, one turned down goes dark.
        let key = SCNNode()
        key.light = SCNLight()
        key.light?.type = .directional
        key.light?.intensity = 1050
        key.eulerAngles = SCNVector3(-0.75, 0.15, 0)
        scene.rootNode.addChildNode(key)
        let fill = SCNNode()
        fill.light = SCNLight()
        fill.light?.type = .ambient
        fill.light?.intensity = 260
        scene.rootNode.addChildNode(fill)
    }

    func float() {
        let up = SCNAction.moveBy(x: 0, y: 0.05, z: 0, duration: 1.8)
        up.timingMode = .easeInEaseOut
        floater.runAction(.repeatForever(.sequence([up, up.reversed()])))
    }

    func toss(toHeads heads: Bool, animated: Bool) {
        let from = angle.truncatingRemainder(dividingBy: 2 * .pi)
        let rest = heads ? 0 : Double.pi
        let turns = Double(Int.random(in: 4...5)) * 2 * .pi + (rest - from)
        angle = rest
        guard animated else { return pose(turn: rest, height: 0, tilt: 0) }
        let peak = Double.random(in: 1.25...1.55), lean = Bool.random() ? 0.24 : -0.24
        holder.runAction(.customAction(duration: Self.flight) { [weak self] _, elapsed in
            let step = Self.step(at: Double(elapsed) / Self.flight)
            self?.pose(turn: from + turns * step.turn, height: peak * step.height, tilt: lean * step.tilt)
        }, forKey: "toss")
    }

    /// Leaves fast, hangs, and settles softly; most of the turning happens on the way up.
    static func step(at t: Double) -> (turn: Double, height: Double, tilt: Double) {
        let left = 1 - min(1, max(0, t))
        return (1 - pow(left, 2.4), sin(.pi * (1 - pow(left, 1.6))), sin((1 - left) * 4 * .pi) * left)
    }

    func pose(turn: Double, height: Double, tilt: Double) {
        coin.eulerAngles.x = turn
        holder.eulerAngles.z = tilt
        holder.position.y = height
        shadow.opacity = max(0.25, 1 - height * 0.6)
    }

    // MARK: Pictures

    private static let print = NSColor(srgbRed: 1, green: 0.83, blue: 0.24, alpha: 1)

    private static func enamel(_ picture: NSImage) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .blinn
        material.diffuse.contents = picture
        material.specular.contents = NSColor(white: 0.22, alpha: 1)
        material.shininess = 0.9
        material.diffuse.mipFilter = .linear
        material.diffuse.maxAnisotropy = 8
        return material
    }

    private static let headsFace = drawFace("HEADS") { center in
        let crown = NSBezierPath()
        for (index, point) in [(-62, 0), (-53, 62), (-22, 32), (0, 74), (22, 32), (53, 62), (62, 0)].enumerated() {
            let place = NSPoint(x: center.x + Double(point.0), y: center.y - 28 + Double(point.1))
            if index == 0 { crown.move(to: place) } else { crown.line(to: place) }
        }
        crown.fill()
    }

    private static let tailsFace = drawFace("TAILS") { center in
        let star = NSBezierPath()
        for index in 0..<16 {
            let angle = Double(index) * .pi / 8 + .pi / 2, radius = index % 2 == 0 ? 46.0 : 19
            let place = NSPoint(x: center.x + cos(angle) * radius, y: center.y + 8 + sin(angle) * radius)
            if index == 0 { star.move(to: place) } else { star.line(to: place) }
        }
        star.fill()
    }

    private static func drawFace(_ word: String, symbol: @escaping (NSPoint) -> Void) -> NSImage {
        picture(512, 512) {
            NSColor(srgbRed: 0.115, green: 0.1, blue: 0.09, alpha: 1).setFill()
            NSRect(x: 0, y: 0, width: 512, height: 512).fill()
            print.set()
            for (radius, width) in [(219.0, 15.0), (192, 3)] {
                let ring = NSBezierPath(ovalIn: NSRect(x: 256 - radius, y: 256 - radius, width: radius * 2, height: radius * 2))
                ring.lineWidth = width
                ring.stroke()
            }
            for index in 0..<36 {
                let angle = Double(index) * .pi / 18, tick = NSBezierPath()
                tick.move(to: NSPoint(x: 256 + cos(angle) * 198, y: 256 + sin(angle) * 198))
                tick.line(to: NSPoint(x: 256 + cos(angle) * 205, y: 256 + sin(angle) * 205))
                tick.lineWidth = 4
                tick.stroke()
            }
            symbol(NSPoint(x: 256, y: 340))
            let font = NSFont(name: "Impact", size: 112) ?? .systemFont(ofSize: 96, weight: .black)
            let text = NSAttributedString(string: word, attributes: [.font: font, .foregroundColor: print, .strokeColor: print, .strokeWidth: -3])
            let size = text.size()
            text.draw(at: NSPoint(x: 256 - size.width / 2, y: 236 - size.height / 2))
        }
    }

    private static let ribs = picture(8, 8) {
        NSColor(srgbRed: 0.8, green: 0.58, blue: 0.15, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: 8, height: 8).fill()
        NSColor(srgbRed: 0.42, green: 0.29, blue: 0.06, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: 3, height: 8).fill()
    }

    private static let shade = picture(256, 256) {
        let dark = NSColor(srgbRed: 0.42, green: 0.26, blue: 0, alpha: 0.75)
        let middle = NSPoint(x: 128, y: 128)
        NSGradient(colors: [dark, dark.withAlphaComponent(0.3), dark.withAlphaComponent(0)])?.draw(fromCenter: middle, radius: 0, toCenter: middle, radius: 126, options: [])
    }

    /// What the gold reflects: a dark room with a few lamps.
    private static let studio = picture(512, 256) {
        NSGradient(colors: [NSColor(white: 0.1, alpha: 1), NSColor(white: 0.2, alpha: 1), NSColor(white: 0.5, alpha: 1)])?.draw(in: NSRect(x: 0, y: 0, width: 512, height: 256), angle: 90)
        NSColor.white.setFill()
        for lamp in [NSRect(x: 20, y: 170, width: 110, height: 34), NSRect(x: 215, y: 185, width: 120, height: 26), NSRect(x: 380, y: 150, width: 60, height: 50), NSRect(x: 180, y: 60, width: 150, height: 14)] {
            NSBezierPath(roundedRect: lamp, xRadius: 8, yRadius: 8).fill()
        }
    }

    /// Drawn once into pixels, so SceneKit never asks for it again.
    private static func picture(_ width: Int, _ height: Int, _ draw: () -> Void) -> NSImage {
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
                                      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        draw()
        NSGraphicsContext.restoreGraphicsState()
        let image = NSImage(size: NSSize(width: width, height: height))
        image.addRepresentation(bitmap)
        return image
    }
}
