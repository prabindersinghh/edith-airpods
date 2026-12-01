import EdithCore
import Foundation

/// Total Recall: everything heard, whispered, bookmarked and asked, one JSON-lines file
/// per day under Documents/recall. Stays on the phone; visible in the Files app.
final class RecallStore: ObservableObject {
    @Published private(set) var today: [RecallEntry] = []

    let folder: URL
    private var todayKey: String
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private static let keyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        folder = docs.appendingPathComponent("recall", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        encoder.dateEncodingStrategy = .iso8601
        decoder.dateDecodingStrategy = .iso8601
        todayKey = Self.key(Date())
        today = load(day: Date())
    }

    static func key(_ date: Date) -> String { keyFormatter.string(from: date) }

    func fileURL(for day: Date) -> URL {
        folder.appendingPathComponent("\(Self.key(day)).jsonl")
    }

    @discardableResult
    func add(_ kind: RecallEntry.Kind, _ text: String, at t: Date = Date()) -> RecallEntry {
        let entry = RecallEntry(t: t, kind: kind, text: text)
        let key = Self.key(t)
        if key != todayKey {
            todayKey = key
            today = []
        }
        today.append(entry)
        if var line = try? encoder.encode(entry) {
            line.append(0x0A)
            let url = fileURL(for: t)
            if let handle = try? FileHandle(forWritingTo: url) {
                handle.seekToEndOfFile()
                handle.write(line)
                try? handle.close()
            } else {
                try? line.write(to: url)
            }
        }
        return entry
    }

    func load(day: Date) -> [RecallEntry] {
        guard let data = try? Data(contentsOf: fileURL(for: day)),
              let text = String(data: data, encoding: .utf8) else { return [] }
        return text.split(separator: "\n").compactMap { line in
            try? decoder.decode(RecallEntry.self, from: Data(line.utf8))
        }
    }

    /// Days with a memory file, newest first.
    func days() -> [Date] {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return files
            .filter { $0.hasSuffix(".jsonl") }
            .compactMap { Self.keyFormatter.date(from: String($0.dropLast(6))) }
            .sorted(by: >)
    }

    /// Everything from the last `count` days, oldest first.
    func recent(days count: Int) -> [RecallEntry] {
        let cutoff = Calendar.current.date(byAdding: .day, value: -count, to: Date()) ?? Date()
        return days().filter { $0 >= Calendar.current.startOfDay(for: cutoff) }
            .sorted()
            .flatMap { load(day: $0) }
    }

    func entries(on day: Date) -> [RecallEntry] {
        Self.key(day) == todayKey ? today : load(day: day)
    }

    func delete(day: Date) {
        try? FileManager.default.removeItem(at: fileURL(for: day))
        if Self.key(day) == todayKey { today = [] }
    }
}
