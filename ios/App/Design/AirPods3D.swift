import CoreMotion
import QuartzCore
import SceneKit
import SwiftUI
import UIKit

/// A pair of AirPods Pro in 3D. It floats and turns slowly on its own, follows your real head
/// when the AirPods are streaming motion, and can be spun with a finger.
///
/// If the app bundle contains `AirPodsPro.usdz`, that model is used; otherwise the AirPods are
/// built from SceneKit shapes, so the app always has something to show.
final class AirPodsScene {
    let scene = SCNScene()
    /// Bobs up and down.
    private let float = SCNNode()
    /// Idle turntable and finger spin.
    private let spin = SCNNode()
    /// Your head's attitude.
    private let pose = SCNNode()
    private let rimA = SCNNode()
    private let rimB = SCNNode()
    private var following = false

    init() {
        scene.background.contents = UIColor.clear
        scene.lightingEnvironment.contents = Self.studio()
        scene.lightingEnvironment.intensity = 1.4

        scene.rootNode.addChildNode(float)
        float.addChildNode(spin)
        spin.addChildNode(pose)
        pose.addChildNode(Self.loadModel() ?? Self.buildPair())

        let camera = SCNCamera()
        camera.fieldOfView = 30
        camera.wantsHDR = true
        camera.bloomIntensity = 0.25
        camera.bloomThreshold = 0.9
        let cameraNode = SCNNode()
        cameraNode.camera = camera
        cameraNode.position = SCNVector3(0, 0.1, 6.2)
        scene.rootNode.addChildNode(cameraNode)

        let key = SCNNode()
        key.light = SCNLight()
        key.light?.type = .directional
        key.light?.intensity = 650
        key.eulerAngles = SCNVector3(-0.7, 0.4, 0)
        scene.rootNode.addChildNode(key)

        // Two coloured rim lights: they paint the white plastic with EDITH's spectrum.
        for (node, x) in [(rimA, -4.0), (rimB, 4.0)] {
            node.light = SCNLight()
            node.light?.type = .omni
            node.light?.intensity = 0
            node.position = SCNVector3(Float(x), 1.2, -2.5)
            scene.rootNode.addChildNode(node)
        }
        rimA.light?.color = UIColor(red: 0.25, green: 0.5, blue: 1, alpha: 1)
        rimB.light?.color = UIColor(red: 1, green: 0.35, blue: 0.65, alpha: 1)

        let bob = SCNAction.sequence([
            .moveBy(x: 0, y: 0.08, z: 0, duration: 2.2),
            .moveBy(x: 0, y: -0.08, z: 0, duration: 2.2),
        ])
        bob.timingMode = .easeInEaseOut
        float.runAction(.repeatForever(bob))
        startTurntable()
    }

    /// Colour comes in when EDITH is on.
    func setActive(_ on: Bool) {
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.8
        rimA.light?.intensity = on ? 1400 : 0
        rimB.light?.intensity = on ? 1400 : 0
        SCNTransaction.commit()
    }

    /// Follow the head: pitch, yaw and roll in radians relative to looking straight ahead.
    func follow(pitch: Double, yaw: Double, roll: Double) {
        if !following {
            following = true
            spin.removeAction(forKey: "turntable")
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.4
            spin.eulerAngles = SCNVector3Zero
            SCNTransaction.commit()
        }
        pose.eulerAngles = SCNVector3(Float(-pitch), Float(yaw), Float(-roll))
    }

    /// Back to the idle turntable when head motion stops.
    func stopFollowing() {
        guard following else { return }
        following = false
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.6
        pose.eulerAngles = SCNVector3Zero
        SCNTransaction.commit()
        startTurntable()
    }

    func drag(by dx: CGFloat) {
        spin.removeAction(forKey: "turntable")
        spin.eulerAngles.y += Float(dx) * 0.012
    }

    func endDrag() {
        if !following { startTurntable() }
    }

    private func startTurntable() {
        let swing = SCNAction.sequence([
            .rotateTo(x: 0, y: 0.45, z: 0, duration: 4, usesShortestUnitArc: true),
            .rotateTo(x: 0, y: -0.45, z: 0, duration: 8, usesShortestUnitArc: true),
            .rotateTo(x: 0, y: 0, z: 0, duration: 4, usesShortestUnitArc: true),
        ])
        swing.timingMode = .easeInEaseOut
        spin.runAction(.repeatForever(swing), forKey: "turntable")
    }

    // MARK: Model

