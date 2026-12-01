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

/// Gathers the numbers for the AirPods tab.
final class PodsModel: ObservableObject {
    @Published var route: [InfoRow] = []
    @Published var words = 0
    @Published var conversations = 0
    @Published var whispers = 0
    @Published var bookmarks = 0
    @Published var phoneBattery: Float = -1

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
    @State private var recenters = 0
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
            head.start()
            model.refresh(suit)
        }
        .onDisappear {
            if !suit.superior { head.stop() }
        }
        .onReceive(tick) { _ in model.refresh(suit) }
    }

    private var live3D: some View {
        VStack(spacing: 14) {
            ZStack {
                Aura(on: head.isStreaming || ScreenshotMode.demo)
                    .frame(width: 320, height: 320)
                AirPodsView(model: AirPodsStage.shared.scene)
                    .frame(height: 300)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 300)
            .onAppear { AirPodsStage.shared.scene.setActive(head.isStreaming) }
            .onChange(of: head.isStreaming) { AirPodsStage.shared.scene.setActive(head.isStreaming) }

            HStack(spacing: 8) {
                Circle()
                    .fill(head.isStreaming ? Theme.green : Color.gray)
                    .frame(width: 8, height: 8)
                    .shadow(color: head.isStreaming ? Theme.green : .clear, radius: 4)
                Text(head.isStreaming
                     ? String(format: "Following your head · %.0f Hz · %@ bud", head.rateHz, head.sensorBud)
                     : "Put your AirPods in to see them follow your head")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .contentTransition(.opacity)
            }
            .animation(Theme.spring, value: head.isStreaming)

            HStack(spacing: 10) {
                angle("Tilt", head.rollDeg, Theme.blue)
                angle("Nod", head.pitchDeg, Theme.purple)
                angle("Turn", head.yawDeg, Theme.pink)
            }

            Button {
                AirPodsStage.shared.recenter()
                head.setUpright()
                recenters += 1
            } label: {
                Label("Recenter", systemImage: "scope")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.plain)
            .surface(cornerRadius: 22)
            .sensoryFeedback(.success, trigger: recenters)
        }
    }

    private func angle(_ label: String, _ degrees: Double, _ color: Color) -> some View {
        VStack(spacing: 4) {
            Text(String(format: "%.0f°", degrees))
                .font(.title3.weight(.semibold).monospacedDigit())
                .contentTransition(.numericText(value: degrees))
                .animation(.snappy, value: Int(degrees))
            Text(label).font(.caption).foregroundStyle(color)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .surface(cornerRadius: 18)
    }

    private var connection: some View {
        Card(title: "Connection", systemImage: "airpods.pro", tint: Theme.blue) {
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
        return Card(title: "Posture", systemImage: "figure.stand", tint: Theme.green) {
            HStack(spacing: 20) {
                ZStack {
                    Circle().stroke(Color.white.opacity(0.08), lineWidth: 12)
                    Circle()
                        .trim(from: 0, to: share)
                        .stroke(AngularGradient(colors: [Theme.mint, Theme.green, Theme.mint], center: .center),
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
        Card(title: "EDITH today", systemImage: "sparkles", tint: Theme.purple) {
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
        Card(title: "Battery", systemImage: "battery.75percent", tint: Theme.mint) {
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
