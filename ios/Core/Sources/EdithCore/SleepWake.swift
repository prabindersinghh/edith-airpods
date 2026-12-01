import Foundation

/// Spoken sleep and wake: "okay that's enough, you can go off" puts the assistant to sleep;
/// "EDITH, wake up" brings it back.
public enum SleepWake {
    /// Unambiguous: these alone mean "go to sleep".
    static let strong: [[String]] = [
        ["go", "to", "sleep"], ["power", "down"], ["sleep", "now"], ["goodnight"],
        ["good", "night"], ["go", "quiet"], ["standby"], ["stand", "by"], ["so", "jao"], ["so", "ja"],
        ["band", "ho", "ja"], ["band", "ho", "jao"], ["sleep", "mode"],
    ]
    /// Ordinary phrases ("turn off the lights") that mean sleep only when said to the
    /// assistant: with its name or "you" in the same utterance.
    static let weak: [[String]] = [
        ["go", "off"], ["that's", "enough"], ["thats", "enough"], ["shut", "down"], ["turn", "off"], ["switch", "off"],
        ["log", "off"], ["rest", "now"],
    ]
    static let wakePhrases: [[String]] = [
        ["wake", "up"], ["come", "back"], ["are", "you", "there"], ["you", "there"], ["back", "online"],
        ["utho"], ["uth", "jao"],
    ]

    static func contains(_ phrase: [String], in words: [String]) -> Bool {
        guard phrase.count <= words.count else { return false }
        for start in 0...(words.count - phrase.count) where Array(words[start..<(start + phrase.count)]) == phrase {
            return true
        }
        return false
    }

    /// - Parameter names: extra names the assistant answers to, lower-cased.
    public static func isSleep(_ text: String, names: Set<String> = []) -> Bool {
        let words = Words.tokens(text)
        guard !words.isEmpty, words.count <= 10 else { return false }
        if strong.contains(where: { contains($0, in: words) }) { return true }
        let addressed = words.contains("you") || words.contains { VoiceCommands.wakeWords.union(names).contains($0) }
        return addressed && weak.contains(where: { contains($0, in: words) })
    }

    /// While asleep: is this the user calling the assistant back?
    public static func isWake(_ text: String, names: Set<String> = []) -> Bool {
        let words = Words.tokens(text)
        guard !words.isEmpty, words.count <= 8 else { return false }
        if words.contains(where: { VoiceCommands.wakeWords.union(names).contains($0) }) { return true }
        return wakePhrases.contains(where: { contains($0, in: words) })
    }
}