    private static func loadModel() -> SCNNode? {
        guard let url = Bundle.main.url(forResource: "AirPodsPro", withExtension: "usdz"),
              let loaded = try? SCNScene(url: url) else { return nil }
        let node = SCNNode()
        loaded.rootNode.childNodes.forEach { node.addChildNode($0) }
        // The Blender file keeps both buds in the same spot; set them side by side, 34 mm apart.
        node.enumerateHierarchy { child, _ in
            guard let name = child.name else { return }
            if name.hasPrefix("AirPod_L_") { child.position.x -= 0.012 }
            if name.hasPrefix("AirPod_R_") { child.position.x += 0.012 }
        }
        // Fit the model into the same space as the built one: about 3 units wide.
        let (lo, hi) = node.boundingBox
        let size = max(hi.x - lo.x, hi.y - lo.y, hi.z - lo.z)
        guard size > 0 else { return nil }
        let s = 3.0 / size
        node.scale = SCNVector3(s, s, s)
        node.position = SCNVector3(-(lo.x + hi.x) / 2 * s, -(lo.y + hi.y) / 2 * s, -(lo.z + hi.z) / 2 * s)
        restyle(node)
        let wrapper = SCNNode()
        wrapper.addChildNode(node)
        return wrapper
    }

    /// USD carries only a simplified material, so set the finish here by material name.
    private static func restyle(_ node: SCNNode) {
        node.enumerateHierarchy { child, _ in
            guard let geometry = child.geometry else { return }
            geometry.materials = geometry.materials.map { m in
                let name = (m.name ?? "").lowercased()
                let new: SCNMaterial
                if name.contains("white") {
                    new = gloss()
                } else if name.contains("silicone") {
                    new = matte(UIColor(white: 0.9, alpha: 1))
                } else if name.contains("chrome") {
                    new = metal()
                } else if name.contains("grey") {
                    new = matte(UIColor(white: 0.55, alpha: 1))
                } else if name.contains("mesh") || name.contains("glass") || name.contains("lens")
                            || name.contains("window") {
                    new = matte(UIColor(white: 0.08, alpha: 1))
                } else {
                    return m
                }
                new.name = m.name
                return new
            }
        }
    }

    private static func buildPair() -> SCNNode {
        let pair = SCNNode()
        for side: Float in [-1, 1] {
            let bud = buildBud(side: side)
            bud.position = SCNVector3(side * 0.72, 0.15, 0)
            bud.eulerAngles = SCNVector3(0.08, side * -0.35, side * 0.06)
            pair.addChildNode(bud)
        }
        return pair
    }

    /// One AirPods Pro bud: a rounded head, a silicone tip, a stem with a mic grille.
    private static func buildBud(side: Float) -> SCNNode {
        let bud = SCNNode()
        let shell = gloss()

        let head = SCNSphere(radius: 0.5)
        head.segmentCount = 64
        head.firstMaterial = shell
        let headNode = SCNNode(geometry: head)
        headNode.scale = SCNVector3(1.0, 0.92, 0.82)
        bud.addChildNode(headNode)

        let tip = SCNSphere(radius: 0.34)
        tip.segmentCount = 48
        tip.firstMaterial = matte(UIColor(white: 0.9, alpha: 1))
        let tipNode = SCNNode(geometry: tip)
        tipNode.scale = SCNVector3(0.62, 0.95, 0.95)
        tipNode.position = SCNVector3(side * 0.42, 0.02, -0.08)
        bud.addChildNode(tipNode)

        let ring = SCNTorus(ringRadius: 0.27, pipeRadius: 0.035)
        ring.firstMaterial = metal()
        let ringNode = SCNNode(geometry: ring)
        ringNode.eulerAngles = SCNVector3(0, 0, Float.pi / 2)
        ringNode.position = SCNVector3(side * 0.3, 0.02, -0.06)
        bud.addChildNode(ringNode)

        let stem = SCNCapsule(capRadius: 0.15, height: 1.35)
        stem.radialSegmentCount = 48
        stem.firstMaterial = shell
        let stemNode = SCNNode(geometry: stem)
        stemNode.scale = SCNVector3(1, 1, 0.85)
        stemNode.position = SCNVector3(-side * 0.08, -0.78, 0.1)
        stemNode.eulerAngles = SCNVector3(0, 0, side * 0.08)
        bud.addChildNode(stemNode)

        // The charging contact and bottom mic, and the mesh vent on top.
        let grille = SCNBox(width: 0.17, height: 0.05, length: 0.04, chamferRadius: 0.02)
        grille.firstMaterial = matte(UIColor(white: 0.08, alpha: 1))
        let grilleNode = SCNNode(geometry: grille)
        grilleNode.position = SCNVector3(-side * 0.14, -1.33, 0.22)
        bud.addChildNode(grilleNode)

        let vent = SCNCapsule(capRadius: 0.05, height: 0.32)
        vent.firstMaterial = matte(UIColor(white: 0.12, alpha: 1))
        let ventNode = SCNNode(geometry: vent)
        ventNode.position = SCNVector3(-side * 0.05, 0.32, 0.3)
        ventNode.eulerAngles = SCNVector3(0.9, 0, 0)
        bud.addChildNode(ventNode)
        return bud
    }

