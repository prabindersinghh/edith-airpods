import EdithCore
import Foundation

/// Learn while walking: feeds, pages and your own memory turned into a spoken briefing
/// you can interrupt with a double nod to ask questions.
final class Briefing: ObservableObject {
    @Published private(set) var status = "No briefing yet"
    @Published private(set) var sections: [String] = []
    @Published private(set) var index = 0
    @Published private(set) var isBuilding = false
    @Published private(set) var isPlaying = false
    @Published private(set) var lastAnswer = ""
    @Published var extraText = ""

    private unowned let suit: Suit
    private var script = ""
    private var material = ""

    init(suit: Suit) {
        self.suit = suit
    }

    private var settings: AppSettings { suit.settings }

    // MARK: Build

    func build() {
        guard !isBuilding else { return }
        isBuilding = true
        status = "Reading your sources..."
        let lines = settings.briefSources
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") }
        let extra = extraText
        // The on-device model has a small context: keep its briefings short.
        let small = settings.usesAppleBrain
        let minutes = small ? min(settings.briefMinutes, 3) : settings.briefMinutes
        Task {
            var parts: [String] = []
            for line in lines {
                if let part = await self.gather(line) { parts.append(part) }
            }
            if !extra.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                parts.append("PASTED BY THE USER:\n\(TextTools.clip(extra, to: 12_000))")
            }
            let material = TextTools.clip(parts.joined(separator: "\n\n---\n\n"), to: small ? 3_000 : 60_000)
            guard !material.isEmpty else {
                await MainActor.run {
                    self.isBuilding = false
                    self.status = "Nothing to brief: add sources or paste text."
                }
                return
            }
            await MainActor.run { self.status = "Writing your \(minutes)-minute briefing..." }
            let about = self.settings.aboutMe.trimmingCharacters(in: .whitespacesAndNewlines)
            let system = """
                You write spoken audio briefings for one listener who is walking with AirPods in. \
                Length: about \(minutes) minutes, roughly \(minutes * 150) words. Conversational and \
                clear, like a smart friend catching them up. No markdown, no bullet symbols, no URLs, \
                no emoji. Start with a one-sentence overview of what is coming. Group related items, \
                lead with what matters most to this listener, and say why it matters. Put a line with \
                only ### between sections.
                \(about.isEmpty ? "" : "The listener: \(about)")
                """
            do {
                let reply = try await Brain.ask(system: system, user: material, model: self.settings.smartModel,
                                                maxTokens: min(8000, minutes * 400), settings: self.settings,
                                                timeout: 120)
                await MainActor.run {
                    self.material = material
                    self.script = reply
                    self.sections = TextTools.sections(reply)
                    self.index = 0
                    self.isBuilding = false
                    self.status = "Ready: \(self.sections.count) sections"
                }
            } catch {
                await MainActor.run {
                    self.isBuilding = false
                    self.status = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                }
            }
        }
    }

    /// One source line: "recall:today", "recall:yesterday", or a web page / RSS feed URL.
    private func gather(_ line: String) async -> String? {
        if line.lowercased().hasPrefix("recall:") {
            let which = line.lowercased().dropFirst(7)
            let day = which.hasPrefix("yester")
                ? Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date()
                : Date()
            let entries = await MainActor.run { self.suit.recall.entries(on: day) }
            guard !entries.isEmpty else { return nil }
            return "WHAT THE LISTENER HEARD AND SAID (\(which)):\n"
                + TextTools.clip(RecallSearch.render(entries), to: 12_000)
        }
        guard let url = URL(string: line), url.scheme?.hasPrefix("http") == true else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue("Mozilla/5.0 (iPhone) EDITH/1.0", forHTTPHeaderField: "User-Agent")
        guard let fetched = try? await URLSession.shared.data(for: request) else {
            await MainActor.run { self.suit.note("Could not fetch \(line)") }
            return nil
        }
        let data = fetched.0
        let text = String(decoding: data, as: UTF8.self)
        if FeedParser.looksLikeFeed(text) {
            let items = FeedParser.parse(data, limit: 8)
            guard !items.isEmpty else { return nil }
            let body = items.map { "- \($0.title): \($0.summary)" }.joined(separator: "\n")
            return "FEED \(url.host ?? line):\n\(body)"
        }
        let page = TextTools.stripHTML(text)
        guard !page.isEmpty else { return nil }
        return "PAGE \(url.host ?? line):\n\(TextTools.clip(page, to: 6000))"
    }

    // MARK: Playback

    func play() {
        guard !sections.isEmpty else { return }
        suit.prepareAudio()
        isPlaying = true
        speakCurrent()
    }

    private func speakCurrent() {
        guard isPlaying, index < sections.count else {
            if isPlaying {
                isPlaying = false
                suit.say("That's your briefing.")
            }
            return
        }
        status = "Section \(index + 1) of \(sections.count)"
        suit.say(sections[index]) { [weak self] finished in
            guard let self = self, finished, self.isPlaying else { return }
            self.index += 1
            self.speakCurrent()
        }
    }

    func pause() {
        isPlaying = false
        suit.audio.hush()
        status = "Paused at section \(index + 1)"
    }

    func next() {
        guard index + 1 < sections.count else { return }
        let wasPlaying = isPlaying
        isPlaying = false
        suit.audio.hush()
        index += 1
        if wasPlaying { play() }
    }

    func previous() {
        let wasPlaying = isPlaying
        isPlaying = false
        suit.audio.hush()
        index = max(0, index - 1)
        if wasPlaying { play() }
    }

    /// Double nod while playing: pause and listen for a question.
    func pauseForQuestion() {
        isPlaying = false
        suit.audio.hush()
        status = "Listening for your question..."
    }

    /// Answers a spoken question about the briefing, then carries on.
    func answer(_ question: String) {
        status = "Thinking..."
        let system = """
            The listener paused their audio briefing to ask a question. Answer in two to four short \
            spoken sentences, no markdown. Use the briefing and its source material; if they do not \
            cover it, say so and answer from general knowledge.
            """
        let user = """
            BRIEFING:
            \(TextTools.clip(script, to: 12_000))

            SOURCE MATERIAL:
            \(TextTools.clip(material, to: 20_000))

            QUESTION: \(question)
            """
        Task {
            do {
                let reply = try await Brain.ask(system: system, user: user, model: settings.smartModel,
                                                maxTokens: 300, settings: settings, timeout: 40)
                await MainActor.run {
                    let clean = Brain.spoken(reply)
                    self.lastAnswer = clean
                    self.suit.recall.add(.ask, "Briefing Q: \(question)\nA: \(clean)")
                    self.suit.say(clean) { [weak self] _ in
                        guard let self = self else { return }
                        // Resume where it stopped.
                        self.play()
                    }
                }
            } catch {
                await MainActor.run {
                    self.status = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                }
            }
        }
    }
}
