import AVFoundation
import Combine
import EdithCore
import Foundation
import UIKit

struct CallLine: Identifiable {
    let id = UUID()
    let fromUser: Bool
    let text: String
}

struct LogLine: Identifiable {
    let id = UUID()
    let t: Date
    let text: String
}

/// Superior Mode: wires the microphone, head gestures, the AI and memory together, and
/// makes EDITH talk like J.A.R.V.I.S.
///
/// - Conversation: say "EDITH, ..." (or hold the stem and say "EDITH on"). After each reply
///   you can simply keep talking, no wake word. "Thanks" closes the conversation.
/// - Sleep: "okay that's enough, you can go off". She stops listening for you until you
///   say "EDITH, wake up" or hold the stem and say "EDITH on".
/// - Whisper copilot (tilt right), Total Recall (tilt left bookmarks), voice lines to
///   Claude and ChatGPT, speech coach.
final class Suit: ObservableObject {
    enum Capture { case none, askEdith, briefing }

    /// The running instance, for Siri shortcuts.
    static weak var shared: Suit?

    let settings: AppSettings
    let audio = AudioHub()
    let listener = Listener()
    let recall = RecallStore()
    let head = HeadMotion()
    lazy var briefing = Briefing(suit: self)
    lazy var autopilot = Autopilot(suit: self)
    let posture = PostureCoach()
    let sounds = SoundAlerts()
    let places = PlaceNotes()
    let reader = Reader()
    let walk = WalkGuide()
    let laptop = LaptopLink()
    /// Set by "what's in front of me?": the main screen opens the camera.
    @Published var lookRequested = false
    /// Live translator: every line heard is translated into this language and whispered.
    @Published var translatorTarget: String?

    @Published private(set) var superior = false
    @Published private(set) var asleep = false
    @Published private(set) var thinking = false
    @Published private(set) var lastWhisper = ""
    @Published private(set) var lastAnswer = ""
    @Published private(set) var call: Assistant?
    @Published private(set) var callLines: [CallLine] = []
    @Published private(set) var capture: Capture = .none
    @Published private(set) var wpm = 0
    @Published private(set) var fillersLastMinute = 0
    @Published private(set) var coachNote = ""
    @Published private(set) var log: [LogLine] = []
    @Published private(set) var inConversation = false
    @Published private(set) var conversation: [CallLine] = []
    /// The latest thing that went wrong, shown under the power button until the next start.
    @Published private(set) var problem = ""
    /// What she is doing right now ("Checking your inbox."), shown on screen.
    @Published private(set) var thinkingLine = ""
    private var musicObservers: [NSObjectProtocol] = []
    /// A request EDITH asked a question about ("What time?"), joined to the answer.
    fileprivate var pendingClarify: (text: String, at: Date)?
    /// An action waiting for a nod (yes) or shake (no).
    fileprivate var pendingConfirm: (() -> Void)?
    fileprivate var confirmTimer: Timer?
    /// The pending confirmation needs a spoken "yes, run it"; a nod is not enough.
    fileprivate var spokenOnlyConfirm = false

    private var recent: [(t: Date, text: String)] = []
    private var pace = PaceMeter()
    private var fillerTimes: [Date] = []
    private var lastAuto = Date.distantPast
    private var lastPaceNudge = Date.distantPast
    private var lastFillerNudge = Date.distantPast
    private var callTurns: [Brain.Turn] = []
    private var edithTurns: [Brain.Turn] = []
    private var lastExchange = Date.distantPast
    private var captureTimer: Timer?
    private var followUpTimer: Timer?
    private var currentReply: ReplyState?
    private var bag = Set<AnyCancellable>()

    /// After EDITH answers, how long she keeps listening for a follow-up without a wake word.
    static let followUpWindow: TimeInterval = 20

    /// One streamed reply being spoken sentence by sentence.
    final class ReplyState {
        var pending = 0
        var streamDone = false
        var cancelled = false
        var reported = false
        var text = ""
    }

    init(settings: AppSettings) {
        self.settings = settings
        audio.onProblem = { [weak self] in self?.report($0) }
        listener.onProblem = { [weak self] message in
            guard let self = self else { return }
            // If listening never got going (no permission, no mic), say so and switch back
            // off instead of showing ON while nothing hears you.
            if self.superior && !self.listener.isRunning { self.disengage() }
            self.report(message)
        }
        audio.onSpeakingChanged = { [weak self] speaking in
            self?.listener.suppressed = speaking
        }
        listener.onPartial = { [weak self] text, t in self?.heardPartial(text, at: t) }
        listener.onBargeIn = { [weak self] in self?.interruptedByUser() }
        listener.onSegment = { [weak self] text, t in self?.heardSegment(text, at: t) }
        head.onGesture = { [weak self] g in self?.gesture(g) }
        wireFeatures()
        Abilities.onActivity = { [weak self] line in
            guard let self = self, self.superior, !self.asleep else { return }
            self.thinkingLine = line
            self.say(line, interrupt: false)
        }
        observeMusic()

        // Only memory changes are re-published. The mic meter, head angles and audio state
        // change constantly; the few small views that show them observe those objects
        // directly, so the rest of the screen never redraws for them.
        recall.objectWillChange
        .throttle(for: .milliseconds(500), scheduler: RunLoop.main, latest: true)
        .sink { [weak self] _ in self?.objectWillChange.send() }
        .store(in: &bag)
        Suit.shared = self
    }

    private func report(_ message: String) {
        problem = message
        note(message)
    }

    private var names: Set<String> { [settings.name.lowercased()] }

    private var userName: String { settings.callMe.trimmingCharacters(in: .whitespaces) }