    private static func gloss() -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = UIColor(white: 0.97, alpha: 1)
        m.roughness.contents = 0.16
        m.metalness.contents = 0.0
        m.clearCoat.contents = 1.0
        m.clearCoatRoughness.contents = 0.05
        return m
    }

    private static func matte(_ color: UIColor) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = color
        m.roughness.contents = 0.7
        return m
    }

    private static func metal() -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = UIColor(white: 0.85, alpha: 1)
        m.metalness.contents = 1.0
        m.roughness.contents = 0.25
        return m
    }

    /// A photographer's studio as an environment map: dark room, soft white light bands,
    /// which is what makes white plastic look like Apple's renders.
    private static func studio() -> UIImage {
        let size = CGSize(width: 512, height: 256)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let c = ctx.cgContext
            c.setFillColor(UIColor(white: 0.05, alpha: 1).cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            let space = CGColorSpaceCreateDeviceGray()
            func softbox(_ rect: CGRect, _ white: CGFloat) {
                let g = CGGradient(colorsSpace: space,
                                   colors: [UIColor(white: white, alpha: 1).cgColor,
                                            UIColor(white: 0.05, alpha: 1).cgColor] as CFArray,
                                   locations: [0, 1])!
                c.saveGState()
                c.addRect(rect)
                c.clip()
                c.drawRadialGradient(g, startCenter: CGPoint(x: rect.midX, y: rect.midY), startRadius: 0,
                                     endCenter: CGPoint(x: rect.midX, y: rect.midY),
                                     endRadius: max(rect.width, rect.height) / 2, options: [])
                c.restoreGState()
            }
            softbox(CGRect(x: 180, y: 10, width: 160, height: 90), 1.0)   // overhead key
            softbox(CGRect(x: 20, y: 80, width: 110, height: 120), 0.7)   // left fill
            softbox(CGRect(x: 380, y: 80, width: 110, height: 120), 0.6)  // right fill
            c.setFillColor(UIColor(white: 0.35, alpha: 1).cgColor)
            c.fill(CGRect(x: 0, y: 200, width: 512, height: 56))          // floor bounce
        }
    }
}

/// Shows an `AirPodsScene`, rendered by SceneKit on its own loop.
struct AirPodsView: UIViewRepresentable {
    let model: AirPodsScene

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = model.scene
        view.backgroundColor = .clear
        view.isOpaque = false
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 60
        view.isPlaying = true
        view.rendersContinuously = true
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pan(_:)))
        pan.cancelsTouchesInView = false
        view.addGestureRecognizer(pan)
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {}

    final class Coordinator: NSObject {
        let model: AirPodsScene
        private var last: CGFloat = 0
        init(model: AirPodsScene) { self.model = model }

        @objc func pan(_ g: UIPanGestureRecognizer) {
            let x = g.translation(in: g.view).x
            switch g.state {
            case .began: last = x
            case .changed:
                model.drag(by: x - last)
                last = x
            default: model.endDrag()
            }
        }
    }
}

/// One AirPods scene for the whole app, fed by AirPods head motion.
final class AirPodsStage {
    static let shared = AirPodsStage()
    let scene = AirPodsScene()
    private var reference: CMAttitude?
    private var lastDraw: CFTimeInterval = 0
    private var lastSample: CFTimeInterval = 0
    private var watchdog: Timer?

    func attach(_ head: HeadMotion) {
        head.onAttitude = { [weak self] attitude in self?.draw(attitude) }
        guard watchdog == nil else { return }
        // When motion stops (AirPods out, Superior off), go back to the turntable.
        watchdog = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self = self, self.lastSample > 0,
                  CACurrentMediaTime() - self.lastSample > 1.5 else { return }
            self.lastSample = 0
            self.reference = nil
            self.scene.stopFollowing()
        }
    }

    /// The next sample becomes "looking straight ahead".
    func recenter() { reference = nil }

    private func draw(_ attitude: CMAttitude) {
        let now = CACurrentMediaTime()
        lastSample = now
        guard now - lastDraw > 1.0 / 30 else { return }
        lastDraw = now
        guard let relative = attitude.copy() as? CMAttitude else { return }
        if reference == nil { reference = attitude.copy() as? CMAttitude }
        if let reference = reference { relative.multiply(byInverseOf: reference) }
        scene.follow(pitch: relative.pitch, yaw: relative.yaw, roll: relative.roll)
    }
}
