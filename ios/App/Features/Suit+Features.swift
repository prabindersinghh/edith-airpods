import EdithCore
import Foundation
import UIKit

/// The companion features: posture coach, sound alerts, translator, heart rate, place notes,
/// Learn While Walking, walking directions, Look, and laptop control.
extension Suit {
    func wireFeatures() {
        reader.suit = self
        head.onPostureSecond = { [weak self] dev in self?.posture.second(dev) }
        head.onAngles = { [weak self] yaw, pitch in self?.laptop.angles(yaw: yaw, pitch: pitch) }
        listener.onBuffer = { [weak self] buffer, t in self?.sounds.feed(buffer, at: t) }
        posture.onRemind = { [weak self] line in
            guard let self = self, self.canInterrupt else { return }
            self.say(line, interrupt: false)
        }
        sounds.onAlert = { [weak self] line in
            guard let self = self, self.superior, !self.asleep else { return }
            self.audio.tone(.listen)
            self.say(line)
            self.note("Sound: \(line)")
        }
        walk.onSay = { [weak self] line in self?.say(line) }
    }

    /// Quiet moments only: not on a call, not mid-answer, not while reading aloud.
    var canInterrupt: Bool { superior && !asleep && call == nil && !reader.isReading && !audio.isSpeaking }

    func applyFeatureSettings() {
        posture.enabled = settings.postureOn
        sounds.enabled = settings.soundAlertsOn
        laptop.host = settings.laptopHost
        laptop.code = settings.laptopCode
        laptop.sensitivity = settings.headMouseSensitivity
    }

    // MARK: Dispatch

    func runFeature(_ f: Feature, said: String) {
        note("Feature: \(f)")
        switch f {
        case .posture(let on):
            guard let on = on else { reply(posture.summary()); return }
            settings.postureOn = on
            applyFeatureSettings()
            if on && !head.isRunning { head.start() }
            reply(on ? "Posture coach on. Sit up straight and say \"I'm sitting straight\" so I know your upright."
                     : "Posture coach off.")
        case .postureCalibrate:
            head.setUpright()
            reply("Got it. That's your upright.")
        case .soundAlerts(let on):
            settings.soundAlertsOn = on
            applyFeatureSettings()
            reply(on ? "Sound alerts on. I'll tell you about doorbells, alarms, sirens, knocks and car horns."
                     : "Sound alerts off.")
        case .translate(let text, let to):
            work { await self.translate(text, to: to) }
        case .translator(let on, let to):
            translatorTarget = on ? to : nil
            reply(on ? "Translator on. I'll whisper everything I hear in \(to.capitalized). Say \"stop translating\" to end."
                     : "Translator off.")
        case .heartRate:
            work { await Pulse.latest() }
        case .placeNote(let text):
            work { await self.places.save(text) }
        case .placeRecall:
            work { await self.places.nearby() }
        case .readResume:
            if reader.hasDocument { reader.resume() } else {
                reply("Nothing to read yet. Open Settings, Learn While Walking, and choose a PDF or paste a link.")
            }
        case .readPause:
            reader.pause()
            reply("Paused. Say \"continue reading\" when you're ready.")
        case .readExplain:
            let passage = reader.recentText
            guard !passage.isEmpty else { reply("I'm not reading anything right now."); return }
            reader.pause()
            work { await self.think("Explain this passage simply in three spoken sentences, with one everyday example.", passage) }
        case .readSummary:
            let digest = reader.digest
            guard !digest.isEmpty else { reply("I'm not reading anything right now."); return }
            reader.pause()
            work { await self.think("Summarise this document in five spoken sentences: the question, the method, the key result, why it matters, and one limitation.", digest) }
        case .walkTo(let place):
            work { await self.walk.start(to: place) }
        case .walkStop:
            walk.stop()
            reply("Navigation stopped.")
        case .look:
            lookRequested = true
            reply("Point your phone's camera and take a photo.")
        case .laptopMouse(let on):
            guard laptop.isConfigured else {
                reply("Pair your laptop first: run EDITH Desk on it, then add its address and code in Settings, Laptop.")
                return
            }
            if on && !head.isRunning { head.start() }
            laptop.setMouse(on)
            reply(on ? "Head mouse on. Turn your head to move, double-nod to click, shake to stop." : "Head mouse off.")
        case .laptop(let command):
            work { await self.laptop.command(command) }
        case .code(let agent, let task):
            codeByVoice(agent: agent, task: task)
        case .openApp(let app):
            open(app)
        case .openUnknown(let name):
            reply("I don't have a link for \(name) yet. I can open apps like YouTube, WhatsApp, Instagram, Spotify, ChatGPT and Claude.")
        }
    }

