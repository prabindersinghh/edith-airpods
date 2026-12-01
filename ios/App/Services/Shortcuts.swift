import AppIntents
import Foundation

// Siri phrases that reach EDITH. Apple does not let apps take over the AirPods
// press-and-hold, but it can be set to Siri: hold the stem, say "EDITH on".

struct WakeEdithIntent: AppIntent {
    static var title: LocalizedStringResource = "Wake EDITH"
    static var description = IntentDescription("Wakes EDITH so you can talk to her through your AirPods.")
    static var openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let suit = Suit.shared else {
            return .result(dialog: "Open EDITH once, then try again.")
        }
        if suit.wakeFromShortcut() {
            return .result(dialog: "On it.")
        }
        return .result(dialog: "Open EDITH and turn on Superior Mode first.")
    }
}

struct SleepEdithIntent: AppIntent {
    static var title: LocalizedStringResource = "Put EDITH to sleep"
    static var description = IntentDescription("EDITH stops listening for you until you wake her.")
    static var openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        Suit.shared?.goToSleep(announce: false)
        return .result(dialog: "EDITH is sleeping.")
    }
}

/// "Ask EDITH" from Siri, Shortcuts or the Action button: the request runs exactly as if it
/// had been spoken to her (search, calendar, reminders, email, music...).
struct AskEdithIntent: AppIntent {
    static var title: LocalizedStringResource = "Ask EDITH"
    static var description = IntentDescription("Sends a request to EDITH. She acts on it and answers in your AirPods.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Request", requestValueDialog: "What should EDITH do?")
    var request: String

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let suit = Suit.shared else {
            return .result(dialog: "Open EDITH once, then try again.")
        }
        if !suit.superior { suit.engage() }
        guard suit.superior else { return .result(dialog: "Open EDITH and allow the microphone first.") }
        if suit.asleep { suit.wake(greeting: false) }
        let text = request
        // Let Siri finish speaking before EDITH answers in the AirPods.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { suit.handle(text) }
        return .result(dialog: "On it.")
    }
}

struct EdithShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: WakeEdithIntent(),
            phrases: [
                "\(.applicationName) on",
                "Wake \(.applicationName)",
                "Wake up \(.applicationName)",
                "Start \(.applicationName)",
                "Hey \(.applicationName)",
            ],
            shortTitle: "Wake EDITH",
            systemImageName: "bolt.circle"
        )
        AppShortcut(
            intent: SleepEdithIntent(),
            phrases: [
                "\(.applicationName) off",
                "\(.applicationName) sleep",
            ],
            shortTitle: "Sleep EDITH",
            systemImageName: "moon"
        )
        AppShortcut(
            intent: AskEdithIntent(),
            phrases: [
                "Ask \(.applicationName)",
                "Tell \(.applicationName)",
                "\(.applicationName) do something",
            ],
            shortTitle: "Ask EDITH",
            systemImageName: "sparkles"
        )
    }
}
