import Foundation

/// Cuts streamed model text into speakable sentences, so the voice can start on the first
/// sentence while the rest is still arriving.
public struct SentenceChunker {
    /// Shorter pieces are held back and joined to the next one: "Yes." alone sounds clipped.
    public var minimumLength: Int
    private var buffer = ""

    public init(minimumLength: Int = 24) {
        self.minimumLength = minimumLength
    }

    /// Adds streamed text; returns the sentences it completed.
    public mutating func feed(_ text: String) -> [String] {
        buffer += text
        var out: [String] = []
        while let end = Self.boundary(in: buffer, from: minimumLength) {
            let sentence = String(buffer[..<end]).trimmingCharacters(in: .whitespacesAndNewlines)
            buffer = String(buffer[end...])
            if !sentence.isEmpty { out.append(sentence) }
        }
        return out
    }

    /// Whatever is left once the stream ends.
    public mutating func flush() -> String? {
        let rest = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
        buffer = ""
        return rest.isEmpty ? nil : rest
    }

    /// The index just after the first sentence end at or beyond `minimum` characters.
    /// A sentence ends at . ! ? or the Hindi danda followed by whitespace, or at a newline.
    static func boundary(in s: String, from minimum: Int) -> String.Index? {
        var i = s.startIndex
        var count = 0
        while i < s.endIndex {
            let c = s[i]
            let next = s.index(after: i)
            count += 1
            if c == "\n" && count >= minimum / 2 { return next }
            if ".!?।".contains(c), count >= minimum, next < s.endIndex, s[next].isWhitespace {
                // "e.g. " and "Dr. " are not ends.
                let before = s[s.startIndex..<i].split(separator: " ").last.map(String.init) ?? ""
                if !["e.g", "i.e", "Dr", "Mr", "Mrs", "Ms", "vs", "etc"].contains(before) {
                    return next
                }
            }
            i = next
        }
        return nil
    }
}

/// Phrases that close a conversation naturally: "thanks", "that's all", "never mind".
public enum Dismissal {
    static let phrases: [[String]] = [
        ["thanks"], ["thank", "you"], ["thank", "u"], ["that's", "all"], ["thats", "all"],
        ["that", "is", "all"], ["never", "mind"], ["nevermind"], ["got", "it"], ["okay", "bye"],
        ["bye"], ["shukriya"], ["dhanyavaad"], ["bas"], ["theek", "hai"], ["cool", "thanks"],
    ]

    /// True for a short utterance that is only thanks or a sign-off.
    public static func isDismissal(_ text: String) -> Bool {
        let words = Words.tokens(text)
        guard !words.isEmpty, words.count <= 5 else { return false }
        for phrase in phrases where phrase.count <= words.count {
            for start in 0...(words.count - phrase.count)
            where Array(words[start..<(start + phrase.count)]) == phrase {
                return true
            }
        }
        return false
    }
}
