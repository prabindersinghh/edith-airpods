import Foundation

/// The AI on the other end of a hands-free voice line.
public enum Assistant: String, Codable, CaseIterable {
    case claude
    case chatgpt
    case llama

    public var label: String {
        switch self {
        case .claude: return "Claude"
        case .chatgpt: return "ChatGPT"
        case .llama: return "Meta AI"
        }
    }
}

public enum VoiceCommand: Equatable {
    /// "Connect me to Claude", "talk to ChatGPT", "switch to Claude".
    case connect(Assistant)
    /// "Disconnect", "hang up", "end the call".
    case disconnect
    /// "Hey EDITH, what did she say about the deadline?"
    case ask(String)
}

/// Spots spoken commands in a transcribed utterance.
///
/// Speech recognisers rarely spell "Claude" right ("cloud", "clod", "clawed") or keep
/// "ChatGPT" in one piece ("chat GPT", "chat g p t", "chat gbt"), so names are matched
/// loosely, and only right after a connect verb so ordinary talk about the weather in the
/// cloud does not dial anyone.
public enum VoiceCommands {
    static let claudeNames: Set<String> = ["claude", "cloud", "clod", "clawed", "claud", "clode", "klod", "clause"]
    static let gptNames: Set<String> = ["chatgpt", "gpt", "openai", "chatbot"]
    static let llamaNames: Set<String> = ["llama", "lama", "meta", "metaai"]
    static let connectVerbs: [[String]] = [
        ["connect", "me", "to"], ["connect", "me", "with"], ["connect", "to"], ["connect", "with"],
        ["talk", "to"], ["speak", "to"], ["switch", "to"], ["call"], ["open"], ["get", "me"],
    ]
    static let disconnectPhrases: [[String]] = [
        ["disconnect"], ["hang", "up"], ["end", "call"], ["end", "the", "call"],
        ["stop", "the", "call"], ["close", "the", "call"], ["end", "connection"],
    ]
    static let wakeWords: Set<String> = ["edith", "edit", "editha", "edit's", "edith's", "eddie", "edie", "eadie", "adith", "adit", "aditi", "idith", "edeth", "jarvis", "jarvis's"]

    /// Lower-cased words with "chat g p t" style splits glued back together.
    static func normalise(_ text: String) -> [String] {
        var words = Words.tokens(text)
        var out: [String] = []
        var i = 0
        while i < words.count {
            let w = words[i]
            if w == "chat" || w == "chad" {
                // chat + gpt / g p t / gbt / gpd
                var j = i + 1
                var tail = ""
                while j < words.count, tail.count < 3, words[j].count <= 3 {
                    tail += words[j]
                    j += 1
                    if ["gpt", "gbt", "gpd", "jpt", "jbt"].contains(tail) { break }
                }
                if ["gpt", "gbt", "gpd", "jpt", "jbt"].contains(tail) {
                    out.append("chatgpt")
                    i = j
                    continue
                }
            }
            if ["gbt", "gpd", "jpt"].contains(w) { words[i] = "gpt" }
            out.append(words[i])
            i += 1
        }
        return out
    }

    static func assistant(in words: ArraySlice<String>) -> Assistant? {
        for w in words.prefix(3) {
            if claudeNames.contains(w) { return .claude }
            if gptNames.contains(w) { return .chatgpt }
            if llamaNames.contains(w) { return .llama }
        }
        return nil
    }

    /// - Parameter extraWakeNames: the name the user gave the assistant, lower-cased.
    public static func parse(_ text: String, extraWakeNames: Set<String> = []) -> VoiceCommand? {
        let wake = wakeWords.union(extraWakeNames)
        let words = normalise(text)
        guard !words.isEmpty else { return nil }

        // Disconnect only in a short utterance: "hang up" inside a story is not a command.
        if words.count <= 6 {
            for phrase in disconnectPhrases where phrase.count <= words.count {
                for start in 0...(words.count - phrase.count)
                where Array(words[start..<(start + phrase.count)]) == phrase {
                    return .disconnect
                }
            }
        }

        // Connect: a verb, then the name within the next three words.
        for verb in connectVerbs where verb.count < words.count {
            for start in 0...(words.count - verb.count) where start <= 3 {
                guard Array(words[start..<(start + verb.count)]) == verb else { continue }
                let rest = words[(start + verb.count)...]
                if let a = assistant(in: rest) { return .connect(a) }
            }
        }

        // Wake word at the start: "EDITH, ..." or "hey EDITH ...".
        var i = 0
        if let first = words.first, ["hey", "hi", "ok", "okay", "yo"].contains(first) { i = 1 }
        if i < words.count, wake.contains(words[i]) {
            let question = words[(i + 1)...].joined(separator: " ")
            if !question.isEmpty { return .ask(question) }
        }
        return nil
    }
}
