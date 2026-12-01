import SwiftUI

struct BriefView: View {
    @EnvironmentObject var suit: Suit
    @EnvironmentObject var settings: AppSettings
    @ObservedObject var briefing: Briefing

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 24) {
                        Spacer()
                        Button { briefing.previous() } label: {
                            Image(systemName: "backward.fill").font(.title2)
                        }
                        Button {
                            if briefing.isPlaying {
                                briefing.pause()
                            } else {
                                briefing.play()
                            }
                        } label: {
                            Image(systemName: briefing.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                .font(.system(size: 54))
                        }
                        .disabled(briefing.sections.isEmpty)
                        Button { briefing.next() } label: {
                            Image(systemName: "forward.fill").font(.title2)
                        }
                        Spacer()
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.accent)
                    Text(briefing.status).font(.caption).foregroundStyle(.secondary)
                    if briefing.index < briefing.sections.count {
                        Text(briefing.sections[briefing.index]).font(.callout).lineLimit(8)
                    }
                    Text("Double nod while it plays to ask a question. Shake to pause.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("Player")
                }

                if !briefing.lastAnswer.isEmpty {
                    Section("Last answer") {
                        Text(briefing.lastAnswer).font(.callout)
                    }
                }

                Section {
                    Stepper("Length: \(settings.briefMinutes) min", value: $settings.briefMinutes, in: 2...30)
                    Button {
                        briefing.build()
                    } label: {
                        HStack {
                            Label("Build my briefing", systemImage: "wand.and.stars")
                            if briefing.isBuilding {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(briefing.isBuilding)
                } header: {
                    Text("Build")
                }

                Section {
                    TextEditor(text: $settings.briefSources)
                        .font(.caption.monospaced())
                        .frame(minHeight: 120)
                } header: {
                    Text("Sources")
                } footer: {
                    Text("One per line: RSS feeds, web pages, recall:today or recall:yesterday. Lines starting with # are skipped.")
                }

                Section {
                    TextEditor(text: $briefing.extraText)
                        .frame(minHeight: 90)
                } header: {
                    Text("Paste anything")
                } footer: {
                    Text("A paper abstract, an email thread, notes: it goes into the briefing too.")
                }
            }
            .edithList()
            .navigationTitle("Briefing")
        }
    }
}
