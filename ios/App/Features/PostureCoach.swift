import Foundation

/// Watches head pitch from the AirPods and whispers when you have been slouching for a while.
/// Keeps seven days of upright / slouched minutes so "how's my posture?" has an answer.
final class PostureCoach {
    var enabled = false
    /// Degrees of forward drop that count as slouching.
    var threshold = 15.0
    /// Seconds of continuous slouching before a reminder.
    var patience = 45.0
    /// Minimum gap between reminders.
    var cooldown: TimeInterval = 8 * 60
    var onRemind: ((String) -> Void)?

    private var streak = 0.0
    private var lastRemind = Date.distantPast
    private let key = "postureDays"

    /// Called once a second with the current drop from upright.
    func second(_ deviation: Double?) {
        guard let dev = deviation else { return }
        let slouched = dev > threshold
        record(slouched: slouched)
        guard enabled else { streak = 0; return }
        streak = slouched ? streak + 1 : max(0, streak - 3)
        if streak >= patience, Date().timeIntervalSince(lastRemind) > cooldown {
            lastRemind = Date()
            streak = 0
            onRemind?(["Posture. Sit up tall.", "Chin back, shoulders down.", "You've been leaning forward. Straighten up."].randomElement()!)
        }
    }

    private static let day: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private var days: [String: [Double]] {
        get { (UserDefaults.standard.dictionary(forKey: key) as? [String: [Double]]) ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }

    private var pending: [Double] = [0, 0]
    private var pendingCount = 0

    private func record(slouched: Bool) {
        pending[slouched ? 1 : 0] += 1
        pendingCount += 1
        guard pendingCount >= 30 else { return }   // write every 30 s, not every second
        var d = days
        let today = Self.day.string(from: Date())
        var v = d[today] ?? [0, 0]
        v[0] += pending[0]; v[1] += pending[1]
        d[today] = v
        let cutoff = Self.day.string(from: Date().addingTimeInterval(-8 * 86_400))
        d = d.filter { $0.key >= cutoff }
        days = d
        pending = [0, 0]
        pendingCount = 0
    }

    /// "Today you sat upright 82% of 2 h 10 m. This week: 76%."
    func summary() -> String {
        let d = days
        let today = d[Self.day.string(from: Date())] ?? [0, 0]
        func pct(_ v: [Double]) -> Int { v[0] + v[1] > 0 ? Int((v[0] / (v[0] + v[1]) * 100).rounded()) : 0 }
        let week = d.values.reduce([0.0, 0.0]) { [$0[0] + $1[0], $0[1] + $1[1]] }
        let minutes = Int((today[0] + today[1]) / 60)
        guard minutes > 0 else {
            return "I don't have posture data for today yet. Keep your AirPods in with Superior Mode on and I'll track it."
        }
        let time = minutes >= 60 ? "\(minutes / 60) hours \(minutes % 60) minutes" : "\(minutes) minutes"
        return "Today you sat upright \(pct(today)) percent of \(time). Over the last week, \(pct(week)) percent."
    }
}
