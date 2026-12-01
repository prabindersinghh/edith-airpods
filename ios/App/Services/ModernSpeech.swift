import AVFoundation
import CoreMedia
import Foundation
import Speech

/// iOS 26's SpeechAnalyzer + SpeechTranscriber: Apple's new long-form, on-device recogniser.
/// Much faster and more accurate than the old SFSpeechRecognizer, with no one-minute task
/// limit, so it runs as one continuous stream for the whole session.
@available(iOS 26.0, *)
final class ModernSpeech {
    /// Combined text of the current utterance (finished words plus the still-changing tail).
    var onText: ((String) -> Void)?
    var onError: ((String) -> Void)?
    var onStatus: ((String) -> Void)?

    private var analyzer: SpeechAnalyzer?
    private var transcriber: SpeechTranscriber?
    private var builder: AsyncStream<AnalyzerInput>.Continuation?
    private var resultsTask: Task<Void, Never>?

    private let lock = NSLock()
    private var converter: AVAudioConverter?
    private var target: AVAudioFormat?
    private var framesFed: Int64 = 0

    // Main-thread state.
    private var finalText = ""
    private var volatileText = ""
    private var consumedSeconds: Double = 0

    /// A locale the new recogniser supports for this language, or nil (use the old one).
    static func locale(for id: String) async -> Locale? {
        guard SpeechTranscriber.isAvailable else { return nil }
        return await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: id))
    }

    func start(locale: Locale) async throws {
        let t = SpeechTranscriber(locale: locale,
                                  transcriptionOptions: [],
                                  reportingOptions: [.volatileResults],
                                  attributeOptions: [.audioTimeRange])
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [t]) {
            await MainActor.run { self.onStatus?("Downloading the speech model (once)") }
            try await request.downloadAndInstall()
        }
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [t]) else {
            throw NSError(domain: "EDITH", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "No audio format for the speech model"])
        }
        let a = SpeechAnalyzer(modules: [t])
        let (stream, cont) = AsyncStream.makeStream(of: AnalyzerInput.self)
        lock.lock()
        target = format
        converter = nil
        framesFed = 0
        builder = cont
        lock.unlock()
        transcriber = t
        analyzer = a
        try? await a.prepareToAnalyze(in: format)
        try await a.start(inputSequence: stream)

        resultsTask = Task { [weak self] in
            do {
                for try await result in t.results {
                    let text = String(result.text.characters)
                    let start = result.range.start.seconds
                    let isFinal = result.isFinal
                    await MainActor.run { self?.handle(text: text, start: start, isFinal: isFinal) }
                }
            } catch is CancellationError {
            } catch {
                await MainActor.run { self?.onError?("Speech recogniser stopped: \(error.localizedDescription)") }
            }
        }
    }

    /// Called from the audio thread with microphone buffers in their native format.
    func feed(_ buffer: AVAudioPCMBuffer) {
        lock.lock()
        defer { lock.unlock() }
        guard let target = target, let builder = builder else { return }
        if converter == nil || converter?.inputFormat != buffer.format {
            converter = AVAudioConverter(from: buffer.format, to: target)
        }
        guard let converter = converter else { return }
        let ratio = target.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio + 64)
        guard let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { return }
        var supplied = false
        var error: NSError?
        converter.convert(to: out, error: &error) { _, status in
            if supplied {
                status.pointee = .noDataNow
                return nil
            }
            supplied = true
            status.pointee = .haveData
            return buffer
        }
        guard error == nil, out.frameLength > 0 else { return }
        framesFed += Int64(out.frameLength)
        builder.yield(AnalyzerInput(buffer: out))
    }

    /// Seconds of audio fed so far.
    var audioClock: Double {
        lock.lock()
        defer { lock.unlock() }
        guard let rate = target?.sampleRate, rate > 0 else { return 0 }
        return Double(framesFed) / rate
    }

    /// The current utterance is done: forget its text and ignore late results for that audio.
    func markConsumed() {
        consumedSeconds = audioClock
        finalText = ""
        volatileText = ""
        let time = CMTime(seconds: consumedSeconds, preferredTimescale: 1000)
        if let a = analyzer {
            Task { await a.cancelAnalysis(before: time) }
        }
    }

    func stop() {
        resultsTask?.cancel()
        resultsTask = nil
        lock.lock()
        builder?.finish()
        builder = nil
        target = nil
        converter = nil
        lock.unlock()
        if let a = analyzer {
            Task { await a.cancelAndFinishNow() }
        }
        analyzer = nil
        transcriber = nil
        finalText = ""
        volatileText = ""
        consumedSeconds = 0
    }

    private func handle(text: String, start: Double, isFinal: Bool) {
        // Results for audio that already belonged to a finished utterance.
        if start.isFinite && start < consumedSeconds - 0.05 { return }
        let piece = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if isFinal {
            if !piece.isEmpty { finalText = finalText.isEmpty ? piece : finalText + " " + piece }
            volatileText = ""
        } else {
            volatileText = piece
        }
        let combined = [finalText, volatileText].filter { !$0.isEmpty }.joined(separator: " ")
        onText?(combined)
    }
}
