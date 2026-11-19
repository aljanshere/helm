import Foundation

public struct SnippetExpansion: Equatable, Sendable {
    public let text: String
    /// How many ← presses move the caret from the end of the pasted text to `{cursor}`; 0 without `{cursor}`.
    public let caretOffsetFromEnd: Int

    public init(text: String, caretOffsetFromEnd: Int) {
        self.text = text
        self.caretOffsetFromEnd = caretOffsetFromEnd
    }
}

/// Fills `{clipboard}`, `{date}`, `{time}`, `{datetime}`, `{day}`, `{uuid}`, and `{cursor}` in a snippet's text.
/// One expander lives as long as the app, so it reads the clock on each expansion and defaults to the
/// auto-updating time zone and locale.
public struct SnippetExpander {
    let now: () -> Date
    let timeZone: TimeZone
    let locale: Locale
    /// Called only when the text holds `{clipboard}`, so other snippets never read the pasteboard.
    let clipboard: () -> String?
    let makeUUID: () -> UUID

    public init(
        now: @escaping () -> Date = Date.init,
        timeZone: TimeZone = .autoupdatingCurrent,
        locale: Locale = .autoupdatingCurrent,
        clipboard: @escaping () -> String?,
        makeUUID: @escaping () -> UUID = UUID.init
    ) {
        self.now = now
        self.timeZone = timeZone
        self.locale = locale
        self.clipboard = clipboard
        self.makeUUID = makeUUID
    }

    /// The ranges of known placeholders in `template`, unfilled, so the editor can color them. `{name}` is not one.
    public static func placeholderRanges(in template: String) -> [Range<String.Index>] {
        template.matches(of: placeholderPattern)
            .filter { $0.output.1 == cursor || Placeholder.named[String($0.output.1)] != nil }
            .map(\.range)
    }

    /// `PlaceholderResolver` fills every placeholder but `{cursor}`, as it does for quicklinks, so one `{uuid}` value
    /// repeats within a snippet. Unknown names such as `{name}` stay as typed. Only the first `{cursor}` places the
    /// caret; later ones vanish.
    public func expand(_ template: String) -> SnippetExpansion {
        let resolver = PlaceholderResolver(
            clipboard: template.contains("{clipboard}") ? clipboard() : nil, now: now(), locale: locale,
            timeZone: timeZone, uuid: makeUUID()
        )
        var output = ""
        var caretPosition: Int?
        var rest = template[...]
        while let match = rest.firstMatch(of: Self.placeholderPattern) {
            output += rest[..<match.range.lowerBound]
            rest = rest[match.range.upperBound...]
            if match.output.1 == Self.cursor {
                caretPosition = caretPosition ?? output.count
            } else if let placeholder = Placeholder.named[String(match.output.1)] {
                output += resolver.value(of: placeholder)
            } else {
                output += match.output.0
            }
        }
        output += rest
        return SnippetExpansion(text: output, caretOffsetFromEnd: caretPosition.map { output.count - $0 } ?? 0)
    }

    private static let cursor = "cursor"

    private static var placeholderPattern: Regex<(Substring, Substring)> { /\{([a-z]+)\}/ }
}
