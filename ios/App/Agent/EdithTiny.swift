import Foundation
import MLXLLM
import MLXLMCommon
import Tokenizers

/// EDITH-Tiny: our own 270M action model (fine-tuned Gemma 3 270M), running on the iPhone
/// with Apple's MLX. It turns what you said into one JSON action in a fraction of a second.
/// Apple Intelligence then does the talking.
///
/// The model folder (config.json, model.safetensors, tokenizer files) goes in
/// Files > On My iPhone > EDITH > EDITH-Tiny. No download, no server.
actor EdithTiny {
    static let shared = EdithTiny()

    struct Action {
        let tool: String
        let args: [String: Any]
        func string(_ key: String) -> String { (args[key] as? String) ?? "" }
        func int(_ key: String, _ fallback: Int) -> Int {
            (args[key] as? Int) ?? Int((args[key] as? String) ?? "") ?? fallback
        }
    }

    private var container: ModelContainer?
    private var loading: Task<ModelContainer, Error>?
    private(set) var lastLatency: TimeInterval = 0

    static let instruction = "EDITH action. Reply with one JSON action only."

    /// The model: a copy in Files > EDITH > EDITH-Tiny wins (easy to update), otherwise the
    /// one shipped inside the app.
    static var modelDirectory: URL? {
        let fm = FileManager.default
        let bundled = Bundle.main.resourceURL?.appendingPathComponent("EDITH-Tiny")
        guard let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first else { return nil }
        let preferred = docs.appendingPathComponent("EDITH-Tiny")
        if fm.fileExists(atPath: preferred.appendingPathComponent("config.json").path) { return preferred }
        let items = (try? fm.contentsOfDirectory(at: docs, includingPropertiesForKeys: nil)) ?? []
        if let found = items.first(where: {
            $0.lastPathComponent.lowercased().contains("edith-tiny")
                && fm.fileExists(atPath: $0.appendingPathComponent("config.json").path)
        }) { return found }
        if let b = bundled, fm.fileExists(atPath: b.appendingPathComponent("config.json").path) { return b }
        return nil
    }

    static var isInstalled: Bool { modelDirectory != nil }

    /// Loads the model once (about a second), then keeps it in memory.
    func load() async throws -> ModelContainer {
        if let c = container { return c }
        if let t = loading { return try await t.value }
        guard let dir = Self.modelDirectory else {
            throw NSError(domain: "EDITH-Tiny", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "EDITH-Tiny model not found in Files > EDITH"])
        }
        let task = Task { try await LLMModelFactory.shared.loadContainer(from: dir, using: TransformersLoader()) }
        loading = task
        do {
            let c = try await task.value
            container = c
            loading = nil
            return c
        } catch {
            loading = nil
            throw error
        }
    }

    func unload() {
        container = nil
    }

    /// One spoken request in, one action out (nil if the model's answer was not valid JSON).
    func act(_ utterance: String, guarded: Bool = true) async throws -> Action? {
        let c = try await load()
        let start = Date()
        let session = ChatSession(c, generateParameters: GenerateParameters(maxTokens: 96, temperature: 0))
        let reply = try await session.respond(to: "\(Self.instruction)\nUser: \(utterance)")
        lastLatency = Date().timeIntervalSince(start)
        guard let action = Self.parse(reply) else { return nil }
        return guarded ? Self.repair(action, said: utterance) : action
    }

    // MARK: The guard (same rules as ml/edith-tiny/repair.py)

    static let tools: [String: Set<String>] = [
        "web_search": ["query"], "calendar_read": ["day"], "calendar_add": ["title", "day", "time", "duration_min"],
        "reminder_add": ["title", "day", "time"], "gmail_search": ["query"], "email_draft": ["to", "subject", "body"],
        "drive_search": ["query"], "memory_search": ["query"], "music": ["action"], "call_assistant": ["who"],
        "whisper": [], "bookmark": [], "briefing": [], "sleep": [], "stop": [], "chat": [], "clarify": ["missing"],
    ]
    static let filler: Set<String> = ["edith", "edit", "eddie", "adit", "eadie", "hey", "okay", "um", "uh", "so", "yaar",
        "please", "can", "you", "could", "to", "the", "a", "an", "mail", "email", "e-mail", "ko", "ki", "karo", "that",
        "saying", "send", "write", "draft", "from", "did", "has", "check", "any", "me", "my", "is", "for"]
    static let relations: Set<String> = ["my", "the", "hr", "mom", "dad", "team", "client", "manager", "boss",
                                         "professor", "sir", "madam"]

    static func words(_ s: String) -> [String] {
        s.lowercased().components(separatedBy: CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789@._'-").inverted)
            .filter { !$0.isEmpty }
    }

    /// Similarity 0...1 (like Python's difflib ratio, via edit distance).
    static func similarity(_ a: String, _ b: String) -> Double {
        let x = Array(a), y = Array(b)
        if x.isEmpty || y.isEmpty { return 0 }
        var prev = Array(0...y.count)
        for i in 1...x.count {
            var cur = [i] + Array(repeating: 0, count: y.count)
            for j in 1...y.count {
                cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (x[i - 1] == y[j - 1] ? 0 : 1))
            }
            prev = cur
        }
        return 1 - Double(prev[y.count]) / Double(max(x.count, y.count))
    }

    /// A half-copied name ("ir") is snapped back to the word that was said ("kabir").
    static func snap(_ name: String, said: String) -> String {
        let n = name.trimmingCharacters(in: .whitespaces).lowercased()
        guard !n.isEmpty, !n.contains("@") else { return name }
        let spoken = words(said)
        if n.split(separator: " ").allSatisfy({ spoken.contains(String($0)) }) { return name }
        let candidates = spoken.filter { !filler.contains($0) && $0.count >= 2 }
        if let containing = candidates.filter({ $0.contains(n) }).max(by: { $0.count < $1.count }) { return containing }
        guard let best = candidates.max(by: { similarity(n, $0) < similarity(n, $1) }) else { return name }
        return similarity(n, best) >= 0.5 ? best : name
    }

    static func repair(_ action: Action, said: String) -> Action {
        var tool = action.tool
        var args = action.args
        if tools[tool] == nil {
            let parts = Set(tool.split(separator: "_").map(String.init))
            tool = tools.keys.sorted().first(where: { tool.contains($0) || $0.contains(tool) })
                ?? tools.keys.sorted().first(where: { parts.contains(String($0.split(separator: "_")[0])) })
                ?? "chat"
            let allowed = tools[tool] ?? []
            args = args.filter { allowed.contains($0.key) }
        }
        if tool == "email_draft", let to = args["to"] as? String,
           Set(words(to)).isDisjoint(with: relations) {
            args["to"] = snap(to, said: said)
        }
        if tool == "gmail_search", let q = args["query"] as? String, q.hasPrefix("from:") {
            let rest = q.dropFirst(5).split(separator: " ", maxSplits: 1).map(String.init)
            if let who = rest.first, !relations.contains(who) {
                args["query"] = "from:" + snap(who, said: said) + (rest.count > 1 ? " " + rest[1] : "")
            }
        }
        return Action(tool: tool, args: args)
    }

    static func parse(_ reply: String) -> Action? {
        var text = reply.trimmingCharacters(in: .whitespacesAndNewlines)
        if let end = text.range(of: "<end_of_turn>") { text = String(text[..<end.lowerBound]) }
        if let open = text.firstIndex(of: "{"), let close = text.lastIndex(of: "}") {
            text = String(text[open...close])
        }
        guard let data = text.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tool = json["tool"] as? String else { return nil }
        return Action(tool: tool, args: json["args"] as? [String: Any] ?? [:])
    }
}