    // MARK: Superior Mode, sleep and wake

    func toggle() {
        if !superior {
            engage()
        } else if asleep {
            wake(greeting: true)
        } else {
            disengage()
        }
    }

    func engage() {
        guard !superior else { return }
        problem = ""
        guard audio.configure(mic: settings.micSource, mixWithOthers: !settings.stemControl) else { return }
        audio.startKeepAlive()
        if settings.stemControl { enableStem() }
        listener.start(localeID: settings.localeID, preferOnDevice: settings.preferOnDevice)
        if settings.gesturesOn || settings.postureOn {
            head.configure(sensitivity: settings.gestureSensitivity, swapTilt: settings.swapTilt)
            head.start()
        }
        applyFeatureSettings()
        pace.reset()
        if settings.useTiny && EdithTiny.isInstalled {
            // Load after the start-up sound, in the background, then run one throwaway request so
            // the first real command does not pay for warming up the GPU.
            Task.detached(priority: .utility) {
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                _ = try? await EdithTiny.shared.act("what time is it", guarded: false)
            }
        }
        superior = true
        asleep = false
        autopilot.start()
        audio.tone(.on)
        note("Superior Mode on. \(audio.routeDescription)")
        note(settings.usesAppleBrain ? "Brain: Apple Intelligence on the phone. \(AppleBrain.status)"
                                     : "Brain: Claude")
        if settings.greetOnStart {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self.greet() }
        }
    }

    func disengage() {
        guard superior else { return }
        if call != nil { endCall(silent: true) }
        cancelCapture()
        closeFollowUp()
        currentReply?.cancelled = true
        listener.stop()
        head.stop()
        autopilot.stop()
        sounds.stop()
        laptop.setMouse(false)
        StemControl.disable()
        audio.tone(.off)
        superior = false
        asleep = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            if !self.superior && !self.briefing.isPlaying { self.audio.deactivate() }
        }
        note("Superior Mode off")
    }

    /// "Good evening, Prabinder. EDITH online." Then she listens for a reply, no wake word.
    private func greet() {
        guard superior, !asleep else { return }
        let hour = Calendar.current.component(.hour, from: Date())
        let part = hour < 5 ? "Burning the midnight oil" : hour < 12 ? "Good morning"
            : hour < 17 ? "Good afternoon" : "Good evening"
        var line = userName.isEmpty ? "\(part)." : "\(part), \(userName)."
        line += settings.canThink
            ? " \(settings.name) online."
            : " \(settings.name) online. I can listen, but I can't think yet. \(AppleBrain.status)."
        say(line) { [weak self] finished in
            guard let self = self, finished, self.settings.canThink else { return }
            self.openFollowUp()
        }
    }

    /// Voice ("okay, that's enough, you can go off") or the Siri shortcut. The microphone
    /// stays open only to hear "EDITH, wake up": nothing is saved or sent while asleep.
    func goToSleep(announce: Bool = true) {
        guard superior, !asleep else { return }
        if call != nil { endCall(silent: true) }
        cancelCapture()
        closeFollowUp()
        currentReply?.cancelled = true
        audio.hush()
        if briefing.isPlaying { briefing.pause() }
        asleep = true
        note("Asleep")
        if announce {
            let line = userName.isEmpty
                ? "Going quiet. Say \(settings.name), wake up, when you need me."
                : "Going quiet, \(userName). Say \(settings.name), wake up, when you need me."
            say(line, volume: 0.7)
        } else {
            audio.tone(.off)
        }
    }

    func wake(greeting: Bool) {
        guard superior, asleep else { return }
        asleep = false
        note("Awake")
        audio.tone(.on)
        guard greeting else {
            openFollowUp()
            return
        }
        let lines = userName.isEmpty
            ? ["I'm here.", "Back online.", "Yes?", "Go ahead."]
            : ["Yes, \(userName)?", "Back online, \(userName).", "I'm here, \(userName).", "Go ahead, \(userName)."]
        say(lines.randomElement() ?? "I'm here.") { [weak self] _ in self?.openFollowUp() }
    }

    /// From Siri ("EDITH on", via the AirPods press-and-hold). Returns false if EDITH could
    /// not come up from the background (Superior Mode was never turned on).
    @discardableResult
    func wakeFromShortcut() -> Bool {
        if !superior {
            engage()
            return superior
        }
        if asleep {
            // Let Siri finish speaking before EDITH answers.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { self.wake(greeting: true) }
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                self.say(self.userName.isEmpty ? "I'm listening." : "Listening, \(self.userName).") { [weak self] _ in
                    self?.openFollowUp()
                }
            }
        }
        return true
    }

    /// Audio ready for speaking even when Superior Mode is off (briefings).
    func prepareAudio() {
        if !audio.isConfigured { audio.configure(mic: settings.micSource) }
        audio.startKeepAlive()
        if settings.naturalVoiceOn && !audio.natural.isReady { applyNaturalVoice() }
    }

    // MARK: Conversation window

    func openFollowUp() {
        guard superior, !asleep, settings.followUps, call == nil else { return }
        inConversation = true
        listener.silenceToCommit = 0.8
        followUpTimer?.invalidate()
        followUpTimer = Timer.scheduledTimer(withTimeInterval: Self.followUpWindow, repeats: false) { [weak self] _ in
            self?.closeFollowUp()
        }
    }

    private func closeFollowUp() {
        followUpTimer?.invalidate()
        followUpTimer = nil
        inConversation = false
        if call == nil { listener.silenceToCommit = 1.0 }
    }

    /// While she is thinking or talking the window stays open; it restarts when she finishes.
    func holdFollowUp() {
        followUpTimer?.invalidate()
        followUpTimer = nil
    }

    /// You started talking while she was speaking: she stops at once and listens.
    private func interruptedByUser() {
        guard superior, !asleep else { return }
        currentReply?.cancelled = true
        audio.hush()
        thinking = false
        if call == nil {
            inConversation = true
            listener.silenceToCommit = 0.8
        }
        holdFollowUp()
    }

    // MARK: AirPods stem presses

    private func enableStem() {
        StemControl.enable(onTriple: { [weak self] in self?.stemTriple() },
                           onDouble: { [weak self] in self?.stemDouble() })
    }

    /// Triple press: wake her, or cut her off and listen.
    func stemTriple() {
        guard superior else { return }
        note("Stem: triple press")
        if asleep {
            wake(greeting: false)
        } else {
            currentReply?.cancelled = true
            audio.hush()
            thinking = false
        }
        audio.tone(.listen)
        openFollowUp()
    }

    /// Double press: stop whatever she is doing.
    func stemDouble() {
        guard superior else { return }
        note("Stem: double press")
        stopEverything()
    }

    /// When another app starts music it takes the AirPods. EDITH steps back to a shared
    /// session so she keeps listening, and takes the stem presses back when the music stops.
    private func observeMusic() {
        let center = NotificationCenter.default
        musicObservers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil,
                                                 queue: .main) { [weak self] note in
            guard let self = self, self.superior, self.settings.stemControl,
                  let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  AVAudioSession.InterruptionType(rawValue: raw) == .began else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                guard self.superior else { return }
                if self.audio.configure(mic: self.settings.micSource, mixWithOthers: true) {
                    self.listener.restart()
                    self.note("Music started: still listening. Stem presses go to the music app until it stops.")
                }
            }
        })
        musicObservers.append(center.addObserver(forName: AVAudioSession.silenceSecondaryAudioHintNotification,
                                                 object: nil, queue: .main) { [weak self] note in
            guard let self = self, self.superior, self.settings.stemControl,
                  let raw = note.userInfo?[AVAudioSessionSilenceSecondaryAudioHintTypeKey] as? UInt,
                  AVAudioSession.SilenceSecondaryAudioHintType(rawValue: raw) == .end else { return }
            if self.audio.configure(mic: self.settings.micSource, mixWithOthers: false) {
                self.audio.startKeepAlive()
                self.enableStem()
                self.listener.restart()
            }
        })
    }

    // MARK: Hearing

    private func heardPartial(_ text: String, at t: Date) {
        guard !asleep else { return }
        // Someone is still talking: do not let the follow-up window close under them.
        if inConversation { holdFollowUp() }
        pace.observe(wordCount: Words.count(text), at: t.timeIntervalSinceReferenceDate)
        let rate = pace.wordsPerMinute(at: t.timeIntervalSinceReferenceDate) ?? 0
        wpm = Int(rate)
        guard settings.coachOn, call == nil, capture == .none, !inConversation else { return }
        if rate > Double(settings.maxWPM), t.timeIntervalSince(lastPaceNudge) > 20 {
            lastPaceNudge = t
            nudge(.slow, word: "Slow down", note: "Pace \(Int(rate)) wpm")
        }
    }

    private func heardSegment(_ text: String, at t: Date) {
        pace.utteranceEnded()

        // Asleep: only listen for "EDITH, wake up". Nothing is saved.
        if asleep {
            if SleepWake.isWake(text, names: names) { wake(greeting: true) }
            return
        }

        if pendingConfirm != nil, spokenOnlyConfirm {
            if let yes = Self.spokenRunIt(text), answerConfirmation(yes: yes) { return }
            if Self.spokenYesNo(text) == true {
                say("For this one, please say \"yes, run it\".")
                return
            }
        } else if pendingConfirm != nil, let yes = Self.spokenYesNo(text), answerConfirmation(yes: yes) { return }

        if settings.recordRecall { recall.add(.heard, text, at: t) }
        autopilot.heard(text, at: t)
        recent.append((t, text))
        recent.removeAll { Date().timeIntervalSince($0.t) > 300 }

        // Coach: fillers in the last minute.
        let fillers = FillerCounter(list: settings.fillers).count(in: text)
        if fillers > 0 { fillerTimes += Array(repeating: Date(), count: fillers) }
        fillerTimes.removeAll { Date().timeIntervalSince($0) > 60 }
        fillersLastMinute = fillerTimes.count
        if settings.coachOn, call == nil, capture == .none, !inConversation,
           fillersLastMinute >= settings.fillerLimit, Date().timeIntervalSince(lastFillerNudge) > 30 {
            lastFillerNudge = Date()
            fillerTimes.removeAll()
            nudge(.filler, word: "Fillers", note: "\(fillers) filler words just now")
        }

        // "Okay, that's enough, you can go off."
        if SleepWake.isSleep(text, names: names) {
            goToSleep()
            return
        }

        // Spoken commands.
        if let command = VoiceCommands.parse(text, extraWakeNames: names) {
            switch command {
            case .connect(let who):
                startCall(who)
                return
            case .disconnect:
                if call != nil {
                    endCall()
                    return
                }
            case .ask(let question):
                if call == nil && capture == .none {
                    handle(question)
                    return
                }
            }
        }

        switch capture {
        case .askEdith:
            cancelCapture()
            handle(text)
            return
        case .briefing:
            cancelCapture()
            briefing.answer(text)
            return
        case .none:
            break
        }

        if let who = call {
            continueCall(who, userText: text)
            return
        }

        if translatorTarget != nil, translateHeard(text) { return }

        // Mid-conversation: just keep talking, no wake word.
        if inConversation {
            if Dismissal.isDismissal(text) {
                closeFollowUp()
                say(["Anytime.", "Of course.", "Happy to help.", "Sure thing."].randomElement() ?? "Anytime.")
            } else {
                handle(text)
            }
            return
        }

        if settings.autoWhisper, !thinking, Cue.isQuestion(text), Date().timeIntervalSince(lastAuto) > 25 {
            lastAuto = Date()
            whisper(manual: false)
        }
    }

    private func nudge(_ tone: Tone, word: String, note text: String) {
        coachNote = text
        if settings.coachSpeaks {
            say(word, volume: 0.6)
        } else {
            audio.tone(tone)
        }
    }

    // MARK: Gestures

    private func gesture(_ g: HeadGesture) {
        guard !asleep else { return }
        if pendingConfirm != nil {
            if g == .doubleNod, spokenOnlyConfirm {
                say("This one needs your voice. Say \"yes, run it\", or shake to cancel.")
                return
            }
            if g == .doubleNod, answerConfirmation(yes: true) { return }
            if g == .shake, answerConfirmation(yes: false) { return }
        }
        note("Gesture: \(g.label)")
        if laptop.mouseOn {
            switch g {
            case .doubleNod: laptop.click(); return
            case .shake: laptop.setMouse(false); say("Head mouse off."); return
            default: break
            }
        }
        switch g {
        case .tiltRight:
            whisper(manual: true)
        case .tiltLeft:
            bookmark()
        case .doubleNod:
            if briefing.isPlaying {
                briefing.pauseForQuestion()
                startCapture(.briefing)
            } else {
                startCapture(.askEdith)
            }
        case .shake:
            stopEverything()
        }
    }

    /// Shake: the first thing that is happening stops. Interrupting her mid-sentence works too.
    func stopEverything() {
        if audio.isSpeaking || thinking {
            currentReply?.cancelled = true
            audio.hush()
            thinking = false
            openFollowUp()
        } else if capture != .none {
            cancelCapture()
            audio.tone(.off)
        } else if call != nil {
            endCall()
        } else if briefing.isPlaying {
            briefing.pause()
        } else if inConversation {
            closeFollowUp()
            audio.tone(.off)
        } else {
            audio.tone(.ack)
        }
    }

    // MARK: Capturing one spoken question

    func startCapture(_ kind: Capture) {
        guard superior else {
            note("Turn on Superior Mode to ask by voice.")
            return
        }
        if asleep { asleep = false }
        audio.hush()
        capture = kind
        audio.tone(.listen)
        captureTimer?.invalidate()
        captureTimer = Timer.scheduledTimer(withTimeInterval: 12, repeats: false) { [weak self] _ in
            guard let self = self, self.capture != .none else { return }
            self.cancelCapture()
            self.audio.tone(.off)
        }
    }

    private func cancelCapture() {
        captureTimer?.invalidate()
        captureTimer = nil
        capture = .none
    }

    // MARK: Personality

    private var aboutMeLine: String {
        let about = settings.aboutMe.trimmingCharacters(in: .whitespacesAndNewlines)
        return about.isEmpty ? "" : "About them: \(about)\n"
    }

    /// Who EDITH is and how she talks. Shared by every conversation.
    private func persona(_ extra: String = "") -> String {
        let address = userName.isEmpty ? "the user" : userName
        if settings.usesAppleBrain {
            // The on-device model is small: short, concrete instructions work far better.
            return """
                You are \(settings.name), \(address)'s assistant in their AirPods, like J.A.R.V.I.S.: \
                calm, quick, warm, a little witty. You can act, not just talk: you have tools to \
                search the web, read and add calendar events, add reminders, read Gmail, draft \
                emails, search Google Drive and search their memory of recent conversations.
                When a request needs one of these, call the tool. Never say you cannot do \
                something a tool covers. For anything current or that you are unsure about, \
                search the web instead of guessing.
                Answer in one to three short spoken sentences. Plain words only: no lists, no \
                markdown, no emoji, no links. Never say you are an AI model.
                Their words come from speech recognition and may have mistakes; guess what they \
                meant. If they speak Hindi or Punjabi, reply in simple romanised Hinglish.
                Now: \(Date().formatted(date: .abbreviated, time: .shortened)).
                \(aboutMeLine)\(extra)
                """
        }
        return """
            You are \(settings.name), \(address)'s personal AI, living in their AirPods. Think J.A.R.V.I.S. \
            with Tony Stark: quick, calm, warm, a little dry wit, loyal, never fawning, never robotic.
            This is a spoken conversation. Talk the way a sharp friend talks on a call: short sentences, \
            contractions, natural rhythm. Usually one to three sentences; go longer only when asked. \
            No lists, no markdown, no emoji, no "as an AI", no "great question". \
            \(userName.isEmpty ? "" : "Use their name, \(userName), now and then, not in every reply.")
            Their words come from speech recognition and may be garbled; work out what they meant and \
            only ask them to repeat if you truly cannot.
            Reply in the language they speak. For Hindi or Punjabi use natural romanised Hinglish.
            You cannot see their screen, calendar, messages or apps. If they ask for something you \
            cannot do, say so in one line and offer what you can.
            It is \(Date().formatted(date: .complete, time: .shortened)).
            \(aboutMeLine)\(extra)
            """
    }

    // MARK: Talking with EDITH

    func askEdith(_ question: String) {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        guard settings.canThink else {
            fail(settings.usesAppleBrain ? Brain.Failure.appleUnavailable(AppleBrain.status) : Brain.Failure.noKey(.claude))
            return
        }
        if Date().timeIntervalSince(lastExchange) > 300 {
            edithTurns = []
            conversation = []
        }
        lastExchange = Date()
        inConversation = true
        holdFollowUp()

        let small = settings.usesAppleBrain
        var extra = ""
        if !small {
            let memory = RecallSearch.context(for: q, in: recall.recent(days: 14), maxEntries: small ? 15 : 80)
            let memoryText = TextTools.clip(RecallSearch.render(memory), to: settings.contextBudget)
            extra = """

                MEMORY: lines their microphone heard recently, with times. Speakers are not \
                labelled and transcription has errors. Use it only if the question is about \
                something they heard, said or did.
                \(memoryText.isEmpty ? "(nothing yet)" : memoryText)

                LAST FEW MINUTES AROUND THEM:
                \(TextTools.clip(transcriptContext(seconds: small ? 60 : 180), to: small ? 600 : 6_000))
                """
        }

        edithTurns.append(Brain.Turn(role: "user", text: q))
        if edithTurns.count > 20 { edithTurns.removeFirst(edithTurns.count - 20) }
        while let first = edithTurns.first, first.role != "user" { edithTurns.removeFirst() }
        conversation.append(CallLine(fromUser: true, text: q))

        speakStreaming(.claude, system: persona(extra), turns: edithTurns,
                       model: settings.fastModel, maxTokens: 450,
                       agentMemory: small ? recall.recent(days: 14) : nil) { [weak self] text, finished in
            guard let self = self else { return }
            if text.isEmpty {
                // Nothing came back: drop the question so the history stays well-formed.
                if self.edithTurns.last?.role == "user" { self.edithTurns.removeLast() }
            } else {
                self.edithTurns.append(Brain.Turn(role: "assistant", text: text))
                self.conversation.append(CallLine(fromUser: false, text: text))
                self.lastAnswer = text
                self.recall.add(.ask, "Q: \(q)\nA: \(text)")
            }
            self.lastExchange = Date()
            self.openFollowUp()
            _ = finished
        }
    }

    /// "What did he say about...", "remind me", "earlier": questions that need memory.
    static func asksAboutThePast(_ q: String) -> Bool {
        let words = Set(q.lowercased().split { !$0.isLetter }.map(String.init))
        let cues: Set<String> = ["remember", "remind", "earlier", "yesterday", "said", "say", "told",
                                 "heard", "mentioned", "mention", "meeting", "ago", "before", "last",
                                 "recap", "summary", "summarise", "summarize", "discussed", "talked",
                                 "conversation", "kaha", "bola", "pehle", "kal"]
        return !words.isDisjoint(with: cues)
    }

    /// Streams a reply and speaks each sentence the moment it is ready.
    /// `done(text, finished)`: finished is false when it was interrupted or failed.
    private func speakStreaming(_ who: Assistant, system: String, turns: [Brain.Turn], model: String,
                                maxTokens: Int, agentMemory: [RecallEntry]? = nil,
                                done: @escaping (String, Bool) -> Void) {
        currentReply?.cancelled = true
        audio.hush()
        let state = ReplyState()
        currentReply = state
        thinking = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            guard let self = self, self.thinking, !state.cancelled, self.currentReply === state else { return }
            self.audio.tone(.ack)
        }
        let settings = self.settings
        Task {
            do {
                let full = try await Brain.stream(who, system: system, turns: turns, model: model,
                                                  maxTokens: maxTokens, settings: settings,
                                                  agentMemory: agentMemory) { sentence in
                    DispatchQueue.main.async {
                        guard !state.cancelled else { return }
                        self.thinking = false
                        state.pending += 1
                        self.say(sentence, interrupt: false) { finished in
                            state.pending -= 1
                            if !finished { state.cancelled = true }
                            self.finishReply(state, done)
                        }
                    }
                }
                await MainActor.run {
                    state.text = Brain.spoken(full)
                    state.streamDone = true
                    self.thinking = false
                    self.thinkingLine = ""
                    self.finishReply(state, done)
                }
            } catch {
                await MainActor.run {
                    state.streamDone = true
                    state.cancelled = true
                    self.thinking = false
                    self.fail(error)
                    self.finishReply(state, done)
                }
            }
        }
    }

    private func finishReply(_ state: ReplyState, _ done: (String, Bool) -> Void) {
        guard state.streamDone, state.pending == 0, !state.reported else { return }
        state.reported = true
        done(state.text, !state.cancelled)
    }

    // MARK: Whisper copilot

    private func transcriptContext(seconds: TimeInterval = 180) -> String {
        let now = Date()
        var lines = recent.filter { now.timeIntervalSince($0.t) <= seconds }.map {
            "[-\(Int(now.timeIntervalSince($0.t)))s] \($0.text)"
        }
        if !listener.partial.isEmpty { lines.append("[now] \(listener.partial)") }
        return lines.isEmpty ? "(quiet)" : lines.joined(separator: "\n")
    }

    static func looksLikeRefusal(_ text: String) -> Bool {
        let t = text.lowercased()
        return ["manipulat", "deceptiv", "i can't help", "i cannot help", "i can't assist", "i cannot assist",
                "i'm unable to", "i am unable to", "i can't provide", "i cannot provide"].contains { t.contains($0) }
    }

    func whisper(manual: Bool) {
        guard !thinking else { return }
        let context = transcriptContext()
        if context == "(quiet)" && !manual { return }
        thinking = true
        if manual { audio.tone(.ack) }
        // Plain, open wording: Apple's on-device model declines prompts that read as secretly
        // coaching someone during a conversation.
        let system = """
            You are \(settings.name), the user's note-taking helper. Below is a rough transcript of a \
            conversation the user is part of, from their own microphone, with recognition errors.
            \(aboutMeLine)Focus: \(settings.copilotMode.guidance)
            Suggest ONE helpful thing for the user: a fact, a number, a name, a good question to ask, \
            or a reply they could give. At most 20 words. Plain spoken words: no preamble, no \
            quotes, no markdown. If the conversation is in Hindi or Punjabi, answer in romanised \
            Hinglish. \(manual ? "The user asked for a suggestion, so always give one." : "If nothing is genuinely useful, reply exactly SKIP.")
            """
        let fallback = """
            Here are notes from a conversation the user is in. Suggest one short, friendly question \
            or reply the user could say next. At most 20 words, plain words only.
            """
        Task {
            do {
                var reply: String
                do {
                    reply = try await Brain.ask(system: system, user: context, model: settings.fastModel,
                                                maxTokens: 120, settings: settings, timeout: 20)
                } catch Brain.Failure.appleDeclined {
                    reply = ""
                }
                // The model sometimes declines in plain text instead of an error.
                if reply.isEmpty || Suit.looksLikeRefusal(reply) {
                    reply = try await Brain.ask(system: fallback, user: context, model: settings.fastModel,
                                                maxTokens: 80, settings: settings, timeout: 15)
                    if Suit.looksLikeRefusal(reply) { throw Brain.Failure.appleDeclined }
                }
                await MainActor.run {
                    self.thinking = false
                    let clean = Brain.spoken(reply)
                    if clean.uppercased().hasPrefix("SKIP") { return }
                    self.lastWhisper = clean
                    self.recall.add(.whisper, clean)
                    self.say(clean)
                }
            } catch {
                await MainActor.run {
                    self.thinking = false
                    self.fail(error)
                }
            }
        }
    }

    func bookmark() {
        let context = recent.filter { Date().timeIntervalSince($0.t) <= 45 }.map { $0.text }.joined(separator: " ")
        let text = context.isEmpty ? (listener.partial.isEmpty ? "(bookmark)" : listener.partial) : context
        recall.add(.bookmark, text)
        audio.tone(.bookmark)
        note("Bookmarked")
    }

    // MARK: Voice lines to Claude and ChatGPT

    func startCall(_ who: Assistant) {
        let hasKey: Bool
        switch who {
        case .claude: hasKey = settings.hasAnthropicKey
        case .chatgpt: hasKey = settings.hasOpenAIKey
        case .llama: hasKey = settings.hasLlamaKey
        }
        guard hasKey else {
            // No API key: hand over to the Claude or ChatGPT app and its subscription.
            openApp(who)
            return
        }
        cancelCapture()
        closeFollowUp()
        call = who
        callTurns = []
        callLines = []
        listener.silenceToCommit = 0.9
        audio.tone(.connect)
        note("Connected to \(who.label)")
        say("\(who.label) here. Go ahead.")
    }

    func endCall(silent: Bool = false) {
        guard let who = call else { return }
        call = nil
        callTurns = []
        currentReply?.cancelled = true
        audio.hush()
        listener.silenceToCommit = 1.0
        if !silent { audio.tone(.disconnect) }
        note("Disconnected from \(who.label)")
    }

    private func continueCall(_ who: Assistant, userText: String) {
        callTurns.append(Brain.Turn(role: "user", text: userText))
        callLines.append(CallLine(fromUser: true, text: userText))
        if callTurns.count > 24 { callTurns.removeFirst(callTurns.count - 24) }
        while let first = callTurns.first, first.role != "user" { callTurns.removeFirst() }
        let system = """
            You are \(who.label), on a hands-free voice call with the user through their AirPods. \
            Their words are transcribed by speech recognition and may contain errors; infer what \
            they meant. Talk like a person on a call: short spoken sentences, usually one to three, \
            contractions, no markdown, no lists unless asked, no URLs. If they speak Hindi or Punjabi, \
            reply in natural romanised Hinglish.
            \(aboutMeLine)
            """
        let model = who == .claude ? settings.fastModel : who == .llama ? settings.llamaModel : settings.openAIModel
        speakStreaming(who, system: system, turns: callTurns, model: model, maxTokens: 450) { [weak self] text, _ in
            guard let self = self, self.call == who else { return }
            if text.isEmpty {
                if self.callTurns.last?.role == "user" { self.callTurns.removeLast() }
            } else {
                self.callTurns.append(Brain.Turn(role: "assistant", text: text))
                self.callLines.append(CallLine(fromUser: false, text: text))
            }
        }
    }

    /// Opens the installed Claude or ChatGPT app (their links open the app when it is installed).
    /// iOS only switches apps while the phone is unlocked.
    func openApp(_ who: Assistant) {
        let app = who == .claude ? "claude://" : who == .llama ? "" : "chatgpt://"
        let web = who == .claude ? "https://claude.ai/new" : who == .llama ? "https://www.meta.ai/" : "https://chatgpt.com/"
        say("Opening \(who.label). Unlock your phone if it's locked, then tap the voice button.")
        let openWeb = { [weak self] in
            guard let url = URL(string: web) else { return }
            UIApplication.shared.open(url) { ok in
                if !ok { self?.note("Could not open \(who.label): unlock the phone and try again.") }
            }
        }
        if let url = URL(string: app), !app.isEmpty {
            UIApplication.shared.open(url) { ok in if !ok { openWeb() } }
        } else {
            openWeb()
        }
        note("Opening the \(who.label) app")
    }

    // MARK: Output

    @Published var naturalVoiceStatus = "Off"

    /// Turns the neural voice on or off; the first time it downloads (~170 MB) in the background,
    /// and until then EDITH keeps the system voice.
    func applyNaturalVoice() {
        audio.naturalOn = settings.naturalVoiceOn
        audio.naturalVoice = settings.naturalVoiceID
        audio.natural.onStateChanged = { [weak self] state in
            switch state {
            case .off: self?.naturalVoiceStatus = "Off"
            case .loading: self?.naturalVoiceStatus = "Downloading and loading (first time ~170 MB)…"
            case .ready: self?.naturalVoiceStatus = "Ready. Neural voice in use."
            case .failed(let why): self?.naturalVoiceStatus = "Could not load, using the system voice: \(why)"
            }
        }
        if settings.naturalVoiceOn { audio.natural.prepare() }
    }

    func say(_ text: String, volume: Double? = nil, interrupt: Bool = true, language: String? = nil,
             completion: ((Bool) -> Void)? = nil) {
        if !audio.isConfigured { prepareAudio() }
        listener.echoReference = String((listener.echoReference + " " + text).suffix(600))
        audio.speak(text, rate: settings.whisperRate, volume: volume ?? settings.whisperVolume,
                    language: language ?? settings.speechLanguage, voiceID: language == nil ? settings.voiceID : "",
                    interrupt: interrupt, completion: completion)
    }

    func note(_ text: String) {
        log.append(LogLine(t: Date(), text: text))
        if log.count > 150 { log.removeFirst(log.count - 150) }
    }

    private func fail(_ error: Error) {
        let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        note("Error: \(message)")
        if let failure = error as? Brain.Failure, case .appleDeclined = failure {
            say("I can't help with that one on the phone's model. Try asking it another way.")
        } else {
            audio.tone(.error)
        }
    }
}

