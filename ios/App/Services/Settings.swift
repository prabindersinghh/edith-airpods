import Foundation
import Security

enum MicSource: String, CaseIterable, Identifiable {
    case airpods
    case iphone
    var id: String { rawValue }
    var label: String { self == .airpods ? "AirPods mic" : "iPhone mic" }
}

enum BrainChoice: String, CaseIterable, Identifiable {
    case auto, apple, claude
    var id: String { rawValue }
    var label: String {
        switch self {
        case .auto: return "Automatic"
        case .apple: return "Apple, on-device (free)"
        case .claude: return "Claude (API key)"
        }
    }
}

enum CopilotMode: String, CaseIterable, Identifiable {
    case general, meeting, negotiation, interview, learning, social
    var id: String { rawValue }
    var label: String { rawValue.capitalized }

    /// What a whisper should focus on in this kind of conversation.
    var guidance: String {
        switch self {
        case .general:
            return "Anything that makes the user sharper right now: a fact, a better question, a correction, a name."
        case .meeting:
            return "Keep the user on top of the meeting: decisions, owners, numbers, open questions, the next thing to say."
        case .negotiation:
            return "Help the user negotiate: anchors, concessions to ask for, weak points in the other side's claims, when to stay quiet."
        case .interview:
            return "Help the user answer: a crisp first line, a structure (situation, action, result), one concrete example."
        case .learning:
            return "Help the user learn from a lecture or talk: define jargon, connect ideas, suggest one sharp question."
        case .social:
            return "Help socially: a name, a follow-up question, common ground, a light reply. Never manipulative."
        }
    }
}

/// Everything the user can change, saved in UserDefaults. API keys live in the Keychain.
final class AppSettings: ObservableObject {
    private let d = UserDefaults.standard

    @Published var anthropicKey: String { didSet { Keychain.set(anthropicKey, for: "anthropic") } }
    @Published var openAIKey: String { didSet { Keychain.set(openAIKey, for: "openai") } }
    @Published var llamaKey: String { didSet { Keychain.set(llamaKey, for: "llama") } }
    @Published var llamaModel: String { didSet { d.set(llamaModel, forKey: "llamaModel") } }
    @Published var brain: BrainChoice { didSet { d.set(brain.rawValue, forKey: "brain") } }
    @Published var fastModel: String { didSet { d.set(fastModel, forKey: "fastModel") } }
    @Published var smartModel: String { didSet { d.set(smartModel, forKey: "smartModel") } }
    @Published var openAIModel: String { didSet { d.set(openAIModel, forKey: "openAIModel") } }
    @Published var localeID: String { didSet { d.set(localeID, forKey: "localeID") } }
    @Published var preferOnDevice: Bool { didSet { d.set(preferOnDevice, forKey: "preferOnDevice") } }
    @Published var micSource: MicSource { didSet { d.set(micSource.rawValue, forKey: "micSource") } }
    @Published var aboutMe: String { didSet { d.set(aboutMe, forKey: "aboutMe") } }

    @Published var copilotMode: CopilotMode { didSet { d.set(copilotMode.rawValue, forKey: "copilotMode") } }
    @Published var autoWhisper: Bool { didSet { d.set(autoWhisper, forKey: "autoWhisper") } }
    @Published var whisperRate: Double { didSet { d.set(whisperRate, forKey: "whisperRate") } }
    @Published var whisperVolume: Double { didSet { d.set(whisperVolume, forKey: "whisperVolume") } }

    @Published var coachOn: Bool { didSet { d.set(coachOn, forKey: "coachOn") } }
    @Published var maxWPM: Int { didSet { d.set(maxWPM, forKey: "maxWPM") } }
    @Published var fillerLimit: Int { didSet { d.set(fillerLimit, forKey: "fillerLimit") } }
    @Published var fillers: String { didSet { d.set(fillers, forKey: "fillers") } }
    @Published var coachSpeaks: Bool { didSet { d.set(coachSpeaks, forKey: "coachSpeaks") } }

