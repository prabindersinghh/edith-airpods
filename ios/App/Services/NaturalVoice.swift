import AVFoundation
import Foundation
#if canImport(KokoroTTS)
import KokoroTTS
#endif

/// An optional neural voice (Kokoro 82M, on the Neural Engine) that sounds far more human than
/// AVSpeechSynthesizer. It downloads once (~170 MB), loads in the background, and EDITH falls
/// back to the system voice whenever it is not ready, so speech never waits on it.
final class NaturalVoice {
    enum State: Equatable { case off, loading, ready, failed(String) }

    private(set) var state: State = .off
    var onStateChanged: ((State) -> Void)?
    var isReady: Bool { state == .ready }

    private let work = DispatchQueue(label: "edith.naturalvoice", qos: .userInitiated)
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 24_000, channels: 1)!
    private var generation = 0
    private var pending = 0
    var onSpeakingChanged: ((Bool) -> Void)?

    #if canImport(KokoroTTS)
    private var model: KokoroTTSModel?
    #endif

    init() {
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
    }

    static var available: Bool {
        #if canImport(KokoroTTS)
        return true
        #else
        return false
        #endif
    }

    /// English voices to pick from; Hindi text (Devanagari) always uses a Hindi voice.
    static let voices: [(id: String, label: String)] = [
        ("af_heart", "Heart (US, warm)"), ("af_bella", "Bella (US)"), ("am_michael", "Michael (US)"),
        ("am_fenrir", "Fenrir (US, deep)"), ("bf_emma", "Emma (UK)"), ("bm_george", "George (UK)")
    ]

    func prepare() {
        guard Self.available, state == .off || isFailed else { return }
        set(.loading)
        #if canImport(KokoroTTS)
        Task.detached(priority: .utility) { [weak self] in
            do {
                let m = try await KokoroTTSModel.fromPretrained()
                self?.work.async {
                    self?.model = m
                    self?.set(.ready)
                }
            } catch {
                self?.set(.failed(error.localizedDescription))
            }
        }
        #endif
    }

    private var isFailed: Bool { if case .failed = state { return true } else { return false } }

    private func set(_ s: State) {
        DispatchQueue.main.async {
            self.state = s
            self.onStateChanged?(s)
        }
    }

    /// Speaks `text`. `completion(true)` once the audio has been heard, `false` if hushed.
    func speak(_ text: String, voice: String, rate: Double, volume: Double, interrupt: Bool,
               completion: ((Bool) -> Void)?) {
        if interrupt { hush() }
        let gen = generation
        let hindi = text.unicodeScalars.contains { (0x0900...0x097F).contains($0.value) }
        let voiceID = hindi ? "hf_alpha" : voice
        let lang = hindi ? "hi" : "en"
        // The system voice's 0.5 is normal speed; map the same slider onto Kokoro's speed.
        let speed = Float(max(0.7, min(1.5, rate / 0.5)))
        pending += 1
        changed()
        #if canImport(KokoroTTS)
        work.async { [weak self] in
            guard let self = self else { return }
            var samples: [Float] = []
            if gen == self.generation, let m = self.model {
                samples = (try? m.synthesize(text: text, voice: voiceID, language: lang, speed: speed)) ?? []
            }
            DispatchQueue.main.async {
                guard gen == self.generation, !samples.isEmpty,
                      let buffer = AVAudioPCMBuffer(pcmFormat: self.format,
                                                    frameCapacity: AVAudioFrameCount(samples.count)) else {
                    self.done(gen, finished: gen == self.generation, completion)
                    return
                }
                buffer.frameLength = AVAudioFrameCount(samples.count)
                samples.withUnsafeBufferPointer {
                    buffer.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count)
                }
                if !self.engine.isRunning { try? self.engine.start() }
                self.player.volume = Float(max(0.1, min(1.0, volume)))
                self.player.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { _ in
                    DispatchQueue.main.async { self.done(gen, finished: gen == self.generation, completion) }
                }
                if !self.player.isPlaying { self.player.play() }
            }
        }
        #else
        done(gen, finished: false, completion)
        #endif
    }

    private func done(_ gen: Int, finished: Bool, _ completion: ((Bool) -> Void)?) {
        if gen == generation { pending = max(0, pending - 1) }
        changed()
        completion?(finished)
    }

    private var wasSpeaking = false
    private func changed() {
        let now = pending > 0
        guard now != wasSpeaking else { return }
        wasSpeaking = now
        onSpeakingChanged?(now)
    }

    func hush() {
        generation += 1
        pending = 0
        player.stop()
        changed()
    }
}
