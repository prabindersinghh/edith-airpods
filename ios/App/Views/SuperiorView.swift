import EdithCore
import SwiftUI

struct SuperiorView: View {
    @EnvironmentObject var suit: Suit
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    hero
                    if !Self.naturalVoice { voiceTip }
                    LiveCard(listener: suit.listener)
                    if !suit.conversation.isEmpty { talkPanel }
                    if suit.call != nil { callPanel }
                    quickActions
                    more
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .background(Backdrop())
            .navigationTitle(settings.name)
            .navigationBarTitleDisplayMode(.large)
            .fullScreenCover(isPresented: $suit.lookRequested) {
                CameraPicker { image in
                    suit.lookRequested = false
                    guard let image = image else { return }
                    let s = settings
                    Task {
                        let line = await Look.analyse(image, settings: s)
                        await MainActor.run { suit.say(line) }
                    }
                }
                .ignoresSafeArea()
            }
        }
    }

    // MARK: Hero: the reactor is the power button

    /// On, or shown as on for README screenshots.
    private var isOn: Bool { suit.superior || ScreenshotMode.demo }

    private var statusTitle: String {
        if ScreenshotMode.demo { return "Listening" }
        if !suit.superior { return "Superior Mode off" }
        if suit.asleep { return "Asleep" }
        if suit.call != nil { return "On call with \(suit.call?.label ?? "")" }
        if suit.thinking { return "Thinking" }
        if suit.inConversation { return "Listening to you" }
        return "Online"
    }

    private var statusHint: String {
        if ScreenshotMode.demo { return "Say \"\(settings.name)\" and talk." }
        if !suit.superior { return "Tap Start to bring \(settings.name) online" }
        if suit.asleep { return "Say \"\(settings.name), wake up\" or tap the reactor" }
        return "Say \"\(settings.name)\" and talk."
    }

    private var hero: some View {
        VStack(spacing: 18) {
            ZStack {
                HeroAura(listener: suit.listener, on: isOn && !suit.asleep)
                    .frame(width: 340, height: 340)
                AirPodsView(model: AirPodsStage.shared.scene)
                    .frame(height: 290)
                    .scaleEffect(isOn ? 1 : 0.92)
                    .opacity(isOn ? 1 : 0.75)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 300)
            .onAppear { AirPodsStage.shared.scene.setActive(isOn && !suit.asleep) }
            .onChange(of: suit.superior) { AirPodsStage.shared.scene.setActive(isOn && !suit.asleep) }
            .onChange(of: suit.asleep) { AirPodsStage.shared.scene.setActive(isOn && !suit.asleep) }
            .accessibilityHidden(true)

            VStack(spacing: 6) {
                HStack(spacing: 10) {
                    if isOn && !suit.asleep {
                        HeroBars(listener: suit.listener)
                            .transition(.scale.combined(with: .opacity))
                    }
                    Text(statusTitle)
                        .font(.title2.weight(.semibold))
                        .contentTransition(.opacity)
                    if suit.thinking {
                        Image(systemName: "sparkles")
                            .foregroundStyle(LinearGradient(colors: Theme.spectrum, startPoint: .leading, endPoint: .trailing))
                            .symbolEffect(.pulse, options: .repeating)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                Text(statusHint)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .contentTransition(.opacity)
            }
            .animation(Theme.spring, value: statusTitle)
            .animation(Theme.spring, value: suit.thinking)

            powerButton

            if !suit.problem.isEmpty {
                Label(suit.problem, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(Theme.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(Theme.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity)
        .animation(Theme.spring, value: suit.superior)
        .animation(Theme.spring, value: suit.problem)
    }

    /// Start is a white pill, like Apple's primary buttons on black. Once on, it becomes glass.
    @ViewBuilder
    private var powerButton: some View {
        let on = isOn
        Button {
            suit.toggle()
        } label: {
            Label(on ? "Turn Off" : "Start \(settings.name)", systemImage: "power")
                .font(.headline)
                .foregroundStyle(on ? Color.white : Color.black)
                .padding(.horizontal, 28)
                .padding(.vertical, 14)
                .background {
                    if !on { Capsule().fill(Color.white) }
                }
                .contentTransition(.opacity)
        }
        .buttonStyle(ReactorPressStyle())
        .modifier(GlassIf(active: on))
        .sensoryFeedback(.impact(weight: .medium), trigger: suit.superior)
        .accessibilityLabel(on ? "Turn Superior Mode off" : "Turn Superior Mode on")
    }

    // MARK: Voice tip

    private static let naturalVoice = AudioHub.hasNaturalVoice

    private var voiceTip: some View {
        Card(title: "Make her sound human", systemImage: "waveform.badge.plus", tint: Theme.pink) {
            Text("Your iPhone only has the basic robotic voice. Download a natural one, free, once:")
                .font(.subheadline)
            Text("Settings > Accessibility > Read & Speak > Voices > English > pick one marked Premium (for example Zoe or Ava), then reopen EDITH.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var talkPanel: some View {
        Card(title: "Talking with \(settings.name)", systemImage: "bubble.left.and.bubble.right.fill", tint: Theme.blue) {
            ForEach(suit.conversation.suffix(6)) { line in
                Text(line.text)
                    .font(.callout)
                    .foregroundStyle(line.fromUser ? Color.secondary : Theme.accent)
                    .frame(maxWidth: .infinity, alignment: line.fromUser ? .trailing : .leading)
            }
        }
    }

    // MARK: Quick actions (Control Center style)

    private var quickActions: some View {
        Card(title: "Quick Actions", systemImage: "square.grid.2x2.fill", tint: Theme.blue) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                actionButton("Talk", "mic.fill", Theme.blue) { suit.startCapture(.askEdith) }
                actionButton("Whisper", "sparkles", Theme.purple) { suit.whisper(manual: true) }
                actionButton("Look", "camera.viewfinder", Theme.teal) { suit.lookRequested = true }
                actionButton("Bookmark", "bookmark.fill", Theme.orange) { suit.bookmark() }
                actionButton(suit.asleep ? "Wake" : "Sleep", suit.asleep ? "sun.max.fill" : "moon.fill",
                             suit.asleep ? Theme.yellow : Theme.indigo) {
                    if suit.asleep { suit.wake(greeting: true) } else { suit.goToSleep() }
                }
                Button(action: { suit.stopEverything() }) { Label("Stop", systemImage: "stop.fill") }
                    .buttonStyle(TileButtonStyle(tint: Theme.red))
            }
        }
    }

    // MARK: More (Settings-style drill-down, so the home screen stays calm)

    private var more: some View {
        VStack(spacing: 0) {
            link("Whisper Copilot", "ear.badge.waveform", Theme.indigo, settings.copilotMode.label) {
                detail("Whisper Copilot") { copilot }
            }
            Divider().overlay(Theme.hairline).padding(.leading, 58)
            link("Voice Lines", "phone.connection.fill", Theme.green, suit.call?.label ?? "") {
                detail("Voice Lines") { lines }
            }
            Divider().overlay(Theme.hairline).padding(.leading, 58)
            link("Speech Coach", "metronome.fill", Theme.orange, settings.coachOn ? "On" : "Off") {
                detail("Speech Coach") { coach }
            }
            Divider().overlay(Theme.hairline).padding(.leading, 58)
            link("Head Gestures", "airpods.pro", Theme.purple, "") {
                detail("Head Gestures") { GesturesCard(head: suit.head) }
            }
            Divider().overlay(Theme.hairline).padding(.leading, 58)
            link("Activity", "list.bullet.rectangle.fill", Color(uiColor: .systemGray), "") {
                detail("Activity") { logPanel }
            }
        }
        .surface()
        .scrollReveal()
    }

    private func link<D: View>(_ title: String, _ icon: String, _ color: Color, _ value: String,
                               @ViewBuilder destination: @escaping () -> D) -> some View {
        NavigationLink(destination: destination) {
            HStack {
                IconRow(title: title, systemImage: icon, color: color, detail: value)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func detail<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        ScrollView {
            content().padding()
        }
        .background(Backdrop())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: Copilot

    private var copilot: some View {
        Card(title: "Whisper Copilot", systemImage: "ear.badge.waveform", tint: Theme.indigo) {
            if !suit.lastWhisper.isEmpty {
                Text(suit.lastWhisper).font(.body.weight(.medium))
            }
            if !suit.lastAnswer.isEmpty {
                Text(suit.lastAnswer).font(.callout).foregroundStyle(.secondary)
            }
            HStack {
                actionButton("Whisper me", "sparkles") { suit.whisper(manual: true) }
                actionButton("Talk", "mic.fill") { suit.startCapture(.askEdith) }
            }
            HStack {
                actionButton("Bookmark", "bookmark") { suit.bookmark() }
                actionButton("Stop", "stop.fill") { suit.stopEverything() }
            }
            Picker("Mode", selection: $settings.copilotMode) {
                ForEach(CopilotMode.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.menu)
            Toggle("Auto-whisper when a question comes up", isOn: $settings.autoWhisper)
                .font(.subheadline)
        }
    }

    // MARK: Voice lines

    private var lines: some View {
        Card(title: "Voice Lines", systemImage: "phone.connection.fill", tint: Theme.green) {
            Text("Say \"connect me to Claude\" or \"connect me to ChatGPT\". Say \"disconnect\" or shake your head to end.")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                actionButton("Claude", "phone.fill") { suit.startCall(.claude) }
                actionButton("ChatGPT", "phone.fill") { suit.startCall(.chatgpt) }
                actionButton("Meta AI", "phone.fill") { suit.startCall(.llama) }
            }
        }
    }

    private var callPanel: some View {
        Card(title: "On call with \(suit.call?.label ?? "")", systemImage: "phone.fill", tint: Theme.green) {
            ForEach(suit.callLines.suffix(6)) { line in
                Text(line.text)
                    .font(.callout)
                    .foregroundStyle(line.fromUser ? Color.secondary : Theme.accent)
                    .frame(maxWidth: .infinity, alignment: line.fromUser ? .trailing : .leading)
            }
            Button(role: .destructive) {
                suit.endCall()
            } label: {
                Label("Hang up", systemImage: "phone.down.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.red)
        }
    }

    // MARK: Coach

    private var coach: some View {
        Card(title: "Speech Coach", systemImage: "metronome.fill", tint: Theme.orange) {
            Toggle("Coach me while I talk", isOn: $settings.coachOn)
            HStack {
                stat("\(suit.wpm)", "words/min")
                stat("\(suit.fillersLastMinute)", "fillers/min")
                stat("\(settings.maxWPM)", "pace limit")
            }
            if !suit.coachNote.isEmpty {
                Text(suit.coachNote).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var logPanel: some View {
        Card(title: "Log", systemImage: "list.bullet.rectangle.fill", tint: Color(uiColor: .systemGray)) {
            ForEach(suit.log.suffix(8).reversed()) { line in
                Text("\(line.t.formatted(date: .omitted, time: .standard))  \(line.text)")
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Pieces

    private func actionButton(_ title: String, _ icon: String, _ tint: Color = Theme.blue,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
        }
        .buttonStyle(TileButtonStyle(tint: tint))
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack {
            Text(value).font(.title3.weight(.bold).monospacedDigit())
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func legend(_ gesture: String, _ action: String) -> some View {
        HStack {
            Text(gesture).font(.caption.weight(.semibold))
            Spacer()
            Text(action).font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// The reactor sinks slightly when pressed, like a physical button.
struct ReactorPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

/// The reactor, redrawn only for mic level changes, not the whole screen.
struct ListeningReactor: View {
    @ObservedObject var listener: Listener
    let on: Bool
    let asleep: Bool

    var body: some View {
        Reactor(on: on, asleep: asleep, level: Double(listener.level) * 6)
    }
}

/// What she is hearing right now. Observes the listener directly so only this card redraws.
struct LiveCard: View {
    @ObservedObject var listener: Listener
    @EnvironmentObject var suit: Suit
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        Card(title: "Live", systemImage: "waveform", tint: Theme.red) {
            HStack {
                Text(listener.status).font(.subheadline)
                Spacer()
                if suit.thinking { ProgressView().controlSize(.small) }
            }
            ProgressView(value: Double(min(1, listener.level * 8)))
                .tint(LinearGradient(colors: Theme.spectrum, startPoint: .leading, endPoint: .trailing))
            if suit.asleep {
                Label("Asleep. Say \"\(settings.name), wake up\" or hold the stem and say \"\(settings.name) on\".",
                      systemImage: "moon.zzz")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else if suit.capture != .none {
                Label("Listening for your question...", systemImage: "ear")
                    .foregroundStyle(Theme.accent)
            } else if suit.inConversation {
                Label("Go ahead, just talk. Interrupt her any time.", systemImage: "bubble.left.and.bubble.right.fill")
                    .foregroundStyle(Theme.accent)
            }
            Text(listener.partial.isEmpty ? "..." : listener.partial)
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(4)
            if !listener.lastError.isEmpty {
                Text(listener.lastError).font(.caption).foregroundStyle(Theme.red)
            }
        }
    }
}

/// Head gestures, observing the motion stream directly.
struct GesturesCard: View {
    @ObservedObject var head: HeadMotion

    var body: some View {
        Card(title: "Head Gestures", systemImage: "airpods.pro", tint: Theme.purple) {
            HStack {
                Circle().fill(head.isStreaming ? Theme.green : Color.gray).frame(width: 8, height: 8)
                Text(head.isStreaming ? String(format: "AirPods motion %.0f Hz", head.rateHz)
                                      : "No head motion (AirPods in, Superior on?)")
                    .font(.subheadline)
            }
            Text(String(format: "roll %.0f°   pitch %.0f°   yaw %.0f°", head.rollDeg, head.pitchDeg, head.yawDeg))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
            Text("Last: \(head.lastGesture)").font(.subheadline.weight(.semibold))
            VStack(alignment: .leading, spacing: 3) {
                legend("Tilt right + hold", "whisper me")
                legend("Tilt left + hold", "bookmark this moment")
                legend("Double nod", "ask EDITH / ask about the briefing")
                legend("Shake", "stop / hang up")
            }
        }
    }

    private func legend(_ gesture: String, _ action: String) -> some View {
        HStack {
            Text(gesture).font(.caption.weight(.semibold))
            Spacer()
            Text(action).font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// The hero's colour cloud, redrawn only when the mic level changes.
struct HeroAura: View {
    @ObservedObject var listener: Listener
    let on: Bool

    var body: some View {
        Aura(on: on, level: Double(listener.level) * 6)
    }
}

/// Voice bars next to the status, driven by the microphone.
struct HeroBars: View {
    @ObservedObject var listener: Listener

    var body: some View {
        VoiceBars(level: Double(listener.level))
            .foregroundStyle(LinearGradient(colors: Theme.spectrum, startPoint: .leading, endPoint: .trailing))
    }
}

/// Liquid Glass on iOS 26 when active; nothing otherwise.
struct GlassIf: ViewModifier {
    let active: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if active {
            content.surface(cornerRadius: 30)
        } else {
            content
        }
    }
}