    @Published var gesturesOn: Bool { didSet { d.set(gesturesOn, forKey: "gesturesOn") } }
    @Published var swapTilt: Bool { didSet { d.set(swapTilt, forKey: "swapTilt") } }
    @Published var gestureSensitivity: Double { didSet { d.set(gestureSensitivity, forKey: "gestureSensitivity") } }

    @Published var recordRecall: Bool { didSet { d.set(recordRecall, forKey: "recordRecall") } }

    @Published var assistantName: String { didSet { d.set(assistantName, forKey: "assistantName") } }
    @Published var callMe: String { didSet { d.set(callMe, forKey: "callMe") } }
    @Published var followUps: Bool { didSet { d.set(followUps, forKey: "followUps") } }
    @Published var greetOnStart: Bool { didSet { d.set(greetOnStart, forKey: "greetOnStart") } }
    @Published var voiceID: String { didSet { d.set(voiceID, forKey: "voiceID") } }

    @Published var googleClientID: String { didSet { d.set(googleClientID, forKey: "googleClientID") } }
    @Published var stemControl: Bool { didSet { d.set(stemControl, forKey: "stemControl") } }
    /// "Your call starts in 10 minutes" / "Leave now for ..." spoken in the ear.
    @Published var nudgesOn: Bool { didSet { d.set(nudgesOn, forKey: "nudgesOn") } }
    /// After a long conversation: a two-line summary and its action items, spoken.
    @Published var autopilotOn: Bool { didSet { d.set(autopilotOn, forKey: "autopilotOn") } }
    @Published var postureOn: Bool { didSet { d.set(postureOn, forKey: "postureOn") } }
    @Published var soundAlertsOn: Bool { didSet { d.set(soundAlertsOn, forKey: "soundAlertsOn") } }
    @Published var laptopHost: String { didSet { d.set(laptopHost, forKey: "laptopHost") } }
    @Published var laptopCode: String { didSet { d.set(laptopCode, forKey: "laptopCode") } }
    @Published var headMouseSensitivity: Double { didSet { d.set(headMouseSensitivity, forKey: "headMouseSensitivity") } }
    @Published var naturalVoiceOn: Bool { didSet { d.set(naturalVoiceOn, forKey: "naturalVoiceOn") } }
    @Published var naturalVoiceID: String { didSet { d.set(naturalVoiceID, forKey: "naturalVoiceID") } }
    @Published var useTiny: Bool { didSet { d.set(useTiny, forKey: "useTiny") } }
    @Published var briefMinutes: Int { didSet { d.set(briefMinutes, forKey: "briefMinutes") } }
    @Published var briefSources: String { didSet { d.set(briefSources, forKey: "briefSources") } }

