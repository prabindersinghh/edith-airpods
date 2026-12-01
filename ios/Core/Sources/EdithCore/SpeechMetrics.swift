import Foundation

public enum Words {
    /// Lower-cased words, punctuation removed. Keeps letters from any script (Hindi, Punjabi).
    public static func tokens(_ text: String) -> [String] {
        text.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "'")).inverted)
            .filter { !$0.isEmpty }
    }

    public static func count(_ text: String) -> Int {
        tokens(text).count
    }
}

/// Counts verbal fillers ("basically", "you know", "matlab") in a piece of text.
public struct FillerCounter {
    public static let defaults = [
        "um", "umm", "uh", "uhh", "er", "erm", "hmm",
        "basically", "actually", "literally", "you know", "i mean",
        "kind of", "sort of", "so yeah", "matlab", "like i said",
    ]

    public let phrases: [[String]]

    public init(phrases: [String] = FillerCounter.defaults) {
        self.phrases = phrases
            .map { Words.tokens($0) }
            .filter { !$0.isEmpty }
    }

    /// Parses a comma-separated list typed in Settings.
    public init(list: String) {
        let items = list.split(separator: ",").map { String($0) }
        self.init(phrases: items.isEmpty ? FillerCounter.defaults : items)
    }

    public func count(in text: String) -> Int {
        let words = Words.tokens(text)
        guard !words.isEmpty else { return 0 }
        var total = 0
        var i = 0
        while i < words.count {
            var matched = 0
            for phrase in phrases where phrase.count > matched {
                if i + phrase.count <= words.count && Array(words[i..<(i + phrase.count)]) == phrase {
                    matched = phrase.count
                }
            }
            if matched > 0 {
                total += 1
                i += matched
            } else {
                i += 1
            }
        }
        return total
    }
}

/// Speaking pace from a live transcript.
///
/// The speech recogniser reports the growing text of the current utterance many times a
/// second. Feed each update's word count; the meter keeps only the increases, so a
/// recogniser revising earlier words does not count twice.
public struct PaceMeter {
    public var window: Double
    private var events: [(t: Double, words: Int)] = []
    private var lastCount = 0

    public init(window: Double = 20) {
        self.window = window
    }

    public mutating func observe(wordCount: Int, at t: Double) {
        if wordCount > lastCount {
            events.append((t, wordCount - lastCount))
        }
        lastCount = wordCount
        events.removeAll { t - $0.t > window }
    }

    /// The current utterance ended: the next one starts again from zero words.
    public mutating func utteranceEnded() {
        lastCount = 0
    }

    public mutating func reset() {
        events.removeAll()
        lastCount = 0
    }

    /// Words per minute over the window, or nil with too little speech to judge.
    public func wordsPerMinute(at t: Double) -> Double? {
        let recent = events.filter { t - $0.t <= window }
        let words = recent.reduce(0) { $0 + $1.words }
        guard words >= 8, let first = recent.first else { return nil }
        let span = max(6.0, t - first.t)
        return Double(words) / span * 60
    }
}

/// Does the latest thing said sound like a question or a request for information?
public enum Cue {
    static let starters: [[String]] = [
        "what", "why", "how", "when", "where", "who", "which", "whose",
        "can you", "could you", "do you", "did you", "would you", "will you", "are you",
        "is it", "is there", "what's", "how's", "tell me",
        "kya", "kyun", "kyon", "kaise", "kitna", "kitne", "kab", "kahan", "kaun",
    ].map { Words.tokens($0) }

    public static func isQuestion(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasSuffix("?") { return true }
        // Look at the last sentence only.
        let sentences = trimmed.split(whereSeparator: { ".!\n".contains($0) })
        guard let last = sentences.last else { return false }
        let words = Words.tokens(String(last))
        guard !words.isEmpty else { return false }
        // A question word near the start: "so what is", "okay can you".
        for offset in 0..<min(3, words.count) {
            for starter in starters where offset + starter.count <= words.count {
                if Array(words[offset..<(offset + starter.count)]) == starter { return true }
            }
        }
        // Hindi questions often end with "kya" or "na".
        if let tail = words.last, ["kya", "na", "hai na"].contains(tail), words.count >= 3 { return true }
        return false
    }
}
