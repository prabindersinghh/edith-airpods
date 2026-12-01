import Foundation

public enum TextTools {
    /// Readable text from an HTML page: scripts, styles and tags removed, entities decoded.
    public static func stripHTML(_ html: String) -> String {
        var s = html
        for pattern in [
            "(?is)<script\\b[^>]*>.*?</script>",
            "(?is)<style\\b[^>]*>.*?</style>",
            "(?is)<noscript\\b[^>]*>.*?</noscript>",
            "(?is)<!--.*?-->",
        ] {
            s = s.replacingOccurrences(of: pattern, with: " ", options: .regularExpression)
        }
        s = s.replacingOccurrences(of: "(?i)<(br|p|div|li|h[1-6]|tr)\\b[^>]*>", with: "\n", options: .regularExpression)
        s = s.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        s = decodeEntities(s)
        s = s.replacingOccurrences(of: "[ \\t\\r\\f]+", with: " ", options: .regularExpression)
        s = s.replacingOccurrences(of: "\\s*\\n\\s*", with: "\n", options: .regularExpression)
        s = s.replacingOccurrences(of: "\\n{2,}", with: "\n", options: .regularExpression)
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func decodeEntities(_ text: String) -> String {
        var s = text
        let map = [
            "&nbsp;": " ", "&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"",
            "&#39;": "'", "&apos;": "'", "&#8217;": "'", "&#8216;": "'", "&#8220;": "\"",
            "&#8221;": "\"", "&#8211;": "-", "&#8212;": "-", "&hellip;": "...", "&mdash;": "-",
            "&ndash;": "-", "&rsquo;": "'", "&lsquo;": "'", "&ldquo;": "\"", "&rdquo;": "\"",
        ]
        for (k, v) in map { s = s.replacingOccurrences(of: k, with: v) }
        return s
    }

    /// Cuts text to a length on a word boundary.
    public static func clip(_ text: String, to limit: Int) -> String {
        guard text.count > limit else { return text }
        let cut = text.prefix(limit)
        if let space = cut.lastIndex(of: " ") {
            return String(cut[..<space]) + "..."
        }
        return String(cut) + "..."
    }

    /// Splits a briefing script into the sections the model separated with "###".
    public static func sections(_ script: String) -> [String] {
        script
            .components(separatedBy: "###")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .map { $0.replacingOccurrences(of: "[*#_`]", with: "", options: .regularExpression) }
            .filter { !$0.isEmpty }
    }
}

public struct FeedItem: Equatable {
    public var title: String
    public var link: String
    public var summary: String
}

/// Reads RSS 2.0 and Atom feeds.
public final class FeedParser: NSObject, XMLParserDelegate {
    private var items: [FeedItem] = []
    private var current: FeedItem?
    private var element = ""
    private var buffer = ""

    public static func looksLikeFeed(_ text: String) -> Bool {
        let head = text.prefix(2000).lowercased()
        return head.contains("<rss") || head.contains("<feed") || head.contains("<rdf:rdf")
    }

    public static func parse(_ data: Data, limit: Int = 8) -> [FeedItem] {
        let delegate = FeedParser()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        return Array(delegate.items.prefix(limit))
    }

    public func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                       qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        let name = elementName.lowercased()
        element = name
        buffer = ""
        if name == "item" || name == "entry" {
            current = FeedItem(title: "", link: "", summary: "")
        }
        if name == "link", current != nil, let href = attributeDict["href"], current?.link.isEmpty == true {
            current?.link = href
        }
    }

    public func parser(_ parser: XMLParser, foundCharacters string: String) {
        buffer += string
    }

    public func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        buffer += String(data: CDATABlock, encoding: .utf8) ?? ""
    }

    public func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?,
                       qualifiedName qName: String?) {
        let name = elementName.lowercased()
        let text = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
        if current != nil {
            switch name {
            case "title":
                if current?.title.isEmpty == true { current?.title = TextTools.stripHTML(text) }
            case "link":
                if current?.link.isEmpty == true && !text.isEmpty { current?.link = text }
            case "description", "summary", "content", "content:encoded":
                if current?.summary.isEmpty == true {
                    current?.summary = TextTools.clip(TextTools.stripHTML(text), to: 500)
                }
            case "item", "entry":
                if let item = current { items.append(item) }
                current = nil
            default:
                break
            }
        }
        buffer = ""
    }
}
