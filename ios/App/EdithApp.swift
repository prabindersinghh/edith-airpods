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
                .toggleStyle(SwitchToggleStyle(tint: Theme.green))
                .preferredColorScheme(.dark)
        }
    }
}

/// EDITH's look: black and white like Apple's product pages, with colour used for meaning.
/// Every feature owns one of Apple's system colours, and the assistant itself glows in the
/// full spectrum when it is listening.
enum Theme {
    /// Interface chrome is white on black.
    static let accent = Color.white
    static let ink = Color.white
    static let canvas = Color.black
    /// Raised surfaces on the black canvas (Apple's dark grouped greys).
    static let card = Color(white: 0.11)
    static let cardRaised = Color(white: 0.15)
    static let hairline = Color.white.opacity(0.08)
    static let fill = Color.white.opacity(0.08)

    // Apple's system colours, one per feature family.
    static let blue = Color(uiColor: .systemBlue)
    static let red = Color(uiColor: .systemRed)
    static let green = Color(uiColor: .systemGreen)
    static let orange = Color(uiColor: .systemOrange)
    static let yellow = Color(uiColor: .systemYellow)
    static let purple = Color(uiColor: .systemPurple)
    static let pink = Color(uiColor: .systemPink)
    static let indigo = Color(uiColor: .systemIndigo)
    static let teal = Color(uiColor: .systemTeal)
    static let cyan = Color(uiColor: .systemCyan)
    static let mint = Color(uiColor: .systemMint)

    /// The assistant's spectrum, in the spirit of Apple Intelligence.
    static let spectrum: [Color] = [
        Color(red: 0.20, green: 0.55, blue: 1.00),
        Color(red: 0.62, green: 0.36, blue: 1.00),
        Color(red: 1.00, green: 0.33, blue: 0.62),
        Color(red: 1.00, green: 0.58, blue: 0.20),
        Color(red: 0.30, green: 0.85, blue: 1.00),
    ]

    static let spring = Animation.spring(response: 0.45, dampingFraction: 0.82)
    static let snappy = Animation.spring(response: 0.28, dampingFraction: 0.72)
}

/// Pure black with a faint light falling from the top, like a product shot.
struct Backdrop: View {
    var body: some View {
        ZStack {
            Theme.canvas
            RadialGradient(colors: [Color.white.opacity(0.07), .clear],
                           center: .top, startRadius: 0, endRadius: 520)
        }
        .ignoresSafeArea()
    }
}

extension View {
    /// Puts a List or Form on the EDITH canvas.
    func edithList() -> some View {
        scrollContentBackground(.hidden).background(Backdrop())
    }

    /// A rounded surface: Liquid Glass on iOS 26, a dark material card before that.
    @ViewBuilder
    func surface(cornerRadius: CGFloat = 24, tint: Color? = nil) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(iOS 26.0, *) {
            self.glassEffect(tint.map { Glass.regular.tint($0.opacity(0.18)) } ?? .regular, in: shape)
        } else {
            self
                .background(Theme.card, in: shape)
                .overlay(shape.strokeBorder(Theme.hairline, lineWidth: 1))
        }
    }

    /// Cards ease in and settle as they scroll into view.
    func scrollReveal() -> some View {
        scrollTransition(.interactive, axis: .vertical) { content, phase in
            content
                .opacity(phase.isIdentity ? 1 : 0.35)
                .scaleEffect(phase.isIdentity ? 1 : 0.94)
                .blur(radius: phase.isIdentity ? 0 : 2)
        }
    }
}

/// Launch arguments for README screenshots taken in the Simulator:
/// `-EDITHTab 3` opens a tab, `-EDITHDemo YES` shows EDITH as online without a microphone.
enum ScreenshotMode {
    static let demo = UserDefaults.standard.bool(forKey: "EDITHDemo")
    static let tab = UserDefaults.standard.integer(forKey: "EDITHTab")
}

struct ContentView: View {
    @EnvironmentObject var suit: Suit
    @State private var tab = ScreenshotMode.tab

