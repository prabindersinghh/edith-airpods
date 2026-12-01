import Foundation
import PDFKit
import SwiftUI
import UniformTypeIdentifiers

/// Learn While Walking: a PDF, text file or web article read aloud paragraph by paragraph.
/// "Pause reading", "continue reading", "explain that", "summarize this paper".
final class Reader: ObservableObject {
    @Published private(set) var title = ""
    @Published private(set) var index = 0
    @Published private(set) var isReading = false
    private(set) var chunks: [String] = []
    weak var suit: Suit?

    var hasDocument: Bool { !chunks.isEmpty }
    var current: String { chunks.indices.contains(index) ? chunks[index] : "" }
    var progress: Double { chunks.isEmpty ? 0 : Double(index) / Double(chunks.count) }

    private let positions = "readerPositions"

    func load(url: URL) throws {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        var text = ""
        if url.pathExtension.lowercased() == "pdf", let doc = PDFDocument(url: url) {
            text = (0..<doc.pageCount).compactMap { doc.page(at: $0)?.string }.joined(separator: "\n\n")
        } else {
            text = try String(contentsOf: url, encoding: .utf8)
        }
        set(title: url.deletingPathExtension().lastPathComponent, text: text)
    }

    func load(web: URL) async throws {
        let (data, _) = try await URLSession.shared.data(from: web)
        let html = String(decoding: data, as: UTF8.self)
        var t = html.replacingOccurrences(of: "(?s)<script.*?</script>|(?s)<style.*?</style>", with: " ", options: .regularExpression)
        t = t.replacingOccurrences(of: "</p>|<br ?/?>|</h[1-6]>|</li>", with: "\n\n", options: .regularExpression)
        t = t.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        for (a, b) in [("&amp;", "&"), ("&nbsp;", " "), ("&quot;", "\""), ("&#39;", "'"), ("&lt;", "<"), ("&gt;", ">")] {
            t = t.replacingOccurrences(of: a, with: b)
        }
        let name = web.host ?? "Article"
        await MainActor.run { self.set(title: name, text: t) }
    }

    private func set(title: String, text: String) {
        // Paragraphs of a comfortable listening length (about 2 to 5 sentences).
        let paras = text.components(separatedBy: "\n\n")
            .map { $0.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces) }
            .filter { $0.count > 40 }
        var out: [String] = []
        var buf = ""
        for p in paras {
            if buf.count + p.count < 700 { buf += (buf.isEmpty ? "" : " ") + p } else {
                if !buf.isEmpty { out.append(buf) }
                buf = p
            }
        }
        if !buf.isEmpty { out.append(buf) }
        self.title = title
        chunks = out
        let saved = (UserDefaults.standard.dictionary(forKey: positions) as? [String: Int])?[title] ?? 0
        index = min(saved, max(0, out.count - 1))
    }

    func resume() {
        guard hasDocument, let suit = suit else { return }
        isReading = true
        readNext(suit)
    }

    private func readNext(_ suit: Suit) {
        guard isReading, chunks.indices.contains(index) else {
            isReading = false
            if index >= chunks.count, !chunks.isEmpty { suit.say("That's the end of \(title).") }
            return
        }
        suit.say(chunks[index], interrupt: false) { [weak self] finished in
            guard let self = self, finished, self.isReading else { return }
            self.index += 1
            self.savePosition()
            self.readNext(suit)
        }
    }

    func pause() {
        isReading = false
        savePosition()
        suit?.audio.hush()
    }

    private func savePosition() {
        var d = (UserDefaults.standard.dictionary(forKey: positions) as? [String: Int]) ?? [:]
        d[title] = index
        UserDefaults.standard.set(d, forKey: positions)
    }

    /// The paragraph just read plus the one before, for "explain that".
    var recentText: String {
        let lo = max(0, index - 1)
        let hi = min(chunks.count - 1, index)
        guard lo <= hi else { return "" }
        return chunks[lo...hi].joined(separator: "\n\n")
    }

    /// A sample across the whole document for "summarize this paper".
    var digest: String {
        guard !chunks.isEmpty else { return "" }
        let step = max(1, chunks.count / 12)
        return stride(from: 0, to: chunks.count, by: step).map { chunks[$0] }.joined(separator: "\n\n")
    }
}

struct ReaderView: View {
    @EnvironmentObject var suit: Suit
    @ObservedObject var reader: Reader
    @State private var picking = false
    @State private var link = ""
    @State private var error = ""

    var body: some View {
        Form {
            Section {
                Button("Choose a PDF or text file") { picking = true }
                HStack {
                    TextField("Or paste an article link", text: $link)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                    Button("Load") {
                        guard let u = URL(string: link.trimmingCharacters(in: .whitespaces)) else { return }
                        Task {
                            do { try await reader.load(web: u) } catch { self.error = error.localizedDescription }
                        }
                    }
                }
            } footer: {
                Text("Then say \"continue reading\", \"pause reading\", \"explain that\" or \"summarize this paper\". EDITH remembers where you stopped.")
            }
            if reader.hasDocument {
                Section(reader.title) {
                    ProgressView(value: reader.progress)
                    Button(reader.isReading ? "Pause" : "Read aloud") {
                        reader.isReading ? reader.pause() : reader.resume()
                    }
                    Text(reader.current).font(.footnote).foregroundStyle(.secondary).lineLimit(6)
                }
            }
            if !error.isEmpty { Text(error).foregroundStyle(.red) }
        }
        .navigationTitle("Learn While Walking")
        .fileImporter(isPresented: $picking, allowedContentTypes: [.pdf, .plainText, .text]) { result in
            switch result {
            case .success(let url):
                do { try reader.load(url: url) } catch { self.error = error.localizedDescription }
            case .failure(let e): self.error = e.localizedDescription
            }
        }
        .onAppear { reader.suit = suit }
    }
}
