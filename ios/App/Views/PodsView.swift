import CoreMotion
import EdithCore
import QuartzCore
import SceneKit
import SwiftUI
import UIKit

struct InfoRow: Identifiable {
    let id = UUID()
    let label: String
    let value: String
}

/// A 3D head wearing AirPods that turns with your real head, drawn by SceneKit on its own
/// render loop so it never slows the rest of the app.
final class HeadScene {
    let scene = SCNScene()
    private let head = SCNNode()

    init() {
        let gold = UIColor(red: 0.20, green: 0.82, blue: 1.0, alpha: 1)

        let skull = SCNSphere(radius: 1)
        skull.segmentCount = 48
        skull.firstMaterial = Self.material(UIColor(white: 0.16, alpha: 1), metal: 0.6, rough: 0.35)
        head.addChildNode(SCNNode(geometry: skull))

        // EDITH glasses: a glowing gold visor across the face.
        let visor = SCNBox(width: 1.25, height: 0.2, length: 0.25, chamferRadius: 0.08)
        let visorMat = Self.material(gold, metal: 0.8, rough: 0.2)
        visorMat.emission.contents = gold.withAlphaComponent(0.6)
        visor.firstMaterial = visorMat
        let visorNode = SCNNode(geometry: visor)
        visorNode.position = SCNVector3(0, 0.22, 0.88)
        head.addChildNode(visorNode)

        // Nose, so it is obvious which way the head faces.
        let nose = SCNCone(topRadius: 0, bottomRadius: 0.13, height: 0.3)
        nose.firstMaterial = Self.material(UIColor(white: 0.22, alpha: 1), metal: 0.5, rough: 0.4)
        let noseNode = SCNNode(geometry: nose)
        noseNode.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
        noseNode.position = SCNVector3(0, -0.05, 1.05)
        head.addChildNode(noseNode)

        // AirPods Pro: a white bud in each ear with a stem pointing down.
        for side in [-1.0, 1.0] {
            let pod = SCNNode()
            let bud = SCNSphere(radius: 0.2)
            bud.firstMaterial = Self.material(.white, metal: 0.1, rough: 0.15)
            pod.addChildNode(SCNNode(geometry: bud))
            let stem = SCNCapsule(capRadius: 0.07, height: 0.55)
            stem.firstMaterial = Self.material(.white, metal: 0.1, rough: 0.15)
            let stemNode = SCNNode(geometry: stem)
            stemNode.position = SCNVector3(0, -0.3, 0.08)
            pod.addChildNode(stemNode)
            pod.position = SCNVector3(Float(side) * 1.02, 0.02, 0)
            head.addChildNode(pod)
        }
        scene.rootNode.addChildNode(head)

        let camera = SCNCamera()
        camera.fieldOfView = 40
        let cameraNode = SCNNode()
        cameraNode.camera = camera
        cameraNode.position = SCNVector3(0, 0.3, 5)
        scene.rootNode.addChildNode(cameraNode)

        let key = SCNNode()
        key.light = SCNLight()
        key.light?.type = .directional
        key.light?.intensity = 900
        key.eulerAngles = SCNVector3(-0.6, 0.5, 0)
        scene.rootNode.addChildNode(key)
        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 350
        scene.rootNode.addChildNode(ambient)
    }

    private static func material(_ color: UIColor, metal: CGFloat, rough: CGFloat) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = color
        m.metalness.contents = metal
        m.roughness.contents = rough
        return m
    }

    func apply(pitch: Double, yaw: Double, roll: Double) {
        head.eulerAngles = SCNVector3(Float(-pitch), Float(yaw), Float(-roll))
    }
}

struct HeadSceneView: UIViewRepresentable {
    let model: HeadScene

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = model.scene
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 30
        view.allowsCameraControl = false
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {}
}

/// Feeds the 3D head and gathers the numbers for the AirPods tab.
final class PodsModel: ObservableObject {
    let scene = HeadScene()
    @Published var route: [InfoRow] = []
    @Published var words = 0
    @Published var conversations = 0
    @Published var whispers = 0
    @Published var bookmarks = 0
    @Published var phoneBattery: Float = -1

    private var reference: CMAttitude?
    private var lastDraw: CFTimeInterval = 0

    func attach(_ head: HeadMotion) {
        head.onAttitude = { [weak self] attitude in self?.draw(attitude) }
    }

    func detach(_ head: HeadMotion) {
        head.onAttitude = nil
    }

    /// The next sample becomes "looking straight ahead".
    func recenter() {
        reference = nil
    }

    private func draw(_ attitude: CMAttitude) {
        let now = CACurrentMediaTime()
        guard now - lastDraw > 1.0 / 30 else { return }
        lastDraw = now
        guard let relative = attitude.copy() as? CMAttitude else { return }
        if reference == nil { reference = attitude.copy() as? CMAttitude }
        if let reference = reference { relative.multiply(byInverseOf: reference) }
        scene.apply(pitch: relative.pitch, yaw: relative.yaw, roll: relative.roll)
    }

