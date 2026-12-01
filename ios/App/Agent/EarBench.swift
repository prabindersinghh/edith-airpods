import Foundation
import SwiftUI

/// EarBench on the iPhone: the same 156 hand-written commands as the Colab benchmark, run on
/// this phone, so accuracy and latency are measured on the hardware people actually use.
/// Scoring mirrors ml/edith-tiny/earbench/score.py exactly.
enum EarBench {
    struct Item {
        let text, lang, noise, tool: String
        let args: [String: Any]
    }

    struct Result: Identifiable {
        let id = UUID()
        let engine: String
        let n: Int
        let success, tool, valid: Double
        let english, hinglish, noisy: Double
        let medianMs, p90Ms: Int
        let misses: [String]
    }

    static let items: [Item] = EarBenchData.items.map { utt, lang, noise, tool, json in
        let args = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any] ?? [:]
        return Item(text: utt, lang: lang, noise: noise, tool: tool, args: args)
    }

    // MARK: scoring

    static let structured: Set<String> = ["day", "time", "duration_min", "action", "who", "missing", "to"]
    static let freeText: Set<String> = ["query", "title", "subject", "body"]
    static let stop: Set<String> = ["the", "a", "an", "to", "my", "me", "for", "of", "in", "on", "at", "is", "and",
                                    "hai", "ka", "ki", "ke", "ko", "se", "please"]

    static func words(_ s: String) -> [String] {
        let toks = s.lowercased().components(separatedBy: CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789:@.").inverted)
            .filter { !$0.isEmpty }
        let keep = toks.filter { !stop.contains($0) }
        return keep.isEmpty ? toks : keep
    }

    static func f1(_ pred: String, _ gold: String) -> Double {
        let p = words(pred), g = words(gold)
        if p.isEmpty && g.isEmpty { return 1 }
        if p.isEmpty || g.isEmpty { return 0 }
        var pool = g, common = 0
        for t in p { if let i = pool.firstIndex(of: t) { pool.remove(at: i); common += 1 } }
        if common == 0 { return 0 }
        let prec = Double(common) / Double(p.count), rec = Double(common) / Double(g.count)
        return 2 * prec * rec / (prec + rec)
    }

    static func text(_ v: Any?) -> String {
        guard let v = v else { return "" }
        if let s = v as? String { return s.trimmingCharacters(in: .whitespaces).lowercased() }
        return "\(v)".lowercased()
    }

    /// (valid, tool, success)
    static func judge(_ pred: EdithTiny.Action?, _ item: Item) -> (Bool, Bool, Bool) {
        guard let pred = pred else { return (false, false, false) }
        guard pred.tool == item.tool else { return (true, false, false) }
        for (k, v) in item.args where structured.contains(k) {
            if text(pred.args[k]) != text(v) { return (true, true, false) }
        }
        for (k, v) in item.args where freeText.contains(k) {
            if f1(text(pred.args[k]), text(v)) < 0.5 { return (true, true, false) }
        }
        return (true, true, true)
    }

    // MARK: engines

    /// Apple's on-device model has never seen our action format, so it gets the contract and
    /// a few examples in its instructions: the fair way to compare a general model.
    static let appleInstructions = """
    You convert one spoken request into exactly one JSON action and nothing else.
    Format: {"tool":"NAME","args":{...}}
    Tools and args:
    web_search {query}; calendar_read {day: today|tomorrow|day_after|week};
    calendar_add {title, day: today|tomorrow|day_after|monday..sunday, time: HH:MM 24h, duration_min: int, default 30};
    reminder_add {title, day: "" or as above, time: "" or HH:MM}; gmail_search {query: gmail syntax like is:unread or from:name};
    email_draft {to, subject, body}; drive_search {query}; memory_search {query}; music {action: play|pause|next|previous};
    call_assistant {who: claude|chatgpt|meta}; whisper {}; bookmark {}; briefing {}; sleep {}; stop {};
    chat {} when nothing needs doing; clarify {missing: time|recipient|title|query} when a needed detail is missing.
    Requests may be Hinglish and may contain speech-recognition mistakes. Ignore wake words like "edith".
    Examples:
    remind me to buy milk tomorrow at 7 pm -> {"tool":"reminder_add","args":{"title":"buy milk","day":"tomorrow","time":"19:00"}}
    kal ka schedule batao -> {"tool":"calendar_read","args":{"day":"tomorrow"}}
    any new emails -> {"tool":"gmail_search","args":{"query":"is:unread"}}
    tell me a joke -> {"tool":"chat","args":{}}
    """

    static func runTiny(_ text: String) async -> (EdithTiny.Action?, TimeInterval) {
        let start = Date()
        let a = try? await EdithTiny.shared.act(text)
        return (a ?? nil, Date().timeIntervalSince(start))
    }

    static func runTinyRaw(_ text: String) async -> (EdithTiny.Action?, TimeInterval) {
        let start = Date()
        let a = try? await EdithTiny.shared.act(text, guarded: false)
        return (a ?? nil, Date().timeIntervalSince(start))
    }

    static func runApple(_ text: String) async -> (EdithTiny.Action?, TimeInterval) {
        let start = Date()
        let reply = try? await AppleBrain.respond(instructions: appleInstructions, prompt: text)
        return (reply.flatMap { EdithTiny.parse($0) }, Date().timeIntervalSince(start))
    }

    static func run(engine: String, progress: @escaping (Int) -> Void,
                    _ call: (String) async -> (EdithTiny.Action?, TimeInterval)) async -> Result {
        var valid = 0, tool = 0, ok = 0
        var byLang: [String: (Int, Int)] = [:], byNoise: [String: (Int, Int)] = [:]
        var lat: [TimeInterval] = [], misses: [String] = []
        _ = await call("warm up")
        for (i, item) in items.enumerated() {
            let (pred, dt) = await call(item.text)
            lat.append(dt)
            let (v, t, s) = judge(pred, item)
            valid += v ? 1 : 0; tool += t ? 1 : 0; ok += s ? 1 : 0
            byLang[item.lang, default: (0, 0)].0 += s ? 1 : 0; byLang[item.lang, default: (0, 0)].1 += 1
            byNoise[item.noise, default: (0, 0)].0 += s ? 1 : 0; byNoise[item.noise, default: (0, 0)].1 += 1
            if !s { misses.append("\(item.text) -> \(pred.map { "\($0.tool) \($0.args)" } ?? "invalid")") }
            progress(i + 1)
        }
        func pct(_ x: Int, _ n: Int) -> Double { n == 0 ? 0 : (1000 * Double(x) / Double(n)).rounded() / 10 }
        lat.sort()
        let n = items.count
        return Result(engine: engine, n: n, success: pct(ok, n), tool: pct(tool, n), valid: pct(valid, n),
                      english: pct(byLang["en"]?.0 ?? 0, byLang["en"]?.1 ?? 0),
                      hinglish: pct(byLang["hi"]?.0 ?? 0, byLang["hi"]?.1 ?? 0),
                      noisy: pct(byNoise["asr"]?.0 ?? 0, byNoise["asr"]?.1 ?? 0),
                      medianMs: Int(1000 * lat[lat.count / 2]), p90Ms: Int(1000 * lat[Int(0.9 * Double(lat.count - 1))]),
                      misses: misses)
    }
}

