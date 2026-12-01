import Foundation

/// One line of the day's memory.
public struct RecallEntry: Codable, Identifiable, Equatable {
    public enum Kind: String, Codable {
        /// Speech the microphone heard.
        case heard
        /// A moment the user marked with a gesture or the button.
        case bookmark
        /// A whisper EDITH spoke.
        case whisper
        /// A question the user asked EDITH, and its answer.
        case ask
    }

    public var id: UUID
    public var t: Date
    public var kind: Kind
    public var text: String

    public init(id: UUID = UUID(), t: Date, kind: Kind, text: String) {
        self.id = id
        self.t = t
        self.kind = kind
        self.text = text
    }
}

public enum RecallSearch {
    static let stopwords: Set<String> = [
        "the", "a", "an", "and", "or", "of", "to", "in", "on", "for", "is", "was", "were",
        "it", "that", "this", "what", "did", "do", "does", "about", "me", "my", "i", "you",
        "he", "she", "they", "we", "say", "said", "tell", "when", "who", "how", "why",
        "with", "at", "be", "been", "have", "has", "had", "from", "by", "any", "there",
    ]

    public static func keywords(_ query: String) -> [String] {
        Words.tokens(query).filter { !stopwords.contains($0) && $0.count > 1 }
    }

    /// Entries whose text contains every query word as a substring, newest first.
    public static func find(_ query: String, in entries: [RecallEntry], limit: Int = 200) -> [RecallEntry] {
        let words = Words.tokens(query)
        guard !words.isEmpty else { return [] }
        let hits = entries.filter { entry in
            let text = entry.text.lowercased()
            return words.allSatisfy { text.contains($0) }
        }
        return Array(hits.sorted { $0.t > $1.t }.prefix(limit))
    }

    /// The memory most relevant to a question, with a little context around each hit,
    /// in time order. Used to answer "what did he say about the price on Tuesday?".
    public static func context(for question: String, in entries: [RecallEntry],
                               maxEntries: Int = 120, neighbours: Int = 2) -> [RecallEntry] {
        let sorted = entries.sorted { $0.t < $1.t }
        let keys = keywords(question)
        guard !keys.isEmpty else { return Array(sorted.suffix(maxEntries)) }

        var scored: [(index: Int, score: Int)] = []
        for (i, entry) in sorted.enumerated() {
            let text = entry.text.lowercased()
            let score = keys.reduce(0) { $0 + (text.contains($1) ? 1 : 0) }
            if score > 0 { scored.append((i, score)) }
        }
        // Best matches first; among equals, the most recent.
        scored.sort { $0.score != $1.score ? $0.score > $1.score : $0.index > $1.index }

        var chosen = Set<Int>()
        for hit in scored {
            if chosen.count >= maxEntries { break }
            let lo = max(0, hit.index - neighbours)
            let hi = min(sorted.count - 1, hit.index + neighbours)
            for j in lo...hi { chosen.insert(j) }
        }
        if chosen.isEmpty {
            return Array(sorted.suffix(maxEntries))
        }
        return chosen.sorted().prefix(maxEntries * 2).map { sorted[$0] }
    }

    /// Renders entries as compact lines for a prompt.
    public static func render(_ entries: [RecallEntry], calendar: Calendar = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "EEE d MMM HH:mm"
        return entries.map { e in
            let tag: String
            switch e.kind {
            case .heard: tag = ""
            case .bookmark: tag = "[BOOKMARK] "
            case .whisper: tag = "[EDITH whispered] "
            case .ask: tag = "[Asked EDITH] "
            }
            return "\(formatter.string(from: e.t))  \(tag)\(e.text)"
        }.joined(separator: "\n")
    }
}
