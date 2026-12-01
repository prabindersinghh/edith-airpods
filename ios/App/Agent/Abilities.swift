import EdithCore
import EventKit
import Foundation

/// What EDITH can actually do. Each ability returns plain text the on-device model reads and
/// turns into a spoken answer. All free: the web through DuckDuckGo and Wikipedia, the
/// calendar and reminders on the phone, Gmail and Drive through the user's own Google login.
enum Abilities {
    /// Short spoken line while an ability runs ("Checking your inbox."). Set by Suit.
    static var onActivity: ((String) -> Void)?

    static func announce(_ line: String) {
        DispatchQueue.main.async { onActivity?(line) }
    }

    // MARK: Web

    static func webSearch(_ query: String) async -> String {
        announce("Searching the web.")
        var c = URLComponents(string: "https://html.duckduckgo.com/html/")!
        c.queryItems = [URLQueryItem(name: "q", value: query), URLQueryItem(name: "kl", value: "in-en")]
        var r = URLRequest(url: c.url!, timeoutInterval: 12)
        r.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1",
                   forHTTPHeaderField: "User-Agent")
        guard let fetched = try? await URLSession.shared.data(for: r),
              let html = String(data: fetched.0, encoding: .utf8) else {
            return await wikipedia(query) ?? "The web search failed. The phone may be offline."
        }
        let results = parseDuckDuckGo(html).prefix(5)
        guard !results.isEmpty else {
            return await wikipedia(query) ?? "No web results for \(query)."
        }
        var out = "Web results for \"\(query)\":\n"
        for (i, r) in results.enumerated() {
            out += "\(i + 1). \(r.title): \(r.snippet)\n"
        }
        // Read the top page for detail.
        if let first = results.first, let page = await pageText(first.url) {
            out += "\nFrom \(first.url.host ?? "the top result"):\n\(TextTools.clip(page, to: 1_400))"
        }
        return TextTools.clip(out, to: 2_600)
    }

    struct WebResult { let title: String; let snippet: String; let url: URL }

    static func parseDuckDuckGo(_ html: String) -> [WebResult] {
        let blocks = html.components(separatedBy: "class=\"result__a\"").dropFirst()
        var results: [WebResult] = []
        for block in blocks {
            guard let hrefStart = block.range(of: "href=\"")?.upperBound,
                  let hrefEnd = block[hrefStart...].firstIndex(of: "\"") else { continue }
            var href = String(block[hrefStart..<hrefEnd]).replacingOccurrences(of: "&amp;", with: "&")
            if let u = URLComponents(string: href.hasPrefix("//") ? "https:" + href : href),
               let target = u.queryItems?.first(where: { $0.name == "uddg" })?.value {
                href = target
            }
            guard let url = URL(string: href), url.scheme?.hasPrefix("http") == true,
                  !(url.host ?? "").contains("duckduckgo.com") else { continue }
            let titleStart = block[hrefEnd...].firstIndex(of: ">").map { block.index(after: $0) } ?? hrefEnd
            let titleEnd = block.range(of: "</a>", range: titleStart..<block.endIndex)?.lowerBound ?? titleStart
            let title = TextTools.stripHTML(String(block[titleStart..<titleEnd]))
            var snippet = ""
            if let s = block.range(of: "class=\"result__snippet\"")?.upperBound,
               let gt = block[s...].firstIndex(of: ">"),
               let e = block.range(of: "</a>", range: gt..<block.endIndex)?.lowerBound {
                snippet = TextTools.stripHTML(String(block[block.index(after: gt)..<e]))
            }
            results.append(WebResult(title: title, snippet: snippet, url: url))
        }
        return results
    }

    static func pageText(_ url: URL) async -> String? {
        var r = URLRequest(url: url, timeoutInterval: 8)
        r.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X)", forHTTPHeaderField: "User-Agent")
        guard let fetched = try? await URLSession.shared.data(for: r),
              (fetched.1 as? HTTPURLResponse)?.statusCode == 200,
              let html = String(data: fetched.0.prefix(600_000), encoding: .utf8)
                ?? String(data: fetched.0.prefix(600_000), encoding: .isoLatin1)
        else { return nil }
        let text = TextTools.stripHTML(html)
        return text.count > 200 ? text : nil
    }

    static func wikipedia(_ query: String) async -> String? {
        var c = URLComponents(string: "https://en.wikipedia.org/w/api.php")!
        c.queryItems = [
            URLQueryItem(name: "action", value: "query"), URLQueryItem(name: "list", value: "search"),
            URLQueryItem(name: "srsearch", value: query), URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "srlimit", value: "1"),
        ]
        guard let fetched = try? await URLSession.shared.data(from: c.url!),
              let json = try? JSONSerialization.jsonObject(with: fetched.0) as? [String: Any],
              let hits = (json["query"] as? [String: Any])?["search"] as? [[String: Any]],
              let title = hits.first?["title"] as? String,
              let enc = title.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let url2 = URL(string: "https://en.wikipedia.org/api/rest_v1/page/summary/\(enc)"),
              let fetched2 = try? await URLSession.shared.data(from: url2),
              let j2 = try? JSONSerialization.jsonObject(with: fetched2.0) as? [String: Any],
              let extract = j2["extract"] as? String else { return nil }
        return "Wikipedia, \(title): \(extract)"
    }

    // MARK: Calendar and reminders (on the phone, includes synced Google calendars)

    static let store = EKEventStore()

    static func calendarEvents(daysAhead: Int) async -> String {
        announce("Checking your calendar.")
        guard (try? await store.requestFullAccessToEvents()) == true else {
            return "No calendar access. Allow it in iPhone Settings > EDITH > Calendars."
        }
        let cal = Calendar.current
        let start = cal.startOfDay(for: Date())
        let days = max(1, min(14, daysAhead + 1))
        let end = cal.date(byAdding: .day, value: days, to: start) ?? Date()
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        let events = store.events(matching: predicate).sorted { $0.startDate < $1.startDate }
        guard !events.isEmpty else { return "No events from today through the next \(days - 1) day(s)." }
        let f = DateFormatter()
        f.dateFormat = "EEE d MMM, h:mm a"
        return "Calendar:\n" + events.prefix(15).map { e in
            let time = e.isAllDay ? "all day " + (DateFormatter.localizedString(from: e.startDate, dateStyle: .medium, timeStyle: .none))
                                  : f.string(from: e.startDate)
            let place = (e.location ?? "").isEmpty ? "" : " at \(e.location!)"
            return "- \(time): \(e.title ?? "Untitled")\(place)"
        }.joined(separator: "\n")
    }

    static func addEvent(title: String, dayOffset: Int, hour: Int, minute: Int, minutes: Int) async -> String {
        guard (try? await store.requestFullAccessToEvents()) == true else {
            return "No calendar access. Allow it in iPhone Settings > EDITH > Calendars."
        }
        let cal = Calendar.current
        guard let day = cal.date(byAdding: .day, value: max(0, dayOffset), to: cal.startOfDay(for: Date())),
              let start = cal.date(bySettingHour: max(0, min(23, hour)), minute: max(0, min(59, minute)), second: 0, of: day)
        else { return "Could not work out that time." }
        let event = EKEvent(eventStore: store)
        event.title = title
        event.startDate = start
        event.endDate = start.addingTimeInterval(Double(max(5, min(600, minutes))) * 60)
        event.calendar = store.defaultCalendarForNewEvents
        do {
            try store.save(event, span: .thisEvent)
            let f = DateFormatter()
            f.dateFormat = "EEEE d MMM 'at' h:mm a"
            return "Added \"\(title)\" on \(f.string(from: start))."
        } catch {
            return "Could not add the event: \(error.localizedDescription)"
        }
    }

    /// dayOffset -1 means no day was said. With a time, that is the next time the clock
    /// reaches it (later today, or tomorrow if it has passed); with no time, no due date.
    static func addReminder(title: String, dayOffset: Int, hour: Int, minute: Int = 0) async -> String {
        guard (try? await store.requestFullAccessToReminders()) == true else {
            return "No reminders access. Allow it in iPhone Settings > EDITH > Reminders."
        }
        let reminder = EKReminder(eventStore: store)
        reminder.title = title
        reminder.calendar = store.defaultCalendarForNewReminders()
        let cal = Calendar.current
        var offset = dayOffset
        if offset < 0 && hour >= 0 {
            let now = Date()
            let todayAt = cal.date(bySettingHour: min(23, hour), minute: max(0, min(59, minute)), second: 0, of: now)
            offset = (todayAt.map { $0 > now } ?? true) ? 0 : 1
        }
        if offset >= 0 {
            if let day = cal.date(byAdding: .day, value: offset, to: cal.startOfDay(for: Date())),
               let due = cal.date(bySettingHour: hour >= 0 ? min(23, hour) : 9,
                                  minute: hour >= 0 ? max(0, min(59, minute)) : 0, second: 0, of: day) {
                reminder.dueDateComponents = cal.dateComponents([.year, .month, .day, .hour, .minute], from: due)
                reminder.addAlarm(EKAlarm(absoluteDate: due))
            }
        }
        do {
            try store.save(reminder, commit: true)
            return "Reminder set: \(title)."
        } catch {
            return "Could not save the reminder: \(error.localizedDescription)"
        }
    }

    // MARK: Gmail and Drive

    private static func google(_ path: String, query: [URLQueryItem] = [], method: String = "GET",
                               body: Data? = nil) async throws -> Any {
        let token = try await GoogleAuth.shared.token()
        var c = URLComponents(string: path)!
        if !query.isEmpty { c.queryItems = query }
        var r = URLRequest(url: c.url!, timeoutInterval: 15)
        r.httpMethod = method
        r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body = body {
            r.httpBody = body
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (data, response) = try await URLSession.shared.data(for: r)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            throw NSError(domain: "Google", code: code,
                          userInfo: [NSLocalizedDescriptionKey: "Google API error \(code)"])
        }
        if let text = String(data: data, encoding: .utf8), !(text.hasPrefix("{") || text.hasPrefix("[")) {
            return text
        }
        return try JSONSerialization.jsonObject(with: data)
    }

    static var googleReady: Bool { GoogleAuth.shared.isSignedIn }
    static let notConnected = "Gmail and Drive are not connected yet. Tell the user to open EDITH Settings > Google and sign in."

    static func gmailSearch(_ query: String) async -> String {
        guard googleReady else { return notConnected }
        announce("Checking your inbox.")
        do {
            let q = query.trimmingCharacters(in: .whitespaces).isEmpty ? "in:inbox newer_than:2d" : query
            let list = try await google("https://gmail.googleapis.com/gmail/v1/users/me/messages",
                                        query: [URLQueryItem(name: "q", value: q),
                                                URLQueryItem(name: "maxResults", value: "6")]) as? [String: Any]
            let ids = (list?["messages"] as? [[String: Any]] ?? []).compactMap { $0["id"] as? String }
            guard !ids.isEmpty else { return "No emails match \"\(q)\"." }
            var lines: [String] = []
            for id in ids {
                guard let m = try await google("https://gmail.googleapis.com/gmail/v1/users/me/messages/\(id)",
                                               query: [URLQueryItem(name: "format", value: "metadata"),
                                                       URLQueryItem(name: "metadataHeaders", value: "From"),
                                                       URLQueryItem(name: "metadataHeaders", value: "Subject"),
                                                       URLQueryItem(name: "metadataHeaders", value: "Date")]) as? [String: Any]
                else { continue }
                let headers = (m["payload"] as? [String: Any])?["headers"] as? [[String: Any]] ?? []
                func h(_ n: String) -> String { headers.first { ($0["name"] as? String) == n }?["value"] as? String ?? "" }
                let from = h("From").components(separatedBy: "<").first?.trimmingCharacters(in: .whitespaces.union(.init(charactersIn: "\""))) ?? ""
                let snippet = TextTools.stripHTML(m["snippet"] as? String ?? "")
                let unread = ((m["labelIds"] as? [String]) ?? []).contains("UNREAD") ? " (unread)" : ""
                lines.append("- From \(from)\(unread), \(h("Date").prefix(16)): \(h("Subject")). \(TextTools.clip(snippet, to: 160))")
            }
            return "Emails for \"\(q)\":\n" + lines.joined(separator: "\n")
        } catch {
            return "Gmail failed: \(error.localizedDescription)"
        }
    }

    static func gmailDraft(to: String, subject: String, body: String) async -> String {
        guard googleReady else { return notConnected }
        announce("Drafting that email.")
        let raw = "To: \(to)\r\nSubject: \(subject)\r\nContent-Type: text/plain; charset=utf-8\r\n\r\n\(body)"
        let payload: [String: Any] = ["message": ["raw": GoogleAuth.base64url(Data(raw.utf8))]]
        do {
            _ = try await google("https://gmail.googleapis.com/gmail/v1/users/me/drafts", method: "POST",
                                 body: try JSONSerialization.data(withJSONObject: payload))
            return "Saved a draft to \(to) with subject \"\(subject)\" in Gmail Drafts. It was not sent; the user reviews and sends it."
        } catch {
            return "Could not save the draft: \(error.localizedDescription)"
        }
    }

    static func driveSearch(_ query: String) async -> String {
        guard googleReady else { return notConnected }
        announce("Looking in your Drive.")
        let safe = query.replacingOccurrences(of: "'", with: " ")
        do {
            let json = try await google("https://www.googleapis.com/drive/v3/files", query: [
                URLQueryItem(name: "q", value: "(name contains '\(safe)' or fullText contains '\(safe)') and trashed = false"),
                URLQueryItem(name: "pageSize", value: "5"),
                URLQueryItem(name: "fields", value: "files(id,name,mimeType,modifiedTime)"),
            ]) as? [String: Any]
            let files = json?["files"] as? [[String: Any]] ?? []
            guard !files.isEmpty else { return "Nothing in Drive matches \"\(query)\"." }
            var out = "Drive files for \"\(query)\":\n" + files.map {
                "- \($0["name"] as? String ?? "?") (modified \(String(($0["modifiedTime"] as? String ?? "").prefix(10))))"
            }.joined(separator: "\n")
            // Read the top Google Doc so she can answer from it.
            if let doc = files.first(where: { ($0["mimeType"] as? String) == "application/vnd.google-apps.document" }),
               let id = doc["id"] as? String,
               let text = try? await google("https://www.googleapis.com/drive/v3/files/\(id)/export",
                                            query: [URLQueryItem(name: "mimeType", value: "text/plain")]) as? String {
                out += "\n\nStart of \"\(doc["name"] as? String ?? "the doc")\":\n\(TextTools.clip(text, to: 1_200))"
            }
            return out
        } catch {
            return "Drive failed: \(error.localizedDescription)"
        }
    }

    // MARK: Memory

    static func memory(_ query: String, in entries: [RecallEntry]) -> String {
        let hits = RecallSearch.context(for: query, in: entries, maxEntries: 15)
        let text = RecallSearch.render(hits)
        return text.isEmpty ? "Nothing in memory about that." : TextTools.clip(text, to: 1_800)
    }
}