struct EarBenchView: View {
    @State private var results: [EarBench.Result] = []
    @State private var running = ""
    @State private var done = 0

    var body: some View {
        List {
            Section {
                Button {
                    Task { await go(.system) }
                } label: { Label("Run EDITH (model + guard)", systemImage: "bolt.shield.fill") }
                    .disabled(!running.isEmpty || !EdithTiny.isInstalled)
                Button {
                    Task { await go(.model) }
                } label: { Label("Run EDITH-Tiny model only", systemImage: "bolt.fill") }
                    .disabled(!running.isEmpty || !EdithTiny.isInstalled)
                Button {
                    Task { await go(.apple) }
                } label: { Label("Run Apple on-device model", systemImage: "apple.logo") }
                    .disabled(!running.isEmpty || !AppleBrain.isAvailable)
                if !running.isEmpty {
                    ProgressView(value: Double(done), total: Double(EarBench.items.count)) {
                        Text("\(running): \(done) / \(EarBench.items.count)")
                    }
                }
            } footer: {
                Text("\(EarBench.items.count) hand-written commands in English and Hinglish, half with speech-recognition mistakes. Success means the action would have been carried out correctly. Keep the screen on while it runs.")
            }
            ForEach(results) { r in
                Section(r.engine) {
                    row("Success", "\(r.success)%")
                    row("Right action", "\(r.tool)%")
                    row("Valid JSON", "\(r.valid)%")
                    row("English / Hinglish", "\(r.english)% / \(r.hinglish)%")
                    row("Noisy speech", "\(r.noisy)%")
                    row("Latency median / p90", "\(r.medianMs) / \(r.p90Ms) ms")
                    if !r.misses.isEmpty {
                        DisclosureGroup("Misses (\(r.misses.count))") {
                            ForEach(r.misses, id: \.self) { Text($0).font(.caption2).textSelection(.enabled) }
                        }
                    }
                    ShareLink(item: summary(r)) { Label("Share result", systemImage: "square.and.arrow.up") }
                }
            }
        }
        .navigationTitle("EarBench")
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack { Text(k); Spacer(); Text(v).monospacedDigit().foregroundStyle(.secondary) }
    }

    private func summary(_ r: EarBench.Result) -> String {
        "EarBench on iPhone — \(r.engine): success \(r.success)%, right action \(r.tool)%, valid \(r.valid)%, English \(r.english)%, Hinglish \(r.hinglish)%, noisy \(r.noisy)%, latency median \(r.medianMs) ms, p90 \(r.p90Ms) ms (n=\(r.n))"
    }

    enum Engine { case system, model, apple }

    @MainActor
    private func go(_ engine: Engine) async {
        let name = engine == .system ? "EDITH (EDITH-Tiny + guard)"
            : engine == .model ? "EDITH-Tiny model only" : "Apple on-device model (prompted)"
        running = name; done = 0
        UIApplication.shared.isIdleTimerDisabled = true
        let call: (String) async -> (EdithTiny.Action?, TimeInterval) =
            engine == .system ? EarBench.runTiny : engine == .model ? EarBench.runTinyRaw : EarBench.runApple
        let r = await EarBench.run(engine: name, progress: { n in Task { @MainActor in done = n } }, call)
        UIApplication.shared.isIdleTimerDisabled = false
        results.insert(r, at: 0)
        running = ""
    }
}
