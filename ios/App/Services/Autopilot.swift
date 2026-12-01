import CoreLocation
import EventKit
import EdithCore
import Foundation
import MapKit

/// Things EDITH does without being asked, while Superior Mode is on:
///
/// - Heads-up: "Your call with Rahul starts in 10 minutes." When the event has a place and
///   location is allowed, she works out the drive and says when to leave instead.
/// - Meeting autopilot: when a long conversation ends, a two-line recap and its to-dos,
///   with a nod to add them as reminders. Everything stays on the phone.
final class Autopilot {
    private unowned let suit: Suit
    private var timer: Timer?
    private let location = CLLocationManager()

    // Heads-up
    private var announced = Set<String>()
    private var travel: [String: TimeInterval] = [:]
    private var travelPending = Set<String>()

    // Meeting autopilot: one stretch of heard speech
    private var sessionStart: Date?
    private var lastHeard = Date.distantPast
    private var sessionLines: [String] = []
    private var sessionWords = 0
    private var summarising = false

    /// A conversation counts as a meeting after this long, this many lines and words.
    static let minMeeting: TimeInterval = 180
    static let minLines = 12
    static let minWords = 250
    /// Silence that ends it.
    static let endSilence: TimeInterval = 90

    init(suit: Suit) {
        self.suit = suit
    }