// MARK: - EDITH-Tiny: the action model drives, Apple Intelligence talks

extension Suit {
    /// Every request goes here. EDITH-Tiny picks the action in a fraction of a second;
    /// plain code carries it out; Apple Intelligence speaks the result.
    func handle(_ spoken: String) {
        var text = spoken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        // Answering a "what time?" style question: join it to the original request.
        if let pending = pendingClarify, Date().timeIntervalSince(pending.at) < 40 {
            text = pending.text + " " + text
        }
        pendingClarify = nil
        if let feature = FeatureCommands.parse(text) {
            runFeature(feature, said: text)
            return
        }
        guard settings.useTiny, EdithTiny.isInstalled else {
            askEdith(text)
            return
        }
        lastExchange = Date()
        inConversation = true
        holdFollowUp()
        thinking = true
        Task {
            let action = try? await EdithTiny.shared.act(text)
            let latency = await EdithTiny.shared.lastLatency
            await MainActor.run {
                self.thinking = false
                guard let action = action else {
                    self.note("EDITH-Tiny unsure; Apple Intelligence takes it")
                    self.askEdith(text)
                    return
                }
                self.note(String(format: "EDITH-Tiny: %@ in %.0f ms", action.tool, latency * 1000))
                self.perform(action, said: text)
            }
        }
    }

