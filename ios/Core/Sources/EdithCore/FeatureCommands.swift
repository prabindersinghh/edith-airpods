import Foundation

/// Spoken requests for EDITH's sensor and companion features. These are matched by plain
/// rules before the action model runs, so they work the same with or without EDITH-Tiny.
public enum Feature: Equatable {
    case posture(on: Bool?)            // nil: "how's my posture?"
    case postureCalibrate              // "I'm sitting straight now"
    case soundAlerts(Bool)
    case translate(text: String, to: String)
    case translator(on: Bool, to: String)
    case heartRate
    case placeNote(String)
    case placeRecall
    case readResume
    case readPause
    case readExplain
    case readSummary
    case walkTo(String)
    case walkStop
    case look
    case laptopMouse(Bool)
    case laptop(String)
    /// "Tell Claude Code to add a login page": typed into the laptop's terminal, run after a nod.
    case code(agent: String, task: String)
    /// "Open YouTube": opens that app on the iPhone.
    case openApp(AppLinks.Target)
    /// "Open <something EDITH has no link for>": said so, instead of guessing another action.
    case openUnknown(String)
}

public enum FeatureCommands {
    public static let languages = ["english", "hindi", "punjabi", "urdu", "spanish", "french", "german",
                                   "arabic", "japanese", "chinese", "korean", "italian", "portuguese",
                                   "russian", "bengali", "tamil", "telugu", "marathi", "gujarati"]

    static let wake = ["hey edith", "ok edith", "okay edith", "edith", "hey jarvis", "jarvis"]

    /// Lower-case, no punctuation, wake word and politeness dropped.
    public static func clean(_ text: String) -> String {
        var s = text.lowercased()
        s = s.replacingOccurrences(of: "’", with: "'")
        s = String(s.map { $0.isLetter || $0.isNumber || $0 == " " || $0 == "'" || $0 == ":" ? $0 : " " })
        s = s.split(separator: " ").joined(separator: " ")
        for w in wake where s.hasPrefix(w + " ") { s = String(s.dropFirst(w.count + 1)); break }
        for p in ["please ", "can you ", "could you ", "would you "] where s.hasPrefix(p) {
            s = String(s.dropFirst(p.count))
        }
        if s.hasSuffix(" please") { s = String(s.dropLast(7)) }
        return s.trimmingCharacters(in: .whitespaces)
    }

    private static func after(_ s: String, _ prefixes: [String]) -> String? {
        for p in prefixes where s.hasPrefix(p) {
            let rest = s.dropFirst(p.count).trimmingCharacters(in: CharacterSet(charactersIn: " :"))
            return rest
        }
        return nil
    }

    private static func onOff(_ s: String) -> Bool? {
        let w = Set(s.split(separator: " ").map(String.init))
        if !w.isDisjoint(with: ["off", "stop", "disable", "pause", "end", "quit"]) { return false }
        if !w.isDisjoint(with: ["on", "start", "enable", "begin", "resume"]) { return true }
        return nil
    }

