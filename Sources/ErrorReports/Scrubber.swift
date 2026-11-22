import Foundation
import SystemConfiguration

/// Removes what could identify the user or hold their content from text that leaves the Mac: URLs, paths under the
/// home folder, quoted names, emails, IP addresses, and the user's and Mac's names.
public enum Scrubber {
    public static let maxLength = 1000

    public static func scrub(_ text: String) -> String {
        scrub(text, names: identityNames)
    }

    /// `names` are the user and device names to remove wherever they appear, such as in a path outside home.
    static func scrub(_ text: String, names: [String]) -> String {
        // Cut first: the patterns backtrack, so their cost grows faster than the text.
        var text = text.count > maxLength ? String(text.prefix(maxLength)) + "…" : text
        for (pattern, replacement) in rules {
            text = text.replacing(pattern, with: replacement)
        }
        for name in names where name.count >= 3 {
            let word = "\\b\(NSRegularExpression.escapedPattern(for: name))\\b"
            text = text.replacingOccurrences(of: word, with: "<name>", options: [.regularExpression, .caseInsensitive])
        }
        return text
    }

    // Order matters: a URL can hold a path or an email, and a quoted name can hold a path.
    nonisolated(unsafe) private static let rules: [(Regex<AnyRegexOutput>, String)] = [
        (#"[A-Za-z][A-Za-z0-9+.\-]*://[^\s"'“”<>)]*"#, "<url>"),
        // A path may hold spaces, so it runs to the next quote, colon, comma, bracket, or line end.
        (#"(?:/Users/[^/\s"'“”]+|~)(?:/[^"'“”:,()\[\]\n]*)?"#, "~/…"),
        (#"/(?:private/)?var/folders/[^\s"'“”]*"#, "<temp>"),
        (#"/Volumes/[^\s"'“”]*"#, "/Volumes/…"),
        (#"“[^”]*”"#, "“…”"),
        (#""[^"\n]*""#, "\"…\""),
        (#"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#, "<email>"),
        (#"\b\d{1,3}(?:\.\d{1,3}){3}\b"#, "<ip>"),
        (#"(?i)\b(?:[0-9a-f]{1,4}:){7}[0-9a-f]{1,4}\b"#, "<ip>"),
        (#"(?i)\b[0-9a-f]{1,4}(?::[0-9a-f]{1,4})*::[0-9a-f]{1,4}(?::[0-9a-f]{1,4})*\b"#, "<ip>")
    ].map { pattern, replacement in
        // The patterns are constants, so a bad one fails every test run, not a user's report.
        (try! Regex(pattern), replacement) // swiftlint:disable:this force_try
    }

    private static let identityNames: [String] = {
        let device = SCDynamicStoreCopyComputerName(nil, nil) as String?
        return [NSUserName(), NSFullUserName(), device].compactMap { $0 }.sorted { $0.count > $1.count }
    }()
}