    func start() {
        stop()
        if suit.settings.nudgesOn, location.authorizationStatus == .notDetermined {
            location.requestWhenInUseAuthorization()
        }
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            self?.tick()
        }
        tick()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        sessionStart = nil
        sessionLines = []
        sessionWords = 0
    }

    private var canSpeak: Bool {
        suit.superior && !suit.asleep && !suit.thinking && suit.call == nil && !summarising
    }

    private func tick() {
        guard suit.superior else { return }
        if suit.settings.autopilotOn { checkMeetingEnded() }
        if suit.settings.nudgesOn { checkCalendar() }
    }

    // MARK: Heads-up and leave-now

    private func checkCalendar() {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return }
        let store = Abilities.store
        let now = Date()
        let predicate = store.predicateForEvents(withStart: now, end: now.addingTimeInterval(75 * 60), calendars: nil)
        for event in store.events(matching: predicate) where !event.isAllDay {
            guard let startDate = event.startDate, startDate > now else { continue }
            let key = (event.eventIdentifier ?? event.title ?? "") + "\(startDate.timeIntervalSince1970)"
            if announced.contains(key) { continue }
            let title = event.title ?? "Your next event"
            let minutes = Int((startDate.timeIntervalSince(now) / 60).rounded())
            let place = (event.location ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

            if !place.isEmpty, hasLocation {
                if let eta = travel[key] {
                    let leaveIn = startDate.timeIntervalSince(now) - eta - 5 * 60
                    if leaveIn <= 2 * 60, canSpeak {
                        announced.insert(key)
                        let drive = max(1, Int((eta / 60).rounded()))
                        suit.say(leaveIn <= 0
                                 ? "Leave now for \(title). It's about \(drive) minutes away."
                                 : "Leave in about \(max(1, Int((leaveIn / 60).rounded()))) minutes for \(title). It's \(drive) minutes away.",
                                 interrupt: false)
                    }
                    continue
                } else if !travelPending.contains(key) {
                    travelPending.insert(key)
                    Task { await self.estimateTravel(to: place, key: key) }
                    continue
                }
            }

            if minutes <= 10, minutes >= 1, canSpeak {
                announced.insert(key)
                suit.say("Heads up: \(title) starts in \(minutes) minute\(minutes == 1 ? "" : "s").", interrupt: false)
            }
        }
    }

    private var hasLocation: Bool {
        let s = location.authorizationStatus
        return s == .authorizedWhenInUse || s == .authorizedAlways
    }

    private func estimateTravel(to place: String, key: String) async {
        let seconds = await Self.travelTime(to: place, near: location.location)
        await MainActor.run {
            self.travel[key] = seconds
            self.travelPending.remove(key)
        }
    }

    /// Driving time in seconds, or 0 when the place or route can't be found.
    private static func travelTime(to place: String, near here: CLLocation?) async -> TimeInterval {
        let search = MKLocalSearch.Request()
        search.naturalLanguageQuery = place
        if let here = here {
            search.region = MKCoordinateRegion(center: here.coordinate, latitudinalMeters: 50_000, longitudinalMeters: 50_000)
        }
        guard let item = try? await MKLocalSearch(request: search).start().mapItems.first else { return 0 }
        let request = MKDirections.Request()
        request.source = MKMapItem.forCurrentLocation()
        request.destination = item
        request.transportType = .automobile
        return (try? await MKDirections(request: request).calculateETA())?.expectedTravelTime ?? 0
    }

    // MARK: Meeting autopilot

    /// Every line the microphone heard (not EDITH's own answers).
    func heard(_ text: String, at t: Date) {
        guard suit.settings.autopilotOn, suit.call == nil, !suit.inConversation else { return }
        if let start = sessionStart, t.timeIntervalSince(lastHeard) > Self.endSilence {
            finish(started: start)
        }
        if sessionStart == nil { sessionStart = t }
        lastHeard = t
        sessionLines.append(text)
        sessionWords += text.split(separator: " ").count
        if sessionLines.count > 400 { sessionLines.removeFirst(sessionLines.count - 400) }
    }

    private func checkMeetingEnded() {
        guard let start = sessionStart, Date().timeIntervalSince(lastHeard) > Self.endSilence else { return }
        finish(started: start)
    }

    private func finish(started: Date) {
        let lines = sessionLines, words = sessionWords, ended = lastHeard
        sessionStart = nil
        sessionLines = []
        sessionWords = 0
        guard ended.timeIntervalSince(started) >= Self.minMeeting, lines.count >= Self.minLines,
              words >= Self.minWords, AppleBrain.isAvailable, !summarising else { return }
        summarising = true
        let transcript = lines.joined(separator: "\n")
        Task { await self.recap(transcript, minutes: Int(ended.timeIntervalSince(started) / 60)) }
    }

    static let recapInstructions = """
    You write a recap of a conversation the user just had, from a rough speech transcript.
    Reply in exactly this format and nothing else:
    SUMMARY: one or two short sentences on what was discussed and decided.
    - a to-do the user agreed to, as a short imperative (at most 3 lines, none if there are none)
    """

    private func recap(_ transcript: String, minutes: Int) async {
        let reply = try? await AppleBrain.respond(instructions: Self.recapInstructions,
                                                  prompt: String(transcript.suffix(3_000)))
        await MainActor.run {
            self.summarising = false
            if let reply = reply { self.deliver(reply, minutes: minutes) }
        }
    }

    private func deliver(_ reply: String, minutes: Int) {
        let (summary, todos) = Self.parseRecap(reply)
        guard !summary.isEmpty else { return }
        _ = suit.recall.add(.bookmark, "Recap (\(minutes) min): \(summary)" +
                            (todos.isEmpty ? "" : "\nTo-dos: " + todos.joined(separator: "; ")))
        guard suit.superior, !suit.asleep, suit.call == nil else { return }
        if todos.isEmpty {
            suit.say("Quick recap. \(summary)", interrupt: false)
            return
        }
        let list = todos.joined(separator: ". ")
        suit.say("Quick recap. \(summary)", interrupt: false) { [weak self] _ in
            guard let self = self else { return }
            self.suit.askToConfirm("I caught \(todos.count) to-do\(todos.count == 1 ? "" : "s"): \(list). Add them as reminders?") {
                Task {
                    for todo in todos {
                        _ = await Abilities.addReminder(title: todo, dayOffset: -1, hour: -1)
                    }
                    await MainActor.run { self.suit.say("Added to your reminders.") }
                }
            }
        }
    }

    static func parseRecap(_ reply: String) -> (String, [String]) {
        var summary = "", todos: [String] = []
        for raw in reply.split(separator: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.uppercased().hasPrefix("SUMMARY:") {
                summary = line.dropFirst(8).trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("- ") || line.hasPrefix("* ") || line.hasPrefix("• ") {
                let t = line.dropFirst(2).trimmingCharacters(in: .whitespaces)
                if !t.isEmpty, !t.lowercased().hasPrefix("none"), todos.count < 3 { todos.append(t) }
            } else if summary.isEmpty, !line.isEmpty {
                summary = line
            }
        }
        return (summary, todos)
    }
}