    public static func parse(_ text: String) -> Feature? {
        let s = clean(text)
        guard !s.isEmpty else { return nil }
        let words = Set(s.split(separator: " ").map(String.init))

        // Coding by voice, into the coding agent running in the laptop's terminal.
        for (agent, names) in [("Claude Code", ["claude code", "cloud code", "claude"]), ("Codex", ["codex"])] {
            for name in names {
                if let task = after(s, ["tell \(name) to ", "ask \(name) to ", "\(name) please ", "\(name) "]),
                   !task.isEmpty, name != "claude" || s.hasPrefix("tell claude to code ") {
                    let t = name == "claude" ? String(task.dropFirst("code ".count)) : task
                    if !t.isEmpty { return .code(agent: agent, task: t) }
                }
            }
        }
        if let task = after(s, ["in my terminal type ", "in the terminal type ", "code mode ", "terminal "]),
           !task.isEmpty {
            return .code(agent: "the terminal", task: task)
        }

        // Posture.
        if s.contains("sitting straight") || s.contains("sit straight now") || s.contains("this is upright")
            || s.contains("calibrate posture") || s.contains("set my posture") {
            return .postureCalibrate
        }
        if words.contains("posture") {
            if s.contains("how") || s.contains("what") { return .posture(on: nil) }
            return .posture(on: onOff(s) ?? true)
        }

        // Sound alerts.
        if s.contains("sound alert") || s.contains("listen for doorbell") || s.contains("listen for the doorbell")
            || s.contains("sound awareness") {
            return .soundAlerts(onOff(s) ?? true)
        }

        // Translation.
        if s.hasPrefix("translator") || s.hasPrefix("translation mode") || s.contains("translate everything")
            || s.contains("translate for me") || s.hasPrefix("stop translat") {
            let to = languages.first { words.contains($0) } ?? "english"
            if s.hasPrefix("stop") { return .translator(on: false, to: to) }
            return .translator(on: onOff(s) ?? true, to: to)
        }
        if let rest = after(s, ["translate ", "how do you say ", "how do i say ", "say in "]) {
            var target = "english"
            var phrase = rest
            for lang in languages {
                for joint in [" into \(lang)", " in \(lang)", " to \(lang)"] where phrase.hasSuffix(joint) {
                    target = lang
                    phrase = String(phrase.dropLast(joint.count))
                }
                for lead in ["to \(lang) ", "into \(lang) ", "in \(lang) ", "\(lang) "] where phrase.hasPrefix(lead) {
                    target = lang
                    phrase = String(phrase.dropFirst(lead.count))
                }
            }
            phrase = phrase.trimmingCharacters(in: .whitespaces)
            if !phrase.isEmpty { return .translate(text: phrase, to: target) }
        }

        // Heart rate.
        if s.contains("heart rate") || s.contains("my pulse") || s.contains("my bpm") || s.contains("heartbeat") {
            return .heartRate
        }

        // Place memories.
        if let note = after(s, ["remember this place", "remember here", "note here", "note this place",
                                "remember that i parked", "i parked"]) {
            let body = s.hasPrefix("i parked") || s.hasPrefix("remember that i parked") ? "Parked here. \(note)" : note
            return .placeNote(body.isEmpty ? "Saved spot" : body)
        }
        if s.contains("noted here") || s.contains("note here before") || s.contains("where did i park")
            || s.contains("remember about this place") || s.contains("notes for this place") {
            return .placeRecall
        }

        // Reading (learn while walking).
        if ["continue reading", "resume reading", "keep reading", "start reading", "read on"].contains(where: s.hasPrefix) {
            return .readResume
        }
        if ["pause reading", "stop reading", "hold reading"].contains(where: s.hasPrefix) { return .readPause }
        if s == "explain that" || s == "explain this" || s.hasPrefix("explain that part") || s.hasPrefix("what does that mean") {
            return .readExplain
        }
        if s.contains("summarize this paper") || s.contains("summarise this paper") || s.contains("summarize what i'm reading")
            || s.contains("summary of this document") {
            return .readSummary
        }

        // Walking directions.
        if s.hasPrefix("stop navigation") || s.hasPrefix("stop directions") || s.hasPrefix("cancel navigation") {
            return .walkStop
        }
        if let place = after(s, ["walk me to ", "walking directions to ", "guide me to ", "navigate to ",
                                 "take me to ", "directions to "]), !place.isEmpty {
            return .walkTo(place)
        }

        // Look through the camera.
        if ["what's in front of me", "what is in front of me", "read this sign", "read this", "look at this",
            "what am i looking at", "describe what you see"].contains(where: s.hasPrefix) || s == "look" {
            return .look
        }

        // Laptop.
        if s.contains("laptop mouse") || s.contains("head mouse") || s.contains("mouse mode") {
            return .laptopMouse(onOff(s) ?? true)
        }
        if let cmd = after(s, ["on my laptop ", "on the laptop ", "on laptop ", "on my computer ",
                               "on the computer "]), !cmd.isEmpty {
            return .laptop(cmd)
        }

        // "Open YouTube", "launch WhatsApp": an app on this iPhone.
        if let name = after(s, ["open up ", "open ", "launch ", "go to "]), !name.isEmpty {
            if let app = AppLinks.find(name) { return .openApp(app) }
            if (s.hasPrefix("open ") || s.hasPrefix("launch ")) && name.split(separator: " ").count <= 3 {
                return .openUnknown(name)
            }
        }
        return nil
    }
}
