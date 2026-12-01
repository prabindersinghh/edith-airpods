import SwiftUI

/// A soft, living cloud of colour behind the AirPods. Grey and still when EDITH is off,
/// the full spectrum when she is on, and brighter while you speak.
struct Aura: View {
    var on: Bool
    /// Mic loudness, 0...1.
    var level: Double = 0

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !on)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            ZStack {
                MeshGradient(width: 3, height: 3, points: Self.points(t), colors: colors)
            }
            .mask(Circle().fill(RadialGradient(colors: [.white, .white.opacity(0)],
                                               center: .center, startRadius: 0, endRadius: 170)))
            .blur(radius: 36)
            .scaleEffect(on ? 1 + min(0.18, level * 1.2) : 0.85)
            .opacity(on ? 0.9 : 0.35)
        }
        .animation(.easeOut(duration: 0.25), value: level)
        .animation(.easeInOut(duration: 0.8), value: on)
        .allowsHitTesting(false)
    }

    private var colors: [Color] {
        let s = Theme.spectrum
        if !on {
            return Array(repeating: Color(white: 0.35), count: 4) + [Color(white: 0.55)]
                + Array(repeating: Color(white: 0.35), count: 4)
        }
        return [s[0], s[1], s[2],
                s[4], .white, s[3],
                s[2], s[0], s[1]]
    }

    /// Mesh points that drift slowly so the colours swirl.
    private static func points(_ t: Double) -> [SIMD2<Float>] {
        func w(_ base: Float, _ phase: Double, _ amp: Float = 0.12) -> Float {
            base + amp * Float(sin(t * 0.7 + phase))
        }
        return [
            [0, 0], [w(0.5, 0), 0], [1, 0],
            [0, w(0.5, 1.3)], [w(0.5, 2.1, 0.18), w(0.5, 0.4, 0.18)], [1, w(0.5, 2.7)],
            [0, 1], [w(0.5, 3.4), 1], [1, 1],
        ]
    }
}

/// The screen edge glows in the spectrum while EDITH is listening or thinking,
/// the way Siri does on iPhone. It never blocks touches.
struct EdgeGlow: View {
    var active: Bool
    var thinking: Bool = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !active)) { context in
            let angle = context.date.timeIntervalSinceReferenceDate * (thinking ? 160 : 70)
            let gradient = AngularGradient(colors: Theme.spectrum + [Theme.spectrum[0]],
                                           center: .center, angle: .degrees(angle))
            let shape = RoundedRectangle(cornerRadius: 54, style: .continuous)
            ZStack {
                shape.strokeBorder(gradient, lineWidth: 14).blur(radius: 18)
                shape.strokeBorder(gradient, lineWidth: 6).blur(radius: 6)
                shape.strokeBorder(gradient, lineWidth: 2)
            }
        }
        .ignoresSafeArea()
        .opacity(active ? 1 : 0)
        .animation(.easeInOut(duration: 0.5), value: active)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A row of bars that dance with the microphone.
struct VoiceBars: View {
    var level: Double
    var count = 5

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<count, id: \.self) { i in
                let shape = [0.45, 0.8, 1.0, 0.7, 0.5][i % 5]
                Capsule()
                    .fill(.foreground)
                    .frame(width: 3, height: max(4, 22 * min(1, level * 6) * shape))
            }
        }
        .frame(height: 22)
        .animation(.spring(response: 0.18, dampingFraction: 0.6), value: level)
    }
}