    var body: some View {
        TabView(selection: $tab) {
            SuperiorView()
                .tabItem { Label("EDITH", systemImage: "sparkles") }
                .tag(0)
            RecallView()
                .tabItem { Label("Recall", systemImage: "brain.head.profile") }
                .tag(1)
            BriefView(briefing: suit.briefing)
                .tabItem { Label("Brief", systemImage: "headphones") }
                .tag(2)
            PodsView(head: suit.head)
                .tabItem { Label("AirPods", systemImage: "airpods.pro") }
                .tag(3)
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape.fill") }
                .tag(4)
        }
        .overlay { EdgeGlow(active: suit.inConversation || suit.capture != .none || suit.thinking
                                || (ScreenshotMode.demo && tab == 0),
                            thinking: suit.thinking) }
        .onAppear { AirPodsStage.shared.attach(suit.head) }
    }
}

/// A symbol in a coloured rounded square, like the icons in Settings.
struct SymbolTile: View {
    let systemImage: String
    let color: Color
    var size: CGFloat = 30

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: size * 0.5, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(
                LinearGradient(colors: [color.opacity(0.95), color.opacity(0.75)],
                               startPoint: .top, endPoint: .bottom),
                in: RoundedRectangle(cornerRadius: size * 0.26, style: .continuous))
    }
}

/// A card: coloured symbol, white title, then content, on glass.
struct Card<Content: View>: View {
    let title: String
    let systemImage: String
    var tint: Color = Theme.blue
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                SymbolTile(systemImage: systemImage, color: tint, size: 26)
                Text(title).font(.headline)
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .surface()
        .scrollReveal()
    }
}

/// A Control Center style tile: a coloured symbol over a short label.
struct TileButtonStyle: ButtonStyle {
    var tint: Color = Theme.blue

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(TileLabelStyle(tint: tint))
            .frame(maxWidth: .infinity, minHeight: 82)
            .background(configuration.isPressed ? tint.opacity(0.22) : Theme.fill,
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(configuration.isPressed ? tint.opacity(0.6) : Theme.hairline, lineWidth: 1))
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(Theme.snappy, value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, new in new }
    }
}

struct TileLabelStyle: LabelStyle {
    let tint: Color
    func makeBody(configuration: Configuration) -> some View {
        VStack(spacing: 8) {
            configuration.icon
                .font(.title2)
                .foregroundStyle(tint)
                .symbolRenderingMode(.hierarchical)
            configuration.title.font(.caption.weight(.semibold)).foregroundStyle(.white)
        }
    }
}

/// A Settings-style row: a symbol tile, a title and a detail.
struct IconRow: View {
    let title: String
    let systemImage: String
    let color: Color
    var detail: String = ""

    var body: some View {
        HStack(spacing: 12) {
            SymbolTile(systemImage: systemImage, color: color)
            Text(title)
            Spacer()
            if !detail.isEmpty { Text(detail).foregroundStyle(.secondary) }
        }
    }
}

/// The EDITH reactor, kept for the app icon look: white rings that breathe with your voice.
struct Reactor: View {
    var on: Bool
    var asleep: Bool = false
    var level: Double = 0
    @State private var spin = false

    var body: some View {
        GeometryReader { geo in
            let d = min(geo.size.width, geo.size.height)
            ZStack {
                Circle().fill(Color.black)
                Circle().strokeBorder(Color.white.opacity(0.15), lineWidth: d * 0.012)
                ForEach(0..<60, id: \.self) { i in
                    Capsule()
                        .fill(Color.white.opacity(i % 5 == 0 ? (on ? 0.9 : 0.3) : (on ? 0.45 : 0.15)))
                        .frame(width: d * (i % 5 == 0 ? 0.009 : 0.005), height: d * (i % 5 == 0 ? 0.043 : 0.027))
                        .offset(y: -d * 0.37)
                        .rotationEffect(.degrees(Double(i) * 6))
                }
                .rotationEffect(.degrees(spin ? 360 : 0))
                .animation(on && !asleep ? .linear(duration: 40).repeatForever(autoreverses: false) : .default,
                           value: spin)
                Circle()
                    .stroke(AngularGradient(colors: Theme.spectrum + [Theme.spectrum[0]], center: .center),
                            lineWidth: d * 0.07)
                    .frame(width: d * 0.61, height: d * 0.61)
                    .opacity(on ? 1 : 0.15)
                Circle()
                    .fill(Color.white.opacity(on ? 1 : 0.35))
                    .frame(width: d * 0.3, height: d * 0.3)
                    .scaleEffect(on && !asleep ? 1 + min(0.25, level * 1.5) : 1)
            }
            .frame(width: d, height: d)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .animation(.easeOut(duration: 0.2), value: level)
        .onAppear { spin = on }
        .onChange(of: on) { spin = on }
        .onChange(of: asleep) { spin = on && !asleep }
    }
}
