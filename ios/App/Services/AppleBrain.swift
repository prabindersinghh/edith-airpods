import EdithCore
import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Apple Intelligence's on-device model (iOS 26): free, offline, private, no API key.
/// Smaller than Claude, with a context of about 4,000 tokens, so prompts are kept short.
enum AppleBrain {
    static var isAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            if case .available = SystemLanguageModel.default.availability { return true }
        }
        #endif
        return false
    }

    /// Why the on-device model cannot be used, in plain words.
    static var status: String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available:
                return "Apple Intelligence ready"
            case .unavailable(let reason):
                switch reason {
                case .deviceNotEligible:
                    return "This iPhone does not support Apple Intelligence"
                case .appleIntelligenceNotEnabled:
                    return "Turn on Apple Intelligence: Settings > Apple Intelligence & Siri"
                case .modelNotReady:
                    return "Apple Intelligence is still downloading. Keep the phone on Wi-Fi and charging."
                @unknown default:
                    return "Apple Intelligence is not available right now"
                }
            }
        }
        #endif
        return "Needs iOS 26 with Apple Intelligence"
    }

    static let instructionLimit = 5_000
    static let promptLimit = 3_500

    static func respond(instructions: String, prompt: String) async throws -> String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            guard isAvailable else { throw Brain.Failure.appleUnavailable(status) }
            let session = LanguageModelSession(instructions: String(instructions.prefix(instructionLimit)))
            do {
                let response = try await session.respond(to: String(prompt.suffix(promptLimit)))
                return response.content
            } catch let error as LanguageModelSession.GenerationError {
                if case .guardrailViolation = error { throw Brain.Failure.appleDeclined }
                if case .refusal = error { throw Brain.Failure.appleDeclined }
                throw error
            }
        }
        #endif
        throw Brain.Failure.appleUnavailable(status)
    }

    /// Streams the answer. `onText` gets the whole reply so far, every time it grows, so the
    /// voice can start on the first sentence while the rest is still being written.
    static func stream(instructions: String, prompt: String, agentMemory: [RecallEntry]? = nil,
                       onText: @escaping (String) -> Void) async throws -> String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            guard isAvailable else { throw Brain.Failure.appleUnavailable(status) }
            var instr = String(instructions.prefix(instructionLimit))
            var text = String(prompt.suffix(promptLimit))
            // One retry with less context if the 4K window overflows.
            for attempt in 0..<2 {
                // With abilities: the model picks which tool to run (web, calendar, Gmail...).
                let session = agentMemory.map {
                    LanguageModelSession(tools: EdithTools.all(memory: $0), instructions: instr)
                } ?? LanguageModelSession(instructions: instr)
                var latest = ""
                do {
                    let options = GenerationOptions(temperature: 0.7, maximumResponseTokens: 350)
                    for try await snapshot in session.streamResponse(to: text, options: options) {
                        latest = snapshot.content
                        onText(latest)
                    }
                    return latest
                } catch let error as LanguageModelSession.GenerationError {
                    if case .exceededContextWindowSize = error, attempt == 0, latest.isEmpty {
                        instr = String(instr.prefix(1_500))
                        text = String(text.suffix(1_200))
                        continue
                    }
                    if case .guardrailViolation = error {
                        throw Brain.Failure.appleDeclined
                    }
                    if !latest.isEmpty { return latest }
                    throw error
                }
            }
        }
        #endif
        throw Brain.Failure.appleUnavailable(status)
    }

    /// Several turns flattened into one prompt; the model sees the latest message last.
    static func prompt(from turns: [Brain.Turn]) -> String {
        guard turns.count > 1, let last = turns.last else { return turns.last?.text ?? "" }
        let earlier = turns.dropLast().suffix(4).map { ($0.role == "user" ? "User: " : "You: ") + $0.text }
        return "Conversation so far:\n" + earlier.joined(separator: "\n")
            + "\n\nThe user now says: \(last.text)\nReply to that."
    }
}
