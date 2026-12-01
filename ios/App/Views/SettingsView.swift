import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var suit: Suit
    @State private var googleSignedIn = GoogleAuth.shared.isSignedIn
    @State private var googleError = ""

    /// Looked up once per launch: these lists are slow to build and never change while running.
    private static let languages: [String] = {
        let all = Listener.supportedLocales()
        let preferred = ["en-IN", "hi-IN", "en-US", "en-GB"].filter { all.contains($0) }
        return preferred + all.filter { !preferred.contains($0) }
    }()
    private static let voices = AudioHub.choosableVoices()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Brain", selection: $settings.brain) {
                        ForEach(BrainChoice.allCases) { Text($0.label).tag($0) }
                    }
                    Text(settings.usesAppleBrain
                         ? "Using Apple on-device: \(AppleBrain.status)"
                         : (settings.hasAnthropicKey ? "Using Claude: ready" : "Claude needs an API key below"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Toggle("EDITH-Tiny action model", isOn: $settings.useTiny)
                    Text(EdithTiny.isInstalled
                         ? "EDITH-Tiny installed: actions run on our own on-device model."
                         : "EDITH-Tiny not found. Put the model folder in Files > On My iPhone > EDITH > EDITH-Tiny.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    NavigationLink {
                        EarBenchView()
                    } label: {
                        Label("EarBench: test the models on this iPhone", systemImage: "gauge.with.dots.needle.67percent")
                    }
                    SecureField("Anthropic API key (sk-ant-...)", text: $settings.anthropicKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Meta Llama API key (LLM|...)", text: $settings.llamaKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("OpenAI API key (sk-...)", text: $settings.openAIKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("Brain")
                } footer: {
                    Text("Automatic uses Apple's free on-device model unless you add a Claude key. No key needed. Without keys, \"connect me to Claude\" or \"ChatGPT\" opens those apps on your iPhone. Keys are stored in the Keychain.")
                }

                // Grouped so the Form stays within SwiftUI's ten-section limit.
                Group {
                    Section {
                        TextField("iOS client ID (….apps.googleusercontent.com)", text: $settings.googleClientID)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(.footnote)
                        if googleSignedIn {
                            LabeledContent("Status", value: "Connected")
                            Button("Disconnect Google", role: .destructive) {
                                GoogleAuth.shared.signOut()
                                googleSignedIn = false
                            }
                        } else {
                            Button {
                                Task { @MainActor in
                                    do {
                                        try await GoogleAuth.shared.signIn()
                                        googleSignedIn = true
                                        googleError = ""
                                    } catch {
                                        googleError = error.localizedDescription
                                    }
                                }
                            } label: {
                                Label("Sign in with Google", systemImage: "person.crop.circle.badge.checkmark")
                            }
                            .disabled(settings.googleClientID.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                        if !googleError.isEmpty {
                            Text(googleError).font(.caption).foregroundStyle(Theme.red)
                        }
                    } header: {
                        Text("Google: Gmail and Drive")
                    } footer: {
                        Text("Free, one time: console.cloud.google.com > new project > enable Gmail API and Google Drive API > OAuth consent screen (External, add yourself as a test user) > Credentials > Create OAuth client ID > iOS, bundle ID com.prabindersingh.edith. Paste the client ID here and sign in. Calendar and reminders use the iPhone's own apps, including synced Google calendars.")
                    }

                    Section {
                        Toggle("Triple-press the stem to talk", isOn: $settings.stemControl)
                    } header: {
                        Text("AirPods stem")
                    } footer: {
                        Text("Triple-press: EDITH listens (wakes her if asleep, cuts her off if talking). Double-press: stop. Works because EDITH becomes the \"Now Playing\" app while Superior Mode is on, so turning her on pauses other music. If you start music, she keeps listening and the presses go back to the music until it stops. Applies next time you turn on Superior Mode.")
                    }
                }

                Section("Models") {
                    LabeledContent("Fast (conversation, whispers, calls)") {
                        TextField("model", text: $settings.fastModel).multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Smart (memory, briefings)") {
                        TextField("model", text: $settings.smartModel).multilineTextAlignment(.trailing)
                    }
                    LabeledContent("ChatGPT model") {
                        TextField("model", text: $settings.openAIModel).multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Meta Llama model") {
                        TextField("model", text: $settings.llamaModel).multilineTextAlignment(.trailing)
                    }
                }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

                Section {
                    LabeledContent("Her name") {
                        TextField("EDITH", text: $settings.assistantName).multilineTextAlignment(.trailing)
                    }
                    LabeledContent("She calls you") {
                        TextField("e.g. Prabinder, boss", text: $settings.callMe).multilineTextAlignment(.trailing)
                    }
                    Toggle("Keep talking without the wake word", isOn: $settings.followUps)
                    Toggle("Greet me when Superior Mode starts", isOn: $settings.greetOnStart)
                    Picker("Voice", selection: $settings.voiceID) {
                        Text("Automatic (best installed)").tag("")
                        ForEach(Self.voices, id: \.identifier) { v in
                            Text("\(v.name) · \(v.language) · \(AudioHub.qualityLabel(v))").tag(v.identifier)
                        }
                    }
                    if NaturalVoice.available {
                        Toggle("Natural neural voice (Kokoro, on-device)", isOn: $settings.naturalVoiceOn)
                            .onChange(of: settings.naturalVoiceOn) { suit.applyNaturalVoice() }
                        if settings.naturalVoiceOn {
                            Picker("Neural voice", selection: $settings.naturalVoiceID) {
                                ForEach(NaturalVoice.voices, id: \.id) { Text($0.label).tag($0.id) }
                            }
                            .onChange(of: settings.naturalVoiceID) { suit.applyNaturalVoice() }
                            Text(suit.naturalVoiceStatus).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Button("Test voice") {
                        let who = settings.callMe.isEmpty ? "" : ", \(settings.callMe)"
                        suit.say("Good evening\(who). \(settings.name) online. What are we doing today?")
                    }
                } header: {
                    Text("Personality and voice")
                } footer: {
                    Text("She also answers to \"Jarvis\". For the most natural voice, download one: iPhone Settings > Accessibility > Read & Speak > Voices > English > pick a Premium or Enhanced voice (for example English (India)), then choose it here.")
                }

                Section {
                    Text("1. iPhone Settings > your AirPods > Press and Hold AirPods: set one side (say Left) to Siri. Keep the other on Noise Control.")
                    Text("2. Hold that stem and say \"\(settings.name) on\". She wakes and listens. \"Hey Siri, \(settings.name) on\" works too.")
                    Text("3. To end: \"okay that's enough, you can go off\". To bring her back without the stem: \"\(settings.name), wake up\".")
                } header: {
                    Text("Press and hold to wake")
                } footer: {
                    Text("Apple lets apps use the press-and-hold only through Siri. Superior Mode must be on (she can be asleep): turn it on once and leave it running.")
                }
                .font(.callout)

                Section {
                    TextField("Who you are, what you're working on, what you care about",
                              text: $settings.aboutMe, axis: .vertical)
                        .lineLimit(3...8)
                } header: {
                    Text("About you")
                } footer: {
                    Text("Sent with every request so whispers and briefings fit you.")
                }

                Section("Listening") {
                    Picker("Microphone", selection: $settings.micSource) {
                        ForEach(MicSource.allCases) { Text($0.label).tag($0) }
                    }
                    Picker("Language", selection: $settings.localeID) {
                        ForEach(Self.languages, id: \.self) { Text($0).tag($0) }
                    }
                    Toggle("Prefer on-device recognition", isOn: $settings.preferOnDevice)
                    Toggle("Save to Total Recall", isOn: $settings.recordRecall)
                    Toggle("Meeting autopilot (summary + action items)", isOn: $settings.autopilotOn)
                    Toggle("Heads-up before meetings and when to leave", isOn: $settings.nudgesOn)
                    NavigationLink {
                        VoiceBenchView()
                    } label: {
                        Label("Record EarBench-Voice", systemImage: "waveform.badge.mic")
                    }
                    Text("Changes apply the next time you turn on Superior Mode.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section {
                    Toggle("Posture coach", isOn: $settings.postureOn)
                    Toggle("Sound alerts (doorbell, alarms, sirens, horns)", isOn: $settings.soundAlertsOn)
                    NavigationLink {
                        ReaderView(reader: suit.reader)
                    } label: {
                        Label("Learn While Walking", systemImage: "book")
                    }
                } header: {
                    Text("Companion")
                } footer: {
                    Text("Also by voice: \"translate … to Punjabi\", \"translator on\", \"what's my heart rate\", \"remember this place\", \"walk me to …\", \"what's in front of me\".")
                }
                .onChange(of: settings.postureOn) { suit.applyFeatureSettings() }
                .onChange(of: settings.soundAlertsOn) { suit.applyFeatureSettings() }

                Section {
                    TextField("Laptop address (e.g. 192.168.1.20)", text: $settings.laptopHost)
                        .keyboardType(.numbersAndPunctuation)
                        .textInputAutocapitalization(.never)
                    TextField("Pairing code", text: $settings.laptopCode)
                        .keyboardType(.numberPad)
                    VStack(alignment: .leading) {
                        Text("Head mouse speed")
                        Slider(value: $settings.headMouseSensitivity, in: 0.3...3.0)
                    }
                } header: {
                    Text("Laptop")
                } footer: {
                    Text("Run desk/edith_desk.py on your laptop (same Wi-Fi). Then: \"laptop mouse on\", \"on my laptop open chrome\", \"on my laptop next slide\".")
                }
                .onChange(of: settings.laptopHost) { suit.applyFeatureSettings() }
                .onChange(of: settings.laptopCode) { suit.applyFeatureSettings() }
                .onChange(of: settings.headMouseSensitivity) { suit.applyFeatureSettings() }

                Section("Whisper voice") {
                    VStack(alignment: .leading) {
                        Text("Speed")
                        Slider(value: $settings.whisperRate, in: 0.42...0.65)
                    }
                    VStack(alignment: .leading) {
                        Text("Volume")
                        Slider(value: $settings.whisperVolume, in: 0.2...1.0)
                    }
                }

                Section {
                    Stepper("Pace limit: \(settings.maxWPM) wpm", value: $settings.maxWPM, in: 120...240, step: 5)
                    Stepper("Filler limit: \(settings.fillerLimit) per minute", value: $settings.fillerLimit, in: 1...10)
                    TextField("Filler words, comma separated", text: $settings.fillers, axis: .vertical)
                        .textInputAutocapitalization(.never)
                    Toggle("Speak the nudge instead of a tone", isOn: $settings.coachSpeaks)
                } header: {
                    Text("Speech coach")
                } footer: {
                    Text("The coach hears everything the mic hears, so it is most accurate when you are the one talking.")
                }

                Section {
                    Toggle("Head gestures", isOn: $settings.gesturesOn)
                    Toggle("Swap left and right tilt", isOn: $settings.swapTilt)
                    VStack(alignment: .leading) {
                        Text(String(format: "Movement needed: %.1fx", settings.gestureSensitivity))
                        Slider(value: $settings.gestureSensitivity, in: 0.6...1.6)
                    }
                } header: {
                    Text("Gestures")
                } footer: {
                    Text("If gestures fire by accident, raise the movement needed. Watch the Head gestures panel to test.")
                }

                Section("About") {
                    LabeledContent("Version", value: "\(AppInfo.version) (\(AppInfo.gitSHA))")
                    Text("Memory files: Files app > On My iPhone > EDITH > recall.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .edithList()
            .navigationTitle("Settings")
        }
    }
}
