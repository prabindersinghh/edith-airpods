import Foundation

/// "Open YouTube": spoken app names mapped to the links that open those apps on iPhone.
/// The app link comes first; the web address is used only when the app is not installed.
public enum AppLinks {
    public struct Target: Equatable {
        public let name: String
        public let app: String
        public let web: String?
    }

    /// Spoken names (lower case) for each app. Longer names are matched first.
    static let table: [(names: [String], target: Target)] = [
        (["youtube", "you tube"], Target(name: "YouTube", app: "youtube://", web: "https://www.youtube.com")),
        (["youtube music", "yt music"], Target(name: "YouTube Music", app: "youtubemusic://", web: "https://music.youtube.com")),
        (["chatgpt", "chat gpt", "chat g p t"], Target(name: "ChatGPT", app: "chatgpt://", web: "https://chatgpt.com")),
        (["claude", "cloud", "claude app"], Target(name: "Claude", app: "claude://", web: "https://claude.ai")),
        (["whatsapp", "whats app", "what's app"], Target(name: "WhatsApp", app: "whatsapp://", web: nil)),
        (["instagram", "insta"], Target(name: "Instagram", app: "instagram://", web: "https://www.instagram.com")),
        (["spotify"], Target(name: "Spotify", app: "spotify://", web: "https://open.spotify.com")),
        (["gmail"], Target(name: "Gmail", app: "googlegmail://", web: "https://mail.google.com")),
        (["chrome", "google chrome"], Target(name: "Chrome", app: "googlechrome://", web: nil)),
        (["google maps"], Target(name: "Google Maps", app: "comgooglemaps://", web: "https://maps.google.com")),
        (["maps", "apple maps"], Target(name: "Maps", app: "maps://", web: nil)),
        (["linkedin", "linked in"], Target(name: "LinkedIn", app: "linkedin://", web: "https://www.linkedin.com")),
        (["twitter", "x"], Target(name: "X", app: "twitter://", web: "https://x.com")),
        (["telegram"], Target(name: "Telegram", app: "tg://", web: nil)),
        (["snapchat", "snap"], Target(name: "Snapchat", app: "snapchat://", web: nil)),
        (["netflix"], Target(name: "Netflix", app: "nflx://", web: "https://www.netflix.com")),
        (["facebook"], Target(name: "Facebook", app: "fb://", web: "https://www.facebook.com")),
        (["reddit"], Target(name: "Reddit", app: "reddit://", web: "https://www.reddit.com")),
        (["github", "git hub"], Target(name: "GitHub", app: "github://", web: "https://github.com")),
        (["slack"], Target(name: "Slack", app: "slack://", web: nil)),
        (["zoom"], Target(name: "Zoom", app: "zoomus://", web: nil)),
        (["teams", "microsoft teams"], Target(name: "Teams", app: "msteams://", web: nil)),
        (["outlook"], Target(name: "Outlook", app: "ms-outlook://", web: nil)),
        (["notion"], Target(name: "Notion", app: "notion://", web: "https://www.notion.so")),
        (["paytm"], Target(name: "Paytm", app: "paytmmp://", web: nil)),
        (["phonepe", "phone pe"], Target(name: "PhonePe", app: "phonepe://", web: nil)),
        (["google pay", "gpay"], Target(name: "Google Pay", app: "gpay://", web: nil)),
        (["amazon"], Target(name: "Amazon", app: "com.amazon.mobile.shopping://", web: "https://www.amazon.in")),
        (["uber"], Target(name: "Uber", app: "uber://", web: nil)),
        (["music", "apple music"], Target(name: "Music", app: "music://", web: nil)),
        (["podcasts"], Target(name: "Podcasts", app: "podcasts://", web: nil)),
        (["messages", "imessage"], Target(name: "Messages", app: "sms:", web: nil)),
        (["mail", "apple mail"], Target(name: "Mail", app: "message://", web: nil)),
        (["calendar"], Target(name: "Calendar", app: "calshow://", web: nil)),
        (["notes"], Target(name: "Notes", app: "mobilenotes://", web: nil)),
        (["photos", "gallery"], Target(name: "Photos", app: "photos-redirect://", web: nil)),
        (["settings"], Target(name: "Settings", app: "App-prefs:", web: nil)),
        (["safari"], Target(name: "Safari", app: "x-web-search://", web: nil)),
        (["app store"], Target(name: "App Store", app: "itms-apps://", web: nil)),
        (["facetime", "face time"], Target(name: "FaceTime", app: "facetime://", web: nil)),
        (["shortcuts"], Target(name: "Shortcuts", app: "shortcuts://", web: nil)),
        (["files"], Target(name: "Files", app: "shareddocuments://", web: nil)),
    ]

    /// The app for a spoken name ("the youtube app", "my insta"), or nil if unknown.
    public static func find(_ spoken: String) -> Target? {
        var s = " " + spoken.lowercased().trimmingCharacters(in: .whitespaces) + " "
        for drop in [" the ", " my ", " app ", " application ", " please "] {
            s = s.replacingOccurrences(of: drop, with: " ")
        }
        s = s.split(separator: " ").joined(separator: " ")
        guard !s.isEmpty else { return nil }
        let all = table.flatMap { entry in entry.names.map { ($0, entry.target) } }
            .sorted { $0.0.count > $1.0.count }
        if let exact = all.first(where: { $0.0 == s }) { return exact.1 }
        return nil
    }
}