    init() {
        anthropicKey = Keychain.get("anthropic") ?? ""
        openAIKey = Keychain.get("openai") ?? ""
        llamaKey = Keychain.get("llama") ?? ""
        llamaModel = d.string(forKey: "llamaModel") ?? "Llama-4-Maverick-17B-128E-Instruct-FP8"
        fastModel = d.string(forKey: "fastModel") ?? "claude-haiku-5-5"
        smartModel = d.string(forKey: "smartModel") ?? "claude-sonnet-5-5"
        openAIModel = d.string(forKey: "openAIModel") ?? "gpt-5-mini"
        brain = BrainChoice(rawValue: d.string(forKey: "brain") ?? "") ?? .auto
        localeID = d.string(forKey: "localeID") ?? "en-IN"
        preferOnDevice = d.object(forKey: "preferOnDevice") as? Bool ?? true
        micSource = MicSource(rawValue: d.string(forKey: "micSource") ?? "") ?? .airpods
        aboutMe = d.string(forKey: "aboutMe") ?? ""
        copilotMode = CopilotMode(rawValue: d.string(forKey: "copilotMode") ?? "") ?? .general
        autoWhisper = d.object(forKey: "autoWhisper") as? Bool ?? false
        whisperRate = d.object(forKey: "whisperRate") as? Double ?? 0.55
        whisperVolume = d.object(forKey: "whisperVolume") as? Double ?? 0.8
        coachOn = d.object(forKey: "coachOn") as? Bool ?? false
        maxWPM = d.object(forKey: "maxWPM") as? Int ?? 170
        fillerLimit = d.object(forKey: "fillerLimit") as? Int ?? 3
        fillers = d.string(forKey: "fillers")
            ?? "basically, actually, literally, you know, i mean, kind of, sort of, matlab, um, uh"
        coachSpeaks = d.object(forKey: "coachSpeaks") as? Bool ?? false
        gesturesOn = d.object(forKey: "gesturesOn") as? Bool ?? true
        swapTilt = d.object(forKey: "swapTilt") as? Bool ?? false
        gestureSensitivity = d.object(forKey: "gestureSensitivity") as? Double ?? 1.0
        recordRecall = d.object(forKey: "recordRecall") as? Bool ?? true
        assistantName = d.string(forKey: "assistantName") ?? "EDITH"
        callMe = d.string(forKey: "callMe") ?? ""
        followUps = d.object(forKey: "followUps") as? Bool ?? true
        greetOnStart = d.object(forKey: "greetOnStart") as? Bool ?? true
        voiceID = d.string(forKey: "voiceID") ?? ""
        googleClientID = d.string(forKey: "googleClientID") ?? ""
        stemControl = d.object(forKey: "stemControl") as? Bool ?? true
        nudgesOn = d.object(forKey: "nudgesOn") as? Bool ?? true
        autopilotOn = d.object(forKey: "autopilotOn") as? Bool ?? true
        postureOn = d.object(forKey: "postureOn") as? Bool ?? false
        soundAlertsOn = d.object(forKey: "soundAlertsOn") as? Bool ?? false
        laptopHost = d.string(forKey: "laptopHost") ?? ""
        laptopCode = d.string(forKey: "laptopCode") ?? ""
        headMouseSensitivity = d.object(forKey: "headMouseSensitivity") as? Double ?? 1.0
        naturalVoiceOn = d.object(forKey: "naturalVoiceOn") as? Bool ?? false
        naturalVoiceID = d.string(forKey: "naturalVoiceID") ?? "af_heart"
        useTiny = d.object(forKey: "useTiny") as? Bool ?? true
        briefMinutes = d.object(forKey: "briefMinutes") as? Int ?? 8
        briefSources = d.string(forKey: "briefSources") ?? """
            https://news.ycombinator.com/rss
            https://www.theverge.com/rss/index.xml
            recall:yesterday
            """
    }

    var hasAnthropicKey: Bool { !anthropicKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var hasOpenAIKey: Bool { !openAIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var hasLlamaKey: Bool { !llamaKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// EDITH thinks on the phone (Apple Intelligence) when chosen, or automatically when
    /// there is no Claude key.
    var usesAppleBrain: Bool {
        switch brain {
        case .apple: return true
        case .claude: return false
        case .auto: return !hasAnthropicKey
        }
    }

    /// Whether EDITH can talk back at all right now.
    var canThink: Bool { usesAppleBrain ? AppleBrain.isAvailable : hasAnthropicKey }

    /// Short prompts for the small on-device model, generous ones for Claude.
    var contextBudget: Int { usesAppleBrain ? 2_500 : 16_000 }

    /// The voice EDITH speaks with: Hindi for a Hindi recogniser, Indian English otherwise.
    var speechLanguage: String { localeID.hasPrefix("hi") ? "hi-IN" : "en-IN" }

    var name: String {
        let n = assistantName.trimmingCharacters(in: .whitespaces)
        return n.isEmpty ? "EDITH" : n
    }
}

/// Minimal Keychain wrapper: one secret string per account.
enum Keychain {
    private static let service = "com.prabindersingh.edith"

    static func set(_ value: String, for account: String) {
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(base as CFDictionary)
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let data = trimmed.data(using: .utf8) else { return }
        var add = base
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }

    static func get(_ account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var out: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess,
              let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

enum AppInfo {
    static var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
    }
    static var gitSHA: String {
        Bundle.main.infoDictionary?["EdithGitSHA"] as? String ?? "local"
    }
}