    /// Opens an app on the iPhone through its own link, so ChatGPT opens the ChatGPT app and not
    /// a browser. Falls back to the website only when the app is not installed.
    private func open(_ app: AppLinks.Target) {
        guard let url = URL(string: app.app) else { return }
        audio.tone(.ack)
        UIApplication.shared.open(url, options: [:]) { [weak self] ok in
            guard let self = self else { return }
            if ok { self.note("Opened \(app.name)"); return }
            if let web = app.web, let site = URL(string: web) {
                UIApplication.shared.open(site, options: [:]) { okWeb in
                    if !okWeb { self.reply("I couldn't open \(app.name). Unlock your phone and try again.") }
                }
            } else {
                self.reply("\(app.name) isn't installed, or your phone is locked. Unlock it and try again.")
            }
        }
    }

    /// Types the task into the laptop's focused terminal, reads it back, and presses Enter on a nod.
    private func codeByVoice(agent: String, task: String) {
        guard laptop.isConfigured else {
            reply("Pair your laptop first: run EDITH Desk on it, then add its address and code in Settings, Laptop.")
            return
        }
        holdFollowUp()
        Task {
            let typed = await laptop.command("type " + task)
            await MainActor.run {
                guard typed == "Typed." else { self.reply(typed); return }
                self.askToConfirm("I've typed it for \(agent): \(task).",
                                  spokenOnly: TerminalRisk.isRisky(task)) { [weak self] in
                    guard let self = self else { return }
                    self.work {
                        let sent = await self.laptop.command("press enter")
                        return sent == "Pressed." ? "Sent to \(agent)." : sent
                    }
                }
            }
        }
    }

    private func reply(_ text: String) {
        say(text) { [weak self] _ in self?.openFollowUp() }
    }

    private func work(_ job: @escaping () async -> String) {
        holdFollowUp()
        Task {
            let line = await job()
            await MainActor.run { self.reply(line) }
        }
    }

    /// One prompt to whichever brain is set up (Apple Intelligence or Claude).
    func think(_ instruction: String, _ material: String) async -> String {
        guard settings.canThink else { return "I need Apple Intelligence or a Claude key for that." }
        do {
            return try await Brain.ask(system: instruction + " Plain spoken English, no lists, no markdown.",
                                       user: TextTools.clip(material, to: settings.usesAppleBrain ? 3_000 : 12_000),
                                       model: settings.fastModel, maxTokens: 350, settings: settings)
        } catch {
            return error.localizedDescription
        }
    }

    // MARK: Translation

    static func speechCode(_ language: String) -> String {
        ["hindi": "hi-IN", "punjabi": "pa-IN", "urdu": "ur-PK", "english": "en-IN", "spanish": "es-ES",
         "french": "fr-FR", "german": "de-DE", "arabic": "ar-SA", "japanese": "ja-JP", "chinese": "zh-CN",
         "korean": "ko-KR", "italian": "it-IT", "portuguese": "pt-BR", "russian": "ru-RU", "bengali": "bn-IN",
         "tamil": "ta-IN", "telugu": "te-IN", "marathi": "mr-IN", "gujarati": "gu-IN"][language] ?? "en-IN"
    }

    func translationText(_ text: String, to language: String) async -> String {
        guard settings.canThink else { return "I need Apple Intelligence or a Claude key to translate." }
        let script = language == "punjabi" ? " Write Punjabi in Gurmukhi script." : language == "hindi" ? " Write Hindi in Devanagari script." : ""
        do {
            let out = try await Brain.ask(
                system: "You are a live interpreter. Translate the user's words into natural spoken \(language.capitalized).\(script) The input may be Hindi, Punjabi, English or a mix, possibly with speech-recognition errors; translate the meaning. Reply with the translation only.",
                user: text, model: settings.fastModel, maxTokens: 200, settings: settings)
            return out.trimmingCharacters(in: .whitespacesAndNewlines)
        } catch {
            return error.localizedDescription
        }
    }

    private func translate(_ text: String, to language: String) async -> String {
        let out = await translationText(text, to: language)
        await MainActor.run {
            self.say(out, language: Self.speechCode(language)) { [weak self] _ in self?.openFollowUp() }
        }
        return ""
    }

    /// Translator mode: whisper each heard line. Returns true when the line was handled.
    func translateHeard(_ text: String) -> Bool {
        guard let target = translatorTarget else { return false }
        if case .translator(false, _)? = FeatureCommands.parse(text) {
            runFeature(.translator(on: false, to: target), said: text)
            return true
        }
        Task {
            let out = await translationText(text, to: target)
            await MainActor.run {
                self.note("Translated: \(out)")
                self.say(out, interrupt: false, language: Self.speechCode(target))
            }
        }
        return true
    }
}
