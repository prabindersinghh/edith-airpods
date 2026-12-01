import EdithCore
import Foundation
#if canImport(FoundationModels)
import FoundationModels

/// EDITH's abilities as tools for Apple's on-device model. The model decides which to call
/// (it acts as the router), the app runs it, and the model speaks from the result.
@available(iOS 26.0, *)
enum EdithTools {
    static func all(memory: [RecallEntry]) -> [any Tool] {
        [WebSearchTool(), CalendarTool(), AddEventTool(), ReminderTool(),
         GmailTool(), DraftEmailTool(), DriveTool(), MemoryTool(entries: memory)]
    }
}

@available(iOS 26.0, *)
struct WebSearchTool: Tool {
    let name = "searchWeb"
    let description = "Search the internet for current facts, news, prices, scores, weather, people, places or anything you do not know."
    @Generable struct Arguments {
        @Guide(description: "A short web search query")
        let query: String
    }
    func call(arguments: Arguments) async throws -> String {
        await Abilities.webSearch(arguments.query)
    }
}

@available(iOS 26.0, *)
struct CalendarTool: Tool {
    let name = "readCalendar"
    let description = "Read the user's calendar events from today onward."
    @Generable struct Arguments {
        @Guide(description: "How many days after today to include: 0 for today only, 1 to include tomorrow", .range(0...14))
        let daysAhead: Int
    }
    func call(arguments: Arguments) async throws -> String {
        await Abilities.calendarEvents(daysAhead: arguments.daysAhead)
    }
}

@available(iOS 26.0, *)
struct AddEventTool: Tool {
    let name = "addCalendarEvent"
    let description = "Create an event or meeting in the user's calendar."
    @Generable struct Arguments {
        @Guide(description: "Event title")
        let title: String
        @Guide(description: "0 for today, 1 for tomorrow, and so on", .range(0...60))
        let dayOffset: Int
        @Guide(description: "Start hour in 24-hour time", .range(0...23))
        let hour: Int
        @Guide(description: "Start minute", .range(0...59))
        let minute: Int
        @Guide(description: "Length in minutes", .range(5...600))
        let durationMinutes: Int
    }
    func call(arguments: Arguments) async throws -> String {
        await Abilities.addEvent(title: arguments.title, dayOffset: arguments.dayOffset, hour: arguments.hour,
                                 minute: arguments.minute, minutes: arguments.durationMinutes)
    }
}

@available(iOS 26.0, *)
struct ReminderTool: Tool {
    let name = "addReminder"
    let description = "Save a reminder or to-do for the user."
    @Generable struct Arguments {
        @Guide(description: "What to remember")
        let title: String
        @Guide(description: "Day it is due: 0 today, 1 tomorrow; -1 if no date", .range(-1...60))
        let dayOffset: Int
        @Guide(description: "Hour in 24-hour time; -1 if no time", .range(-1...23))
        let hour: Int
    }
    func call(arguments: Arguments) async throws -> String {
        await Abilities.addReminder(title: arguments.title, dayOffset: arguments.dayOffset, hour: arguments.hour)
    }
}

@available(iOS 26.0, *)
struct GmailTool: Tool {
    let name = "searchGmail"
    let description = "Read or search the user's Gmail: new mail, unread mail, mail from someone, about something."
    @Generable struct Arguments {
        @Guide(description: "Gmail search, for example: is:unread, from:rahul, subject:invoice newer_than:7d. Empty for recent inbox.")
        let query: String
    }
    func call(arguments: Arguments) async throws -> String {
        await Abilities.gmailSearch(arguments.query)
    }
}

@available(iOS 26.0, *)
struct DraftEmailTool: Tool {
    let name = "draftEmail"
    let description = "Write an email and save it in Gmail Drafts for the user to send."
    @Generable struct Arguments {
        @Guide(description: "Recipient email address")
        let to: String
        @Guide(description: "Subject line")
        let subject: String
        @Guide(description: "The email body, written in the user's voice")
        let body: String
    }
    func call(arguments: Arguments) async throws -> String {
        await Abilities.gmailDraft(to: arguments.to, subject: arguments.subject, body: arguments.body)
    }
}

@available(iOS 26.0, *)
struct DriveTool: Tool {
    let name = "searchDrive"
    let description = "Find files and documents in the user's Google Drive and read the top document."
    @Generable struct Arguments {
        @Guide(description: "Words from the file name or its contents")
        let query: String
    }
    func call(arguments: Arguments) async throws -> String {
        await Abilities.driveSearch(arguments.query)
    }
}

@available(iOS 26.0, *)
struct MemoryTool: Tool {
    let name = "searchMemory"
    let description = "Search what the user's microphone heard and what they said in recent days."
    let entries: [RecallEntry]
    @Generable struct Arguments {
        @Guide(description: "Key words to look for")
        let query: String
    }
    func call(arguments: Arguments) async throws -> String {
        Abilities.memory(arguments.query, in: entries)
    }
}
#endif
