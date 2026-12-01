import AVFoundation
import Foundation

enum Tone {
    case on, off, ack, bookmark, slow, filler, error, connect, disconnect, listen
}

/// The single owner of the audio session: the voice EDITH whispers with, the short tones,
/// and a silent loop that keeps the app alive with the screen locked.
final class AudioHub: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    @Published private(set) var isSpeaking = false
    var onSpeakingChanged: ((Bool) -> Void)?
    var onProblem: ((String) -> Void)?

    private let synth = AVSpeechSynthesizer()
    private var keepAlive: AVAudioPlayer?
    private var tonePlayer: AVAudioPlayer?
    private var completions: [ObjectIdentifier: (Bool) -> Void] = [:]
    private var configuredFor: MicSource?
    /// Optional neural voice; used only when turned on and loaded, otherwise the system voice.
    let natural = NaturalVoice()
    var naturalOn = false
    var naturalVoice = "af_heart"

    override init() {
        super.init()
        synth.delegate = self
        natural.onSpeakingChanged = { [weak self] speaking in
            guard let self = self else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + (speaking ? 0 : 0.35)) {
                let now = self.natural.isReady && speaking || self.synth.isSpeaking
                if self.isSpeaking != now {
                    self.isSpeaking = now
                    self.onSpeakingChanged?(now)
                }
            }
        }
        // Siri (press-and-hold) and phone calls interrupt the session; restart the
        // keep-alive afterwards so EDITH keeps running in the background.
        NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil,
                                               queue: .main) { [weak self] note in
            guard let self = self, self.keepAlive != nil,
                  let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  AVAudioSession.InterruptionType(rawValue: raw) == .ended else { return }
            try? AVAudioSession.sharedInstance().setActive(true)
            self.keepAlive?.play()
        }
    }

    // MARK: Session

    /// Play and record at once, with the chosen microphone. Other apps' audio keeps playing.
    @discardableResult
    func configure(mic: MicSource, mixWithOthers: Bool = true) -> Bool {
        let session = AVAudioSession.sharedInstance()
        // Some iOS versions and AirPods firmware reject some option combinations, so try the
        // best one first and fall back step by step instead of refusing to start.
        var attempts: [AVAudioSession.CategoryOptions] = []
        if mic == .airpods {
            if #available(iOS 26.0, *) {
                // iOS 26: the AirPods mic at full quality instead of phone-call quality.
                attempts.append([.mixWithOthers, .allowBluetoothA2DP, .bluetoothHighQualityRecording])
                attempts.append([.mixWithOthers, .allowBluetooth, .allowBluetoothA2DP, .bluetoothHighQualityRecording])
            }
            attempts.append([.mixWithOthers, .allowBluetooth, .allowBluetoothA2DP])
            attempts.append([.mixWithOthers, .allowBluetooth])
        }
        attempts.append([.mixWithOthers, .allowBluetoothA2DP])
        attempts.append([.mixWithOthers, .defaultToSpeaker])

        // Without mixing, EDITH becomes the "Now Playing" app and receives AirPods stem presses.
        if !mixWithOthers { attempts = attempts.map { $0.subtracting(.mixWithOthers) } }
        var lastError: Error?
        var ok = false
        for options in attempts {
            do {
                try session.setCategory(.playAndRecord, mode: .default, options: options)
                try session.setActive(true)
                ok = true
                break
            } catch {
                lastError = error
            }
        }
        guard ok else {
            let ns = lastError.map { $0 as NSError }
            onProblem?("Audio could not start (\(ns?.code ?? 0)): \(lastError?.localizedDescription ?? "unknown"). Close other apps using the mic or a call, then try again.")
            return false
        }
        // AirPods: let iOS pick the Bluetooth input (forcing the HFP port would undo the
        // high-quality mode). iPhone: pin the built-in mic so output stays full quality.
        if mic == .iphone, let builtIn = session.availableInputs?.first(where: { $0.portType == .builtInMic }) {
            try? session.setPreferredInput(builtIn)
        } else if mic == .airpods {
            try? session.setPreferredInput(nil)
        }
        configuredFor = mic
        return true
    }

    /// What the audio system reports about the current AirPods connection.
    func routeRows() -> [InfoRow] {
        let s = AVAudioSession.sharedInstance()
        let route = s.currentRoute
        var rows: [InfoRow] = []
        if let out = route.outputs.first {
            rows.append(InfoRow(label: "Output", value: out.portName))
            rows.append(InfoRow(label: "Output link", value: Self.describe(out.portType)))
        } else {
            rows.append(InfoRow(label: "Output", value: "None"))
        }
        if let input = route.inputs.first {
            rows.append(InfoRow(label: "Microphone", value: input.portName))
            rows.append(InfoRow(label: "Mic link", value: Self.describe(input.portType)))
        } else {
            rows.append(InfoRow(label: "Microphone", value: isConfigured ? "None" : "Turn on Superior Mode"))
        }
        rows.append(InfoRow(label: "Sample rate", value: String(format: "%.0f Hz", s.sampleRate)))
        rows.append(InfoRow(label: "Output latency", value: String(format: "%.0f ms", s.outputLatency * 1000)))
        if !route.inputs.isEmpty {
            rows.append(InfoRow(label: "Mic latency", value: String(format: "%.0f ms", s.inputLatency * 1000)))
        }
        rows.append(InfoRow(label: "Volume", value: String(format: "%.0f%%", s.outputVolume * 100)))
        return rows
    }

    private static func describe(_ port: AVAudioSession.Port) -> String {
        switch port {
        case .bluetoothA2DP: return "Bluetooth, music quality (A2DP)"
        case .bluetoothHFP: return "Bluetooth, headset (HFP)"
        case .bluetoothLE: return "Bluetooth LE"
        case .builtInMic: return "iPhone microphone"
        case .builtInSpeaker: return "iPhone speaker"
        case .builtInReceiver: return "iPhone earpiece"
        case .headphones: return "Wired headphones"
        default: return port.rawValue
        }
    }

    var routeDescription: String {
        let route = AVAudioSession.sharedInstance().currentRoute
        let input = route.inputs.map { $0.portName }.joined(separator: ", ")
        let output = route.outputs.map { $0.portName }.joined(separator: ", ")
        return "in: \(input.isEmpty ? "none" : input)  out: \(output.isEmpty ? "none" : output)"
    }

    func startKeepAlive() {
        guard keepAlive == nil else { return }
        do {
            let player = try AVAudioPlayer(data: Self.silentWAV(seconds: 2))
            player.numberOfLoops = -1
            player.volume = 0.01
            player.prepareToPlay()
            if !player.play() { onProblem?("Keep-alive audio did not start; keep the screen on.") }
            keepAlive = player
        } catch {
            onProblem?("Keep-alive audio failed: \(error.localizedDescription)")
        }
    }

    func stopKeepAlive() {
        keepAlive?.stop()
        keepAlive = nil
    }

    func deactivate() {
        hush()
        stopKeepAlive()
        configuredFor = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }

    var isConfigured: Bool { configuredFor != nil }

    // MARK: Voice

    /// Installed voices worth offering: English and Hindi, best quality first.
    static func choosableVoices() -> [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix("en") || $0.language.hasPrefix("hi") }
            .sorted {
                if $0.quality.rawValue != $1.quality.rawValue { return $0.quality.rawValue > $1.quality.rawValue }
                return $0.language == "en-IN" && $1.language != "en-IN"
            }
    }

    static func qualityLabel(_ voice: AVSpeechSynthesisVoice) -> String {
        switch voice.quality {
        case .premium: return "Premium"
        case .enhanced: return "Enhanced"
        default: return "Standard"
        }
    }

    /// The most natural voice installed. A Premium or Enhanced voice in any English accent
    /// beats a basic voice in the exact accent: the basic ones are what sound robotic.
    /// Looked up once per language, not for every sentence.
    static func voice(for language: String, preferredID: String = "") -> AVSpeechSynthesisVoice? {
        if !preferredID.isEmpty, let chosen = AVSpeechSynthesisVoice(identifier: preferredID) { return chosen }
        if let cached = voiceCache[language] { return cached }
        let family = String(language.prefix(2))
        let accents = [language, "en-IN", "en-GB", "en-US", "en-AU", "en-IE"]
        let candidates = AVSpeechSynthesisVoice.speechVoices().filter {
            $0.language.hasPrefix(family) && !$0.voiceTraits.contains(.isNoveltyVoice)
        }
        func score(_ v: AVSpeechSynthesisVoice) -> Int {
            let q = v.quality == .premium ? 300 : v.quality == .enhanced ? 200 : 0
            let accent = accents.firstIndex(of: v.language).map { 10 - $0 } ?? 0
            return q + accent
        }
        let best = candidates.max { score($0) < score($1) }
            ?? AVSpeechSynthesisVoice(language: language) ?? AVSpeechSynthesisVoice(language: "en-US")
        voiceCache[language] = best
        return best
    }
    private static var voiceCache: [String: AVSpeechSynthesisVoice] = [:]

    /// True when a Premium or Enhanced English voice is installed.
    static var hasNaturalVoice: Bool {
        AVSpeechSynthesisVoice.speechVoices().contains {
            $0.language.hasPrefix("en") && ($0.quality == .premium || $0.quality == .enhanced)
        }
    }

    /// Speaks into the AirPods. `completion(true)` when it finished, `false` if hushed.
    func speak(_ text: String, rate: Double, volume: Double, language: String, voiceID: String = "",
               interrupt: Bool = true, completion: ((Bool) -> Void)? = nil) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else {
            completion?(true)
            return
        }
        if naturalOn && natural.isReady {
            if interrupt && synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
            natural.speak(clean, voice: naturalVoice, rate: rate, volume: volume,
                          interrupt: interrupt, completion: completion)
            return
        }
        if interrupt && synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
        let utterance = AVSpeechUtterance(string: clean)
        utterance.voice = Self.voice(for: language, preferredID: voiceID)
        utterance.rate = Float(max(0.3, min(0.7, rate)))
        utterance.volume = Float(max(0.1, min(1.0, volume)))
        utterance.prefersAssistiveTechnologySettings = false
        // Queued sentences of one reply follow each other with a natural breath, not a gap.
        utterance.preUtteranceDelay = 0.0
        utterance.postUtteranceDelay = 0.04
        if let completion = completion {
            completions[ObjectIdentifier(utterance)] = completion
        }
        synth.speak(utterance)
    }

    func hush() {
        natural.hush()
        if synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        DispatchQueue.main.async {
            if !self.isSpeaking {
                self.isSpeaking = true
                self.onSpeakingChanged?(true)
            }
        }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        finish(utterance, finished: true)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        finish(utterance, finished: false)
    }

    private func finish(_ utterance: AVSpeechUtterance, finished: Bool) {
        let key = ObjectIdentifier(utterance)
        DispatchQueue.main.async {
            let completion = self.completions.removeValue(forKey: key)
            // Let the tail of the voice die away before the microphone listens again.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                let speaking = self.synth.isSpeaking
                if self.isSpeaking != speaking {
                    self.isSpeaking = speaking
                    self.onSpeakingChanged?(speaking)
                }
            }
            completion?(finished)
        }
    }

    // MARK: Tones

    func tone(_ tone: Tone) {
        let notes: [(Double, Double)]
        switch tone {
        case .on: notes = [(660, 0.08), (880, 0.08), (1320, 0.12)]
        case .off: notes = [(1320, 0.08), (880, 0.08), (660, 0.12)]
        case .ack: notes = [(1175, 0.07)]
        case .bookmark: notes = [(988, 0.06), (1319, 0.09)]
        case .slow: notes = [(330, 0.12), (330, 0.12)]
        case .filler: notes = [(440, 0.09)]
        case .error: notes = [(220, 0.2)]
        case .connect: notes = [(523, 0.07), (784, 0.07), (1047, 0.1)]
        case .disconnect: notes = [(1047, 0.07), (523, 0.12)]
        case .listen: notes = [(880, 0.06), (1760, 0.05)]
        }
        do {
            let player = try AVAudioPlayer(data: Self.toneWAV(notes))
            player.volume = 0.6
            player.prepareToPlay()
            player.play()
            tonePlayer = player
        } catch {
            onProblem?("Tone failed: \(error.localizedDescription)")
        }
    }

    // MARK: WAV builders

    private static func wav(samples: [Int16], sampleRate: Int) -> Data {
        func le32(_ v: Int) -> [UInt8] {
            let u = UInt32(truncatingIfNeeded: v)
            return [UInt8(u & 0xff), UInt8((u >> 8) & 0xff), UInt8((u >> 16) & 0xff), UInt8((u >> 24) & 0xff)]
        }
        func le16(_ v: Int) -> [UInt8] {
            let u = UInt16(truncatingIfNeeded: v)
            return [UInt8(u & 0xff), UInt8((u >> 8) & 0xff)]
        }
        let dataSize = samples.count * 2
        var bytes: [UInt8] = []
        bytes += Array("RIFF".utf8) + le32(36 + dataSize) + Array("WAVE".utf8)
        bytes += Array("fmt ".utf8) + le32(16) + le16(1) + le16(1)
        bytes += le32(sampleRate) + le32(sampleRate * 2) + le16(2) + le16(16)
        bytes += Array("data".utf8) + le32(dataSize)
        var data = Data(bytes)
        samples.withUnsafeBufferPointer { data.append(Data(buffer: $0)) }
        return data
    }

    static func silentWAV(seconds: Int, sampleRate: Int = 8000) -> Data {
        wav(samples: [Int16](repeating: 0, count: seconds * sampleRate), sampleRate: sampleRate)
    }

    static func toneWAV(_ notes: [(Double, Double)], amplitude: Double = 0.3, sampleRate: Int = 22050) -> Data {
        var samples: [Int16] = []
        let fade = Int(0.008 * Double(sampleRate))
        for (freq, duration) in notes {
            let n = Int(duration * Double(sampleRate))
            for i in 0..<n {
                var env = 1.0
                if i < fade { env = Double(i) / Double(fade) }
                if i > n - fade { env = Double(max(0, n - i)) / Double(fade) }
                let v = sin(2 * .pi * freq * Double(i) / Double(sampleRate)) * amplitude * env
                samples.append(Int16(v * Double(Int16.max)))
            }
            samples += [Int16](repeating: 0, count: Int(0.025 * Double(sampleRate)))
        }
        return wav(samples: samples, sampleRate: sampleRate)
    }
}
