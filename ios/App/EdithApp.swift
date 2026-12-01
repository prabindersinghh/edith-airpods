import SwiftUI

@main
struct EdithApp: App {
    @StateObject private var settings: AppSettings
    @StateObject private var suit: Suit

    init() {
        let s = AppSettings()
        _settings = StateObject(wrappedValue: s)
        _suit = StateObject(wrappedValue: Suit(settings: s))
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(settings)
                .environmentObject(suit)
                .tint(Theme.accent)
        }
    }
}

enum Theme {
    /// EDITH cyan. Brighter on dark, deeper on light so text stays readable (like Apple's own tints).
    static let accent = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0.25, green: 0.80, blue: 1.0, alpha: 1)
        : UIColor(red: 0.00, green: 0.52, blue: 0.82, alpha: 1) })
    static let accentSoft = Color(red: 0.55, green: 0.92, blue: 1.0)
    static let red = Color(uiColor: .systemRed)
    static let green = Color(uiColor: .systemGreen)
    static let orange = Color(uiColor: .systemOrange)
    static let purple = Color(uiColor: .systemPurple)
    static let pink = Color(uiColor: .systemPink)
    static let indigo = Color(uiColor: .systemIndigo)
    /// Apple's grouped backgrounds: the canvas and the cards on it, in light and dark.
    static let canvas = Color(uiColor: .systemGroupedBackground)
    static let card = Color(uiColor: .secondarySystemGroupedBackground)
    static let fill = Color(uiColor: .tertiarySystemFill)
}

/// Apple's grouped canvas with a faint EDITH tint at the top, like the Fitness and Health apps.
struct Backdrop: View {
    var body: some View {
        ZStack {
            Theme.canvas
            LinearGradient(colors: [Theme.accent.opacity(0.10), .clear], startPoint: .top, endPoint: .center)
        }
        .ignoresSafeArea()
    }
}

extension View {
    /// Puts a List or Form on the EDITH canvas.
    func edithList() -> some View {
        scrollContentBackground(.hidden).background(Backdrop())
    }
}

struct ContentView: View {
    @EnvironmentObject var suit: Suit

    var body: some View {
        TabView {
            SuperiorView()
                .tabItem { Label("EDITH", systemImage: "circle.circle.fill") }
            RecallView()
                .tabItem { Label("Recall", systemImage: "brain.head.profile") }
            BriefView(briefing: suit.briefing)
                .tabItem { Label("Brief", systemImage: "headphones") }
            PodsView(head: suit.head)
                .tabItem { Label("AirPods", systemImage: "airpods.pro") }
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape.fill") }
        }
    }
}

/// A card in the style of Apple's Health and Fitness apps: coloured icon and title, then content.
struct Card<Content: View>: View {
    let title: String
    let systemImage: String
    var tint: Color = Theme.accent
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

/// A Control Center style tile: icon over a short label on a soft fill.
struct TileButtonStyle: ButtonStyle {
    var tint: Color = Theme.accent

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(TileLabelStyle(tint: tint))
            .frame(maxWidth: .infinity, minHeight: 74)
            .background(configuration.isPressed ? Theme.fill.opacity(1.6) : Theme.fill,
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

struct TileLabelStyle: LabelStyle {
    let tint: Color
    func makeBody(configuration: Configuration) -> some View {
        VStack(spacing: 6) {
            configuration.icon.font(.title3).foregroundStyle(tint)
            configuration.title.font(.caption.weight(.semibold)).foregroundStyle(.primary)
        }
    }
}

/// A Settings-style row: a white symbol on a coloured rounded square, a title and a detail.
struct IconRow: View {
    let title: String
    let systemImage: String
    let color: Color
    var detail: String = ""

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(color, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            Text(title)
            Spacer()
            if !detail.isEmpty { Text(detail).foregroundStyle(.secondary) }
        }
    }
}

/// The EDITH reactor, drawn live: the same design as the app icon. When on, the tick ring
/// turns slowly and the cyan ring breathes with your voice.
struct Reactor: View {
    var on: Bool
    var asleep: Bool = false
    /// Mic loudness, 0...1.
    var level: Double = 0
    @State private var spin = false

    private var glow: Double { on ? (asleep ? 0.25 : 0.65 + min(0.35, level * 2)) : 0.08 }

    var body: some View {
        GeometryReader { geo in
            let d = min(geo.size.width, geo.size.height)
            ZStack {
                Circle().fill(Color(red: 0.03, green: 0.06, blue: 0.10))
                Circle().strokeBorder(Color(red: 0.16, green: 0.30, blue: 0.42), lineWidth: d * 0.012)

                ticks(d)
                    .rotationEffect(.degrees(spin ? 360 : 0))
                    .animation(on && !asleep ? .linear(duration: 40).repeatForever(autoreverses: false)
                                             : .default, value: spin)

                Circle()
                    .stroke(Theme.accent.opacity(on ? 1 : 0.25), lineWidth: d * 0.088)
                    .frame(width: d * 0.61, height: d * 0.61)
                    .shadow(color: Theme.accent.opacity(glow), radius: d * 0.09)
                Circle()
                    .stroke(Color.white.opacity(on ? 0.85 : 0.2), lineWidth: d * 0.018)
                    .frame(width: d * 0.61, height: d * 0.61)

                Circle().fill(Color.black).frame(width: d * 0.49, height: d * 0.49)
                Circle()
                    .fill(Color.white.opacity(on ? 1 : 0.35))
                    .frame(width: d * 0.36, height: d * 0.36)
                    .shadow(color: Theme.accent.opacity(glow * 0.8), radius: d * 0.06)
                Circle()
                    .fill(RadialGradient(colors: [Theme.accentSoft, Theme.accent], center: .center,
                                         startRadius: 0, endRadius: d * 0.075))
                    .frame(width: d * 0.15, height: d * 0.15)
                    .opacity(on ? 1 : 0.4)
                    .scaleEffect(on && !asleep ? 1 + min(0.25, level * 1.5) : 1)
            }
            .frame(width: d, height: d)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .animation(.easeOut(duration: 0.2), value: level)
        .animation(.easeInOut(duration: 0.4), value: on)
        .onAppear { spin = on }
        .onChange(of: on) { spin = on }
        .onChange(of: asleep) { spin = on && !asleep }
    }

    private func ticks(_ d: CGFloat) -> some View {
        ZStack {
            ForEach(0..<60, id: \.self) { i in
                let long = i % 5 == 0
                Capsule()
                    .fill(long ? Theme.accentSoft.opacity(on ? 0.95 : 0.35)
                               : Theme.accent.opacity(on ? 0.55 : 0.2))
                    .frame(width: d * (long ? 0.009 : 0.005), height: d * (long ? 0.043 : 0.027))
                    .offset(y: -d * (long ? 0.365 : 0.373))
                    .rotationEffect(.degrees(Double(i) * 6))
            }
        }
        .drawingGroup()   // one GPU layer, so spinning 60 ticks costs nothing
    }
}