    func refresh(_ suit: Suit) {
        route = suit.audio.routeRows()
        let today = suit.recall.today
        words = today.filter { $0.kind == .heard }.reduce(0) { $0 + Words.count($1.text) }
        conversations = today.filter { $0.kind == .ask }.count
        whispers = today.filter { $0.kind == .whisper }.count
        bookmarks = today.filter { $0.kind == .bookmark }.count
        UIDevice.current.isBatteryMonitoringEnabled = true
        phoneBattery = UIDevice.current.batteryLevel
    }
}

struct PodsView: View {
    @EnvironmentObject var suit: Suit
    @ObservedObject var head: HeadMotion
    @StateObject private var model = PodsModel()
    private let tick = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    live3D
                    connection
                    posture
                    today
                    battery
                }
                .padding()
            }
            .scrollIndicators(.hidden)
            .background(Backdrop())
            .navigationTitle("AirPods")
        }
        .onAppear {
            model.attach(head)
            head.start()
            model.refresh(suit)
        }
        .onDisappear {
            model.detach(head)
            if !suit.superior { head.stop() }
        }
        .onReceive(tick) { _ in model.refresh(suit) }
    }

    private var live3D: some View {
        Card(title: "Live", systemImage: "rotate.3d") {
            ZStack(alignment: .bottomTrailing) {
                HeadSceneView(model: model.scene)
                    .frame(height: 280)
                Button {
                    model.recenter()
                    head.setUpright()
                } label: {
                    Label("Recenter", systemImage: "scope")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            HStack {
                Circle().fill(head.isStreaming ? Color.green : Color.gray).frame(width: 8, height: 8)
                Text(head.isStreaming
                     ? String(format: "Tracking your head · %.0f Hz · %@ bud", head.rateHz, head.sensorBud)
                     : "Put your AirPods in to see your head move")
                    .font(.subheadline)
            }
            Text(String(format: "tilt %.0f°   nod %.0f°   turn %.0f°", head.rollDeg, head.pitchDeg, head.yawDeg))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }

    private var connection: some View {
        Card(title: "Connection", systemImage: "airpods.pro") {
            ForEach(model.route) { row in
                HStack {
                    Text(row.label).foregroundStyle(.secondary)
                    Spacer()
                    Text(row.value).multilineTextAlignment(.trailing)
                }
                .font(.subheadline)
            }
        }
    }

    private var posture: some View {
        let measured = head.uprightSeconds + head.tiltedSeconds
        let share = measured > 0 ? head.uprightSeconds / measured : 0
        return Card(title: "Posture", systemImage: "figure.stand") {
            HStack(spacing: 20) {
                ZStack {
                    Circle().stroke(Color.primary.opacity(0.1), lineWidth: 12)
                    Circle()
                        .trim(from: 0, to: share)
                        .stroke(share > 0.7 ? Color.green : Theme.accent,
                                style: StrokeStyle(lineWidth: 12, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Text(measured > 0 ? "\(Int(share * 100))%" : "-").font(.title2.weight(.bold))
                        Text("upright").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 110, height: 110)
                VStack(alignment: .leading, spacing: 8) {
                    stat("Worn", Self.duration(head.wearSeconds))
                    stat("Upright", Self.duration(head.uprightSeconds))
                    stat("Head tilted", Self.duration(head.tiltedSeconds))
                }
            }
            Text("Measured since EDITH started, from your AirPods' motion. Sit straight and tap Recenter to set what upright means.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var today: some View {
        Card(title: "EDITH today", systemImage: "sparkles") {
            HStack {
                big("\(model.words)", "words heard")
                big("\(model.conversations)", "conversations")
                big("\(model.whispers)", "whispers")
            }
            HStack {
                big("\(model.bookmarks)", "bookmarks")
                big("\(head.gestureCount)", "gestures")
                big(suit.superior ? (suit.asleep ? "Asleep" : "On") : "Off", "Superior")
            }
        }
    }

    private var battery: some View {
        Card(title: "Battery", systemImage: "battery.75percent") {
            HStack {
                Text("iPhone").foregroundStyle(.secondary)
                Spacer()
                Text(model.phoneBattery >= 0 ? "\(Int(model.phoneBattery * 100))%" : "-")
            }
            .font(.subheadline)
            Text("Apple does not share AirPods battery or hardware health with apps. See it in the Batteries widget, or in Settings > your AirPods.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func stat(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Spacer()
            Text(value).font(.subheadline.monospacedDigit())
        }
    }

    private func big(_ value: String, _ label: String) -> some View {
        VStack {
            Text(value).font(.title3.weight(.bold).monospacedDigit())
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    static func duration(_ seconds: Double) -> String {
        let s = Int(seconds)
        if s < 60 { return "\(s)s" }
        if s < 3600 { return "\(s / 60)m \(s % 60)s" }
        return "\(s / 3600)h \((s % 3600) / 60)m"
    }
}
