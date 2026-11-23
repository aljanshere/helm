import Foundation

// Note titles, relative times, counters and link normalization.
public enum Format {
    public static func untitled(_ text: String?) -> String {
        let line = MarkdownSerializer.firstLine(of: text ?? "")
        return line.isEmpty ? "Untitled" : line
    }

    public static func noteTitle(title: String?, text: String) -> String {
        guard let title, !title.isEmpty else { return untitled(text) }
        return title
    }

    public static func pluralize(_ count: Int, _ word: String) -> String {
        "\(count) \(count == 1 ? word : word + "s")"
    }

    /// date-fns style; keeps format.ts quirks (a date 1 day in the future reads "1 days ago").
    public static func relativeTime(_ date: Date, now: Date = Date()) -> String {
        let seconds = abs(Int(now.timeIntervalSince(date)))
        if seconds < 60 { return "just now" }
        let calendar = Calendar(identifier: .gregorian)
        let start = calendar.startOfDay(for: date)
        let days = calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: now)).day!
        if days == 0 {
            if seconds < 3600 { return pluralize(seconds / 60, "minute") + " ago" }
            return pluralize(seconds / 3600, "hour") + " ago"
        }
        if days == 1 { return "yesterday" }
        let absDays = abs(days)
        if absDays < 7 { return "\(absDays) days ago" }
        if absDays < 30 { return absDays / 7 == 1 ? "last week" : "\(absDays / 7) weeks ago" }
        let month = { (date: Date) in
            calendar.component(.year, from: date) * 12 + calendar.component(.month, from: date)
        }
        let months = abs(month(now) - month(date))
        if months < 12 { return months == 1 ? "last month" : "\(months) months ago" }
        let years = abs(calendar.component(.year, from: now) - calendar.component(.year, from: date))
        return years == 1 ? "last year" : "\(years) years ago"
    }

    /// URL or deeplink; bare hosts get https://. nil when not a link or `javascript:`.
    public static func normalizeLink(_ input: String) -> String? {
        let link = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if link.isEmpty { return nil }
        let bareHost = /(?:localhost|(?:[a-z0-9-]+\.)+[a-z]{2,}|(?:\d{1,3}\.){3}\d{1,3})(?::\d{1,5})?(?:[\/?#].*)?/
        if link.wholeMatch(of: bareHost.ignoresCase().asciiOnlyDigits()) != nil { return parseLink("https://" + link) }
        if link.prefixMatch(of: /[a-z][a-z\d+.-]*:/.ignoresCase()) != nil { return parseLink(link) }
        if link.hasPrefix("//") { return parseLink("https:" + link) }
        return nil
    }

    private static func parseLink(_ link: String) -> String? {
        guard let url = URL(string: link), url.scheme?.lowercased() != "javascript" else { return nil }
        // `new URL("http://")` throws in format.ts; Foundation accepts it with no host.
        if ["http", "https"].contains(url.scheme?.lowercased()), url.host?.isEmpty ?? true { return nil }
        return link.contains(where: \.isWhitespace) ? url.absoluteString : link
    }

    /// Characters other than spaces and line breaks.
    public static func countCharacters(_ text: String) -> Int {
        text.count { !$0.isWhitespace }
    }

    public static func countWords(_ text: String) -> Int {
        var count = 0
        text.enumerateSubstrings(in: text.startIndex..., options: [.byWords, .substringNotRequired]) { _, _, _, _ in
            count += 1
        }
        return count
    }
}