    private func perform(_ a: EdithTiny.Action, said: String) {
        switch a.tool {
        case "chat":
            askEdith(said)
        case "web_search":
            let q = a.string("query").isEmpty ? said : a.string("query")
            runAbility(said, tool: "web search") { await Abilities.webSearch(q) }
        case "calendar_read":
            let days = ["today": 0, "tomorrow": 1, "day_after": 2, "week": 6][a.string("day")] ?? 0
            runAbility(said, tool: "calendar") { await Abilities.calendarEvents(daysAhead: days) }
        case "calendar_add":
            guard let clock = TinyTime.clock(a.string("time")) else { return clarify(said, missing: "time") }
            let (h, m) = clock
            let title = a.string("title").isEmpty ? "Event" : a.string("title")
            let offset = TinyTime.dayOffset(a.string("day"))
            let mins = a.int("duration_min", 30)
            let when = Self.describe(offset: offset, hour: h, minute: m)
            askToConfirm("Add \(title), \(when), for \(mins) minutes?") { [weak self] in
                self?.runAbility(said, tool: "calendar", speakRaw: true) {
                    await Abilities.addEvent(title: title, dayOffset: offset, hour: h, minute: m, minutes: mins)
                }
            }
        case "reminder_add":
            let title = a.string("title").isEmpty ? said : a.string("title")
            let dayToken = a.string("day")
            let offset = dayToken.isEmpty ? -1 : TinyTime.dayOffset(dayToken)
            let clock = TinyTime.clock(a.string("time"))
            let hour = clock?.0 ?? -1, minute = clock?.1 ?? 0
            runAbility(said, tool: "reminders", speakRaw: true) {
                await Abilities.addReminder(title: title, dayOffset: offset, hour: hour, minute: minute)
            }
        case "gmail_search":
            let q = a.string("query")
            runAbility(said, tool: "Gmail") { await Abilities.gmailSearch(q) }
        case "email_draft":
            let to = a.string("to"), subject = a.string("subject"), body = a.string("body")
            guard !to.isEmpty else { return clarify(said, missing: "recipient") }
            Task {
                let address = to.contains("@") ? to : await ContactBook.email(for: to)
                await MainActor.run {
                    guard let address = address else {
                        self.say("I couldn't find an email address for \(to) in your contacts. Say their address.")
                        self.pendingClarify = (said, Date())
                        self.openFollowUp()
                        return
                    }
                    self.askToConfirm("Draft an email to \(to) saying: \(body)") { [weak self] in
                        self?.runAbility(said, tool: "Gmail", speakRaw: true) {
                            await Abilities.gmailDraft(to: address, subject: subject, body: body)
                        }
                    }
                }
            }
        case "drive_search":
            let q = a.string("query")
            runAbility(said, tool: "Google Drive") { await Abilities.driveSearch(q) }
        case "memory_search":
            let q = a.string("query").isEmpty ? said : a.string("query")
            let entries = recall.recent(days: 14)
            runAbility(said, tool: "memory") { Abilities.memory(q, in: entries) }
        case "music":
            MusicControl.perform(a.string("action"))
            audio.tone(.ack)
            openFollowUp()
        case "call_assistant":
            let who = a.string("who")
            startCall(who == "chatgpt" ? .chatgpt : (who == "llama" || who == "meta") ? .llama : .claude)
        case "whisper":
            whisper(manual: true)
        case "bookmark":
            bookmark()
        case "briefing":
            say("Starting your briefing.")
            briefing.build()
        case "sleep":
            goToSleep()
        case "stop":
            stopEverything()
        case "clarify":
            clarify(said, missing: a.string("missing"))
        default:
            askEdith(said)
        }
    }

