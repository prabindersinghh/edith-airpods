import AVFoundation
import Speech
import SwiftUI

/// EarBench-Voice: real people say the EarBench commands through their AirPods, and the
/// iPhone's own speech recognition writes down what it heard. The transcripts (with every
/// real mistake) become the test the model is scored on, so no one can say we wrote the
/// test to suit ourselves. Export the file and drop it into ml/edith-tiny/earbench/voice/.
final class VoiceBenchRecorder: ObservableObject {
    @Published var transcript = ""
    @Published var recording = false
    @Published var problem = ""
    @Published var savedCount = 0

    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var recognizer: SFSpeechRecognizer?

    static var fileURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("earbench-voice.jsonl")
    }

    init() {
        savedCount = (try? String(contentsOf: Self.fileURL, encoding: .utf8))?
            .split(separator: "\n").count ?? 0
    }

    func start(localeID: String) {
        problem = ""
        transcript = ""
        SFSpeechRecognizer.requestAuthorization { status in
            DispatchQueue.main.async {
                guard status == .authorized else {
                    self.problem = "Allow Speech Recognition for EDITH in iPhone Settings."
                    return
                }
                self.begin(localeID: localeID)
            }
        }
    }

    private func begin(localeID: String) {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord, mode: .measurement,
                                    options: [.allowBluetooth, .defaultToSpeaker])
            try session.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            problem = "Microphone unavailable: \(error.localizedDescription)"
            return
        }
        recognizer = SFSpeechRecognizer(locale: Locale(identifier: localeID)) ?? SFSpeechRecognizer()
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        request = req
        let input = engine.inputNode
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: input.outputFormat(forBus: 0)) { buffer, _ in
            req.append(buffer)
        }
        task = recognizer?.recognitionTask(with: req) { [weak self] result, _ in
            guard let result = result else { return }
            DispatchQueue.main.async { self?.transcript = result.bestTranscription.formattedString }
        }
        engine.prepare()
        do {
            try engine.start()
            recording = true
        } catch {
            problem = "Could not start recording: \(error.localizedDescription)"
        }
    }

    func stop() {
        guard recording else { return }
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        recording = false
        // Give the recogniser a moment to deliver its final words.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            self.task?.finish()
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    func save(item: EarBench.Item, prompt: String, speaker: String) {
        let row: [String: Any] = [
            "speaker": speaker, "prompted": prompt, "transcript": transcript,
            "lang": item.lang, "tool": item.tool, "args": item.args,
            "locale": recognizer?.locale.identifier ?? "", "t": ISO8601DateFormatter().string(from: Date()),
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: row),
              let line = String(data: data, encoding: .utf8) else { return }
        let url = Self.fileURL
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(Data((line + "\n").utf8))
            try? handle.close()
        } else {
            try? Data((line + "\n").utf8).write(to: url)
        }
        savedCount += 1
        transcript = ""
    }
}

struct VoiceBenchView: View {
    @EnvironmentObject var suit: Suit
    @EnvironmentObject var settings: AppSettings
    @StateObject private var rec = VoiceBenchRecorder()
    @AppStorage("voiceBenchSpeaker") private var speaker = ""
    @AppStorage("voiceBenchIndex") private var index = 0

    private var item: EarBench.Item { EarBench.items[index % EarBench.items.count] }

    var body: some View {
        Form {
            Section {
                TextField("Speaker initials (for example PS)", text: $speaker)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
            } footer: {
                Text("Wear your AirPods. Read each command the way you would really say it to EDITH. Different people make the benchmark honest: ask friends to do 20 each.")
            }

            if suit.superior {
                Section {
                    Text("Turn off Superior Mode first, so the recorder can use the microphone.")
                        .foregroundStyle(.orange)
                }
            }

            Section("Command \(index % EarBench.items.count + 1) of \(EarBench.items.count)") {
                Text(item.text)
                    .font(.title3.weight(.semibold))
                    .padding(.vertical, 4)
                Text(item.lang == "hi" ? "Hinglish" : "English")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button {
                    rec.recording ? rec.stop() : rec.start(localeID: settings.localeID)
                } label: {
                    Label(rec.recording ? "Stop" : "Record", systemImage: rec.recording ? "stop.circle.fill" : "mic.circle.fill")
                        .font(.headline)
                }
                .disabled(suit.superior || speaker.trimmingCharacters(in: .whitespaces).isEmpty)
                if !rec.transcript.isEmpty {
                    Text("Heard: \(rec.transcript)")
                        .font(.callout)
                        .textSelection(.enabled)
                }
                if !rec.problem.isEmpty {
                    Text(rec.problem).font(.caption).foregroundStyle(.red)
                }
                HStack {
                    Button("Skip") { rec.stop(); index += 1 }
                    Spacer()
                    Button("Save and next") {
                        rec.save(item: item, prompt: item.text, speaker: speaker)
                        index += 1
                    }
                    .disabled(rec.recording || rec.transcript.isEmpty)
                }
            }

            Section {
                Text("\(rec.savedCount) recordings saved")
                if rec.savedCount > 0 {
                    ShareLink(item: VoiceBenchRecorder.fileURL) {
                        Label("Export earbench-voice.jsonl", systemImage: "square.and.arrow.up")
                    }
                }
            }
        }
        .navigationTitle("EarBench-Voice")
        .onDisappear { rec.stop() }
    }
}
