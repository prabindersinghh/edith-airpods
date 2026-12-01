import EdithCore
import SwiftUI

struct RecallView: View {
    @EnvironmentObject var suit: Suit
    @State private var day = Date()
    @State private var query = ""
    @State private var question = ""
    @State private var confirmDelete = false
    /// Loaded only when the day, the search or today's memory changes, never on every redraw.
    @State private var entries: [RecallEntry] = []

    private func reload() {
        if query.trimmingCharacters(in: .whitespaces).isEmpty {
            entries = Array(suit.recall.entries(on: day).reversed())
        } else {
            entries = RecallSearch.find(query, in: suit.recall.recent(days: 90))
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Ask your memory") {
                    TextField("What did they say about the price?", text: $question, axis: .vertical)
                    Button {
                        suit.askEdith(question)
                    } label: {
                        Label(suit.thinking ? "Thinking..." : "Ask EDITH", systemImage: "sparkles")
                    }
                    .disabled(question.trimmingCharacters(in: .whitespaces).isEmpty || suit.thinking)
                    if !suit.lastAnswer.isEmpty {
                        Text(suit.lastAnswer).font(.callout)
                    }
                }

                Section {
                    if query.isEmpty {
                        DatePicker("Day", selection: $day, displayedComponents: .date)
                    }
                    if entries.isEmpty {
                        Text(query.isEmpty ? "Nothing recorded this day." : "No matches.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(entries.prefix(500)) { entry in
                        row(entry)
                    }
                } header: {
                    Text(query.isEmpty ? "Timeline" : "Search results")
                }
            }
            .searchable(text: $query, prompt: "Search everything you heard")
            .edithList()
            .navigationTitle("Total Recall")
            .onAppear { reload() }
            .onChange(of: day) { reload() }
            .onChange(of: query) { reload() }
            .onChange(of: suit.recall.today.count) {
                if query.isEmpty && Calendar.current.isDateInToday(day) { reload() }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: suit.recall.fileURL(for: day)) {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button(role: .destructive) {
                        confirmDelete = true
                    } label: {
                        Image(systemName: "trash")
                    }
                }
            }
            .confirmationDialog("Delete everything recorded on this day?", isPresented: $confirmDelete,
                                titleVisibility: .visible) {
                Button("Delete day", role: .destructive) {
                    suit.recall.delete(day: day)
                    reload()
                }
            }
        }
    }

    private func row(_ entry: RecallEntry) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: icon(entry.kind))
                    .foregroundStyle(entry.kind == .heard ? Color.secondary : Theme.accent)
                Text(entry.t.formatted(date: query.isEmpty ? .omitted : .abbreviated, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(entry.text).font(.callout).textSelection(.enabled)
        }
        .padding(.vertical, 2)
    }

    private func icon(_ kind: RecallEntry.Kind) -> String {
        switch kind {
        case .heard: return "waveform"
        case .bookmark: return "bookmark.fill"
        case .whisper: return "ear.badge.waveform"
        case .ask: return "questionmark.bubble.fill"
        }
    }
}