// MARK: Tokenizer bridge (swift-transformers -> MLX), same as the package's own macro.

struct TokenizerBridge: MLXLMCommon.Tokenizer {
    private let upstream: any Tokenizers.Tokenizer

    init(_ upstream: any Tokenizers.Tokenizer) {
        self.upstream = upstream
    }

    func encode(text: String, addSpecialTokens: Bool) -> [Int] {
        upstream.encode(text: text, addSpecialTokens: addSpecialTokens)
    }

    func decode(tokenIds: [Int], skipSpecialTokens: Bool) -> String {
        upstream.decode(tokens: tokenIds, skipSpecialTokens: skipSpecialTokens)
    }

    func convertTokenToId(_ token: String) -> Int? {
        upstream.convertTokenToId(token)
    }

    func convertIdToToken(_ id: Int) -> String? {
        upstream.convertIdToToken(id)
    }

    var bosToken: String? { upstream.bosToken }
    var eosToken: String? { upstream.eosToken }
    var unknownToken: String? { upstream.unknownToken }

    func applyChatTemplate(messages: [[String: any Sendable]], tools: [[String: any Sendable]]?,
                           additionalContext: [String: any Sendable]?) throws -> [Int] {
        do {
            return try upstream.applyChatTemplate(messages: messages, tools: tools,
                                                  additionalContext: additionalContext)
        } catch Tokenizers.TokenizerError.missingChatTemplate {
            throw MLXLMCommon.TokenizerError.missingChatTemplate
        }
    }
}

struct TransformersLoader: MLXLMCommon.TokenizerLoader {
    func load(from directory: URL) async throws -> any MLXLMCommon.Tokenizer {
        let upstream = try await Tokenizers.AutoTokenizer.from(modelFolder: directory)
        return TokenizerBridge(upstream)
    }
}

// MARK: Turning the model's tokens into real dates (plain code, so it never invents a time)

enum TinyTime {
    /// "today", "tomorrow", "day_after", "friday" -> the start of that day.
    static func day(_ token: String, from now: Date = Date()) -> Date? {
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        switch token.lowercased() {
        case "", "today": return today
        case "tomorrow": return cal.date(byAdding: .day, value: 1, to: today)
        case "day_after": return cal.date(byAdding: .day, value: 2, to: today)
        default:
            let names = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
            guard let idx = names.firstIndex(of: token.lowercased()) else { return nil }
            let target = idx + 1
            let current = cal.component(.weekday, from: today)
            var delta = (target - current + 7) % 7
            if delta == 0 { delta = 7 }
            return cal.date(byAdding: .day, value: delta, to: today)
        }
    }

    /// "17:30" -> (17, 30)
    static func clock(_ token: String) -> (Int, Int)? {
        let parts = token.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2, (0...23).contains(parts[0]), (0...59).contains(parts[1]) else { return nil }
        return (parts[0], parts[1])
    }

    static func dayOffset(_ token: String) -> Int {
        guard let d = day(token) else { return 0 }
        return Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: Date()), to: d).day ?? 0
    }
}