    /// Runs an ability, then Apple Intelligence turns its result into a short spoken answer.
    private func runAbility(_ said: String, tool: String, speakRaw: Bool = false,
                            _ work: @escaping () async -> String) {
        thinking = true
        holdFollowUp()
        Task {
            let result = await work()
            await MainActor.run {
                self.thinking = false
                self.recall.add(.ask, "Q: \(said)\nA (\(tool)): \(TextTools.clip(result, to: 600))")
                // Short results are already a sentence ("Added.", "Reminder set for 5 PM."): say them
                // straight away instead of waiting seconds for a model to rephrase them.
                if speakRaw || !self.settings.canThink || result.count <= 160 {
                    self.say(TextTools.clip(result, to: 320)) { [weak self] _ in self?.openFollowUp() }
                    return
                }
                let extra = """

                    The \(tool) action already ran. Its result is below. Answer their request from \
                    it in one or two short spoken sentences. Do not mention tools or JSON.
                    RESULT:
                    \(TextTools.clip(result, to: 1_200))
                    """
                self.speakStreaming(.claude, system: self.persona(extra), turns: [Brain.Turn(role: "user", text: said)],
                                    model: self.settings.fastModel, maxTokens: 120) { [weak self] text, _ in
                    guard let self = self else { return }
                    if !text.isEmpty {
                        self.conversation.append(CallLine(fromUser: true, text: said))
                        self.conversation.append(CallLine(fromUser: false, text: text))
                        self.lastAnswer = text
                    }
                    self.openFollowUp()
                }
            }
        }
    }

