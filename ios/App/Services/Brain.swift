import EdithCore
import Foundation

/// Claude and ChatGPT, called straight from the phone with the user's own API keys.
/// No server in between: the laptop can be off.
enum Brain {
    enum Failure: LocalizedError {
        case noKey(Assistant)
        case http(Int, String)
        case empty
        case appleUnavailable(String)
        case appleDeclined

        var errorDescription: String? {
            switch self {
            case .appleDeclined:
                return "Apple's on-device model declined that one."
            case .appleUnavailable(let why):
                return why
            case .noKey(let a):
                switch a {
                case .claude: return "Add your Anthropic API key in Settings."
                case .chatgpt: return "Add your OpenAI API key in Settings."
                case .llama: return "Add your Meta Llama API key in Settings."
                }
            case .http(let code, let body):
                return "API error \(code): \(String(body.prefix(240)))"
            case .empty:
                return "The model returned nothing."
            }
        }
    }

    struct Turn {
        var role: String   // "user" or "assistant"
        var text: String
    }

    // MARK: Requests

    private static func request(_ who: Assistant, system: String, turns: [Turn], model: String,
                                maxTokens: Int, settings: AppSettings, stream: Bool,
                                timeout: TimeInterval) throws -> URLRequest {
        switch who {
        case .claude:
            let key = settings.anthropicKey.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !key.isEmpty else { throw Failure.noKey(.claude) }
            var r = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
            r.httpMethod = "POST"
            r.timeoutInterval = timeout
            r.setValue(key, forHTTPHeaderField: "x-api-key")
            r.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
            r.setValue("application/json", forHTTPHeaderField: "content-type")
            let body: [String: Any] = [
                "model": model,
                "max_tokens": maxTokens,
                "system": system,
                "stream": stream,
                "messages": turns.map { ["role": $0.role, "content": $0.text] },
            ]
            r.httpBody = try JSONSerialization.data(withJSONObject: body)
            return r
        case .chatgpt, .llama:
            // Meta's Llama API speaks the same OpenAI chat-completions format.
            let isLlama = who == .llama
            let key = (isLlama ? settings.llamaKey : settings.openAIKey)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !key.isEmpty else { throw Failure.noKey(who) }
            let endpoint = isLlama ? "https://api.llama.com/compat/v1/chat/completions"
                                   : "https://api.openai.com/v1/chat/completions"
            var r = URLRequest(url: URL(string: endpoint)!)
            r.httpMethod = "POST"
            r.timeoutInterval = timeout
            r.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
            r.setValue("application/json", forHTTPHeaderField: "content-type")
            var messages: [[String: String]] = [["role": "system", "content": system]]
            messages += turns.map { ["role": $0.role, "content": $0.text] }
            var body: [String: Any] = [
                "model": isLlama ? settings.llamaModel : settings.openAIModel,
                "messages": messages,
                "stream": stream,
            ]
            body[isLlama ? "max_tokens" : "max_completion_tokens"] = max(maxTokens, 400)
            r.httpBody = try JSONSerialization.data(withJSONObject: body)
            return r
        }
    }

    // MARK: Vision

