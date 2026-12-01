import AVFoundation
import Foundation
import Speech

/// Always-on speech recognition through the AirPods (or iPhone) microphone.
///
/// On iOS 26 it uses Apple's new SpeechAnalyzer as one continuous stream, and keeps hearing
/// you while EDITH talks so you can cut in. On older systems it falls back to a chain of
/// SFSpeechRecognizer tasks. Either way an utterance ends after a short silence.
final class Listener: ObservableObject {
    @Published private(set) var isRunning = false
    @Published private(set) var partial = ""
    @Published private(set) var status = "Off"
    @Published private(set) var onDevice = false
    @Published private(set) var level: Float = 0
    @Published var lastError = ""

    /// The growing text of the current utterance.
    var onPartial: ((String, Date) -> Void)?
    /// A finished utterance.
    var onSegment: ((String, Date) -> Void)?
    var onProblem: ((String) -> Void)?
    /// You started talking over EDITH (new engine only).
    var onBargeIn: (() -> Void)?
    /// What EDITH is saying right now, so her own voice leaking into the mic is not mistaken
    /// for you interrupting.
    var echoReference = ""

    /// While EDITH speaks, the microphone's audio is dropped so she does not transcribe herself.
    var suppressed: Bool {
        get { lock.lock(); defer { lock.unlock() }; return _suppressed }
        set {
            lock.lock()
            _suppressed = newValue
            lock.unlock()
            // Whatever was half-heard as she starts or stops speaking is her own voice, unless
            // you just talked over her: then it is your turn and is kept.
            if newValue || usingModern {
                DispatchQueue.main.async {
                    if !newValue && self.bargedIn { return }
                    self.discardCurrent()
                }
            }
        }
    }

    private let engine = AVAudioEngine()
    private var recognizer: SFSpeechRecognizer?
    private var task: SFSpeechRecognitionTask?
    private let lock = NSLock()
    private var _request: SFSpeechAudioBufferRecognitionRequest?
    private var _suppressed = false
    private var rawLevel: Float = 0

    private var generation = 0
    private var errorStreak = 0
    private var lastText = ""
    private var lastChange = Date()
    private var utteranceStart: Date?
    private var taskStart = Date()
    private var ticker: Timer?
    private var preferOnDevice = true
    private var observers: [NSObjectProtocol] = []
    /// The iOS 26 recogniser when in use (typed loosely so this class still builds for iOS 18).
    private var modern: AnyObject?
    private var _modernFeed: ((AVAudioPCMBuffer) -> Void)?
    private var usingModern: Bool { modern != nil }
    private var bargedIn = false

    /// Silence that ends an utterance. Shorter while in a back-and-forth conversation.
    var silenceToCommit: TimeInterval = 1.0
    /// Every microphone buffer (audio thread), for the sound-alert classifier.
    var onBuffer: ((AVAudioPCMBuffer, AVAudioFramePosition) -> Void)?
    static let maxTaskLength: TimeInterval = 50

    private var request: SFSpeechAudioBufferRecognitionRequest? {
        get { lock.lock(); defer { lock.unlock() }; return _request }
        set { lock.lock(); _request = newValue; lock.unlock() }
    }

    // MARK: Permissions

    static func requestPermissions(_ done: @escaping (Bool, String) -> Void) {
        SFSpeechRecognizer.requestAuthorization { status in
            guard status == .authorized else {
                DispatchQueue.main.async { done(false, "Speech recognition is not allowed. Settings > EDITH.") }
                return
            }
            AVAudioApplication.requestRecordPermission { granted in
                DispatchQueue.main.async {
                    done(granted, granted ? "" : "Microphone is not allowed. Settings > EDITH.")
                }
            }
        }
    }

    static func supportedLocales() -> [String] {
        SFSpeechRecognizer.supportedLocales().map { $0.identifier }.sorted()
    }

    // MARK: Start / stop