    private func clarify(_ said: String, missing: String) {
        let question: String
        switch missing {
        case "time": question = "What time?"
        case "recipient": question = "Who should I send it to?"
        case "title": question = "What should I call it?"
        default: question = "What exactly should I look up?"
        }
        pendingClarify = (said, Date())
        say(question) { [weak self] _ in self?.openFollowUp() }
    }

    // MARK: Nod to confirm, shake to cancel

    func askToConfirm(_ summary: String, spokenOnly: Bool = false, run: @escaping () -> Void) {
        pendingConfirm = run
        spokenOnlyConfirm = spokenOnly
        confirmTimer?.invalidate()
        let ask = spokenOnly
            ? "This can delete, install or reach the network, so say \"yes, run it\" to confirm, or shake to cancel."
            : "Nod to confirm, or shake to cancel."
        say("\(summary) \(ask)") { [weak self] _ in self?.openFollowUp() }
        confirmTimer = Timer.scheduledTimer(withTimeInterval: 15, repeats: false) { [weak self] _ in
            guard let self = self, self.pendingConfirm != nil else { return }
            self.pendingConfirm = nil
            self.spokenOnlyConfirm = false
            self.say("Okay, I've left it.")
        }
    }

    /// true if the gesture or words answered a pending confirmation.
    func answerConfirmation(yes: Bool) -> Bool {
        guard let run = pendingConfirm else { return false }
        pendingConfirm = nil
        spokenOnlyConfirm = false
        confirmTimer?.invalidate()
        if yes {
            audio.tone(.ack)
            run()
        } else {
            audio.tone(.off)
            say("Cancelled.")
        }
        return true
    }

    /// For risky confirmations: only "yes, run it" (or "run it") confirms; a plain "yes" does not.
    static func spokenRunIt(_ text: String) -> Bool? {
        if spokenYesNo(text) == false { return false }
        let t = text.lowercased()
        return t.contains("run it") || t.contains("chala do") ? true : nil
    }

    static func spokenYesNo(_ text: String) -> Bool? {
        let w = Set(text.lowercased().split { !$0.isLetter }.map(String.init))
        if !w.isDisjoint(with: ["yes", "yeah", "yep", "confirm", "sure", "haan", "han", "ok", "okay", "do", "go"]) { return true }
        if !w.isDisjoint(with: ["no", "nope", "cancel", "nahi", "mat", "dont", "stop"]) { return false }
        return nil
    }

    static func describe(offset: Int, hour: Int, minute: Int) -> String {
        let day = offset == 0 ? "today" : offset == 1 ? "tomorrow" : "in \(offset) days"
        let h12 = hour % 12 == 0 ? 12 : hour % 12
        let mm = minute == 0 ? "" : String(format: ":%02d", minute)
        return "\(day) at \(h12)\(mm) \(hour < 12 ? "AM" : "PM")"
    }
}