    /// One photo and a question to Claude ("what's in front of me?").
    static func describeImage(_ jpeg: Data, prompt: String, settings: AppSettings) async throws -> String {
        let key = settings.anthropicKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw Failure.noKey(.claude) }
        var r = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        r.httpMethod = "POST"
        r.timeoutInterval = 40
        r.setValue(key, forHTTPHeaderField: "x-api-key")
        r.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        r.setValue("application/json", forHTTPHeaderField: "content-type")
        let body: [String: Any] = [
            "model": settings.fastModel,
            "max_tokens": 300,
            "messages": [["role": "user", "content": [
                ["type": "image", "source": ["type": "base64", "media_type": "image/jpeg", "data": jpeg.base64EncodedString()]],
                ["type": "text", "text": prompt],
            ]]],
        ]
        r.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: r)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { throw Failure.http(code, String(decoding: data, as: UTF8.self)) }
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let text = ((json?["content"] as? [[String: Any]]) ?? []).compactMap { $0["text"] as? String }.joined()
        guard !text.isEmpty else { throw Failure.empty }
        return text
    }

    // MARK: One-shot

    /// One question, one answer, from Claude.
    static func ask(system: String, user: String, model: String, maxTokens: Int,
                    settings: AppSettings, timeout: TimeInterval = 30) async throws -> String {
        try await chat(.claude, system: system, turns: [Turn(role: "user", text: user)],
                       model: model, maxTokens: maxTokens, settings: settings, timeout: timeout)
    }

    static func chat(_ who: Assistant, system: String, turns: [Turn], model: String,
                     maxTokens: Int, settings: AppSettings, timeout: TimeInterval = 40) async throws -> String {
        if who == .claude && settings.usesAppleBrain {
            let text = try await AppleBrain.respond(instructions: system, prompt: AppleBrain.prompt(from: turns))
            let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty else { throw Failure.empty }
            return clean
        }
        let r = try request(who, system: system, turns: turns, model: model, maxTokens: maxTokens,
                            settings: settings, stream: false, timeout: timeout)
        let (data, response) = try await URLSession.shared.data(for: r)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { throw Failure.http(code, String(data: data, encoding: .utf8) ?? "") }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw Failure.empty }
        let text: String
        switch who {
        case .claude:
            let content = json["content"] as? [[String: Any]] ?? []
            text = content.filter { ($0["type"] as? String) == "text" }
                .compactMap { $0["text"] as? String }
                .joined(separator: "\n")
        case .chatgpt, .llama:
            let choices = json["choices"] as? [[String: Any]] ?? []
            text = (choices.first?["message"] as? [String: Any])?["content"] as? String ?? ""
        }
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { throw Failure.empty }
        return clean
    }

    // MARK: Streaming

    /// Streams a reply and hands each finished sentence to `onSentence` as soon as it exists,
    /// so the voice starts while the model is still writing. Returns the full text.
    static func stream(_ who: Assistant, system: String, turns: [Turn], model: String, maxTokens: Int,
                       settings: AppSettings, timeout: TimeInterval = 40, agentMemory: [RecallEntry]? = nil,
                       onSentence: @escaping (String) -> Void) async throws -> String {
        // On-device: streamed too, so she starts talking after the first sentence.
        if who == .claude && settings.usesAppleBrain {
            var chunker = SentenceChunker()
            var sent = 0
            let full = try await AppleBrain.stream(instructions: system,
                                                   prompt: AppleBrain.prompt(from: turns),
                                                   agentMemory: agentMemory) { soFar in
                // Snapshots are cumulative: pass on only the new characters.
                guard soFar.count > sent else { return }
                let delta = String(soFar.dropFirst(sent))
                sent = soFar.count
                for sentence in chunker.feed(delta) {
                    let s = spoken(sentence)
                    if !s.isEmpty { onSentence(s) }
                }
            }
            if let rest = chunker.flush() {
                let s = spoken(rest)
                if !s.isEmpty { onSentence(s) }
            }
            let clean = full.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty else { throw Failure.empty }
            return clean
        }
        let r = try request(who, system: system, turns: turns, model: model, maxTokens: maxTokens,
                            settings: settings, stream: true, timeout: timeout)
        let (bytes, response) = try await URLSession.shared.bytes(for: r)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else {
            var body = ""
            for try await line in bytes.lines {
                body += line
                if body.count > 2000 { break }
            }
            throw Failure.http(code, body)
        }

        var chunker = SentenceChunker()
        var full = ""
        for try await line in bytes.lines {
            guard line.hasPrefix("data:") else { continue }
            let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
            if payload == "[DONE]" { break }
            guard let data = payload.data(using: .utf8),
                  let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { continue }

            var piece = ""
            switch who {
            case .claude:
                let type = json["type"] as? String ?? ""
                if type == "error" { throw Failure.http(0, payload) }
                if type == "content_block_delta", let delta = json["delta"] as? [String: Any] {
                    piece = delta["text"] as? String ?? ""
                }
            case .chatgpt, .llama:
                let choices = json["choices"] as? [[String: Any]] ?? []
                piece = (choices.first?["delta"] as? [String: Any])?["content"] as? String ?? ""
            }
            guard !piece.isEmpty else { continue }
            full += piece
            for sentence in chunker.feed(piece) {
                let s = spoken(sentence)
                if !s.isEmpty { onSentence(s) }
            }
        }
        if let rest = chunker.flush() {
            let s = spoken(rest)
            if !s.isEmpty { onSentence(s) }
        }
        let clean = full.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { throw Failure.empty }
        return clean
    }

    /// Text meant for the ear: no markdown symbols, no bullet characters.
    static func spoken(_ text: String) -> String {
        text.replacingOccurrences(of: "[*#_`>]", with: "", options: .regularExpression)
            .replacingOccurrences(of: "(?m)^\\s*[-•]\\s*", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