    func start(localeID: String, preferOnDevice: Bool) {
        guard !isRunning else { return }
        self.preferOnDevice = preferOnDevice
        Self.requestPermissions { [weak self] ok, message in
            guard let self = self else { return }
            guard ok else {
                self.fail(message)
                return
            }
            guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: localeID)) else {
                self.fail("Speech recognition does not support \(localeID). Pick another language in Settings.")
                return
            }
            self.recognizer = recognizer
            Task { @MainActor in
                if #available(iOS 26.0, *), let locale = await ModernSpeech.locale(for: localeID) {
                    if await self.startModern(locale: locale) { return }
                }
                self.startLegacy()
            }
        }
    }

    private func beginTicking() {
        ticker?.invalidate()
        ticker = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            self?.tick()
        }
    }

    private func startLegacy() {
        guard startEngine() else { return }
        isRunning = true
        observeSession()
        startTask()
        beginTicking()
    }

    @available(iOS 26.0, *)
    @MainActor
    private func startModern(locale: Locale) async -> Bool {
        let speech = ModernSpeech()
        speech.onStatus = { [weak self] in self?.status = $0 }
        speech.onError = { [weak self] message in
            guard let self = self, self.isRunning else { return }
            self.onProblem?(message)
        }
        speech.onText = { [weak self] text in self?.modernText(text) }
        status = "Starting..."
        do {
            try await speech.start(locale: locale)
        } catch {
            onProblem?("New recogniser unavailable (\(error.localizedDescription)), using the classic one")
            speech.stop()
            return false
        }
        lock.lock()
        modern = speech
        _modernFeed = { [weak speech] buffer in speech?.feed(buffer) }
        lock.unlock()
        guard startEngine() else {
            speech.stop()
            lock.lock(); modern = nil; _modernFeed = nil; lock.unlock()
            return false
        }
        isRunning = true
        onDevice = true
        status = "Listening"
        observeSession()
        beginTicking()
        return true
    }

    /// New text for the current utterance from the iOS 26 recogniser.
    private func modernText(_ text: String) {
        guard isRunning, !text.isEmpty, text != lastText else { return }
        if suppressed {
            // EDITH is talking. Only a real interruption counts, not her own voice.
            guard Self.isInterruption(text, echo: echoReference) else { return }
            if !bargedIn {
                bargedIn = true
                onBargeIn?()
            }
        }
        if lastText.isEmpty { utteranceStart = Date() }
        lastText = text
        lastChange = Date()
        partial = text
        onPartial?(text, Date())
    }

    /// At least two words that are not part of what EDITH is saying.
    static func isInterruption(_ heard: String, echo: String) -> Bool {
        let echoWords = Set(echo.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init))
        let fresh = heard.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
            .filter { !echoWords.contains($0) }
        return fresh.count >= 2
    }

    func stop() {
        ticker?.invalidate()
        ticker = nil
        commit()                     // keep whatever was half-said
        if #available(iOS 26.0, *), let speech = modern as? ModernSpeech { speech.stop() }
        lock.lock(); modern = nil; _modernFeed = nil; lock.unlock()
        generation += 1
        task?.cancel()
        task = nil
        request?.endAudio()
        request = nil
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        for o in observers { NotificationCenter.default.removeObserver(o) }
        observers.removeAll()
        isRunning = false
        partial = ""
        level = 0
        status = "Off"
    }

    private func startEngine() -> Bool {
        let input = engine.inputNode
        input.removeTap(onBus: 0)
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            fail("No microphone input. Are the AirPods connected?")
            return false
        }
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, when in
            guard let self = self else { return }
            self.onBuffer?(buffer, when.sampleTime)
            // Loudness for the on-screen meter.
            if let data = buffer.floatChannelData?[0] {
                let n = Int(buffer.frameLength)
                var sum: Float = 0
                var i = 0
                while i < n { sum += data[i] * data[i]; i += 4 }
                let rms = sqrt(sum / Float(max(1, n / 4)))
                self.lock.lock()
                self.rawLevel = rms
                let muted = self._suppressed
                let req = self._request
                let modernFeed = self._modernFeed
                self.lock.unlock()
                if let modernFeed = modernFeed {
                    modernFeed(buffer)        // always: lets you talk over her
                } else if !muted {
                    req?.append(buffer)
                }
            }
        }
        engine.prepare()
        do {
            try engine.start()
        } catch {
            fail("Microphone could not start: \(error.localizedDescription)")
            return false
        }
        return true
    }

    private func observeSession() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine,
                                            queue: .main) { [weak self] _ in
            self?.restartEngine(reason: "Audio route changed")
        })
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil,
                                            queue: .main) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            if type == .ended { self?.restartEngine(reason: "Interruption ended") }
            if type == .began { self?.status = "Paused (phone call or Siri)" }
        })
    }

    /// After the audio session changed (another app started music): pick the mic up again.
    func restart() {
        restartEngine(reason: "Audio changed")
    }

    private func restartEngine(reason: String) {
        guard isRunning else { return }
        onProblem?("\(reason): restarting the microphone")
        engine.stop()
        try? AVAudioSession.sharedInstance().setActive(true)
        if startEngine(), !usingModern {
            startTask()
        }
    }

    // MARK: Recognition tasks

    private func startTask() {
        guard let recognizer = recognizer else { return }
        generation += 1
        let gen = generation
        task?.cancel()
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        req.taskHint = .dictation
        req.addsPunctuation = true
        let local = preferOnDevice && recognizer.supportsOnDeviceRecognition
        req.requiresOnDeviceRecognition = local
        onDevice = local
        request = req
        lastText = ""
        utteranceStart = nil
        taskStart = Date()
        status = local ? "Listening (on device)" : "Listening (Apple servers)"

        task = recognizer.recognitionTask(with: req) { [weak self] result, error in
            DispatchQueue.main.async {
                guard let self = self, gen == self.generation else { return }
                if let result = result {
                    let text = result.bestTranscription.formattedString
                    if text != self.lastText {
                        if self.lastText.isEmpty { self.utteranceStart = Date() }
                        self.lastText = text
                        self.lastChange = Date()
                        self.partial = text
                        self.onPartial?(text, Date())
                    }
                    if result.isFinal {
                        self.commit()
                        self.startTask()
                        return
                    }
                }
                if let error = error {
                    // Most often "no speech detected". Keep what was heard and carry on, but
                    // back off if the recogniser keeps failing (dictation disabled, offline).
                    let hadText = !self.lastText.isEmpty
                    self.commit()
                    self.errorStreak = hadText ? 0 : self.errorStreak + 1
                    var delay = 0.3
                    if self.errorStreak >= 4 {
                        delay = 5
                        self.status = "Recogniser error, retrying"
                        self.onProblem?("Speech recogniser: \(error.localizedDescription)")
                        self.errorStreak = 0
                    }
                    let next = self.generation
                    DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                        if self.isRunning && next == self.generation { self.startTask() }
                    }
                }
            }
        }
    }

    private func tick() {
        lock.lock()
        let l = rawLevel
        lock.unlock()
        level = l
        guard isRunning else { return }
        let now = Date()
        if usingModern {
            if !lastText.isEmpty && now.timeIntervalSince(lastChange) > silenceToCommit {
                commit()
            }
            return
        }
        if !lastText.isEmpty && now.timeIntervalSince(lastChange) > silenceToCommit {
            commit()
            startTask()
        } else if now.timeIntervalSince(taskStart) > Self.maxTaskLength {
            commit()
            startTask()
        }
    }

    /// Hands the current utterance on as finished.
    private func commit() {
        let text = lastText.trimmingCharacters(in: .whitespacesAndNewlines)
        let started = utteranceStart ?? Date()
        bargedIn = false
        lastText = ""
        utteranceStart = nil
        partial = ""
        if #available(iOS 26.0, *), let speech = modern as? ModernSpeech {
            speech.markConsumed()
        } else {
            generation += 1          // late callbacks from the old task are ignored
            request?.endAudio()
            task?.cancel()
        }
        if !text.isEmpty { onSegment?(text, started) }
    }

    /// Drops the current utterance without passing it on.
    private func discardCurrent() {
        guard isRunning else { return }
        bargedIn = false
        lastText = ""
        utteranceStart = nil
        partial = ""
        if #available(iOS 26.0, *), let speech = modern as? ModernSpeech {
            speech.markConsumed()
        } else {
            startTask()
        }
    }

    private func fail(_ message: String) {
        lastError = message
        status = "Error"
        onProblem?(message)
    }
}
