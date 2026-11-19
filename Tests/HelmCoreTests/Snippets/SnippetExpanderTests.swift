import Foundation
import Testing
import HelmCore

struct SnippetExpanderTests {
    /// Wednesday 18 November 2026, 15:04:05 UTC, which is 19:04 in Baku.
    private let now = Date(timeIntervalSince1970: 1_795_014_245)

    private func expander(
        clipboard: @escaping () -> String? = { nil },
        makeUUID: @escaping () -> UUID = UUID.init
    ) -> SnippetExpander {
        SnippetExpander(
            now: { now },
            timeZone: TimeZone(identifier: "Asia/Baku") ?? .gmt,
            locale: Locale(identifier: "en_GB"),
            clipboard: clipboard,
            makeUUID: makeUUID
        )
    }

    @Test(arguments: [
        ("{date}", "18 Nov 2026"),
        ("{time}", "19:04"),
        ("{datetime}", "18 Nov 2026 at 19:04"),
        ("{day}", "Wednesday")
    ])
    func fillsDatesInTheGivenZoneAndLocale(_ template: String, _ expected: String) {
        #expect(expander().expand(template) == SnippetExpansion(text: expected, caretOffsetFromEnd: 0))
    }

    @Test func readsTheClockOnEachExpansion() {
        var clock = now
        let expander = SnippetExpander(
            now: { clock }, timeZone: TimeZone(identifier: "Asia/Baku") ?? .gmt, locale: Locale(identifier: "en_GB"),
            clipboard: { nil }
        )
        #expect(expander.expand("{datetime}").text == "18 Nov 2026 at 19:04")
        clock = now.addingTimeInterval(86_400 + 60)
        #expect(expander.expand("{datetime}").text == "19 Nov 2026 at 19:05")
    }

    @Test func fillsTheClipboard() {
        #expect(expander { "beta" }.expand("clip {clipboard}!").text == "clip beta!")
        #expect(expander { nil }.expand("clip {clipboard}!").text == "clip !")
    }

    @Test func readsTheClipboardOnlyWhenTheTextAsksForIt() {
        var reads = 0
        _ = expander { reads += 1; return "x" }.expand("Best, Aljan {date}")
        #expect(reads == 0)
    }

    /// Quicklinks fill one `{uuid}` per link, and snippets share their resolver.
    @Test func fillsOneFreshUUIDPerExpansion() throws {
        let first = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000001"))
        let second = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000002"))
        var queue = [first, second]
        let expander = expander { nil } makeUUID: { queue.removeFirst() }
        #expect(expander.expand("{uuid} {uuid}").text == "\(first.uuidString) \(first.uuidString)")
        #expect(expander.expand("{uuid}").text == second.uuidString)
    }

    @Test func returnsTheCaretOffsetForCursor() {
        #expect(expander().expand("Hi {cursor}!") == SnippetExpansion(text: "Hi !", caretOffsetFromEnd: 1))
    }

    @Test func countsTheCaretOffsetAfterLaterPlaceholdersExpand() {
        let expansion = expander { "béta" }.expand("{cursor} {clipboard}")
        #expect(expansion == SnippetExpansion(text: " béta", caretOffsetFromEnd: 5))
    }

    /// ← moves one grapheme, so a ZWJ emoji and a flag after `{cursor}` take one press each.
    @Test func countsTheCaretOffsetInGraphemesForZWJEmojiAndFlags() {
        let expansion = expander().expand("Hi {cursor}👩‍💻🇦🇿!")
        #expect(expansion == SnippetExpansion(text: "Hi 👩‍💻🇦🇿!", caretOffsetFromEnd: 3))
    }

    @Test func usesTheFirstCursorAndDropsTheRest() {
        #expect(expander().expand("a{cursor}b{cursor}c") == SnippetExpansion(text: "abc", caretOffsetFromEnd: 2))
    }

    @Test func leavesUnknownAndBrokenPlaceholdersAsTyped() {
        let text = "{name} {Date} {date {argument} }"
        #expect(expander().expand(text) == SnippetExpansion(text: text, caretOffsetFromEnd: 0))
    }

    private func placeholders(in text: String) -> [String] {
        SnippetExpander.placeholderRanges(in: text).map { String(text[$0]) }
    }

    @Test func findsNoPlaceholderRangesInPlainText() {
        #expect(SnippetExpander.placeholderRanges(in: "Best, Aljan").isEmpty)
    }

    @Test func findsEveryPlaceholderRangeInOrderWithoutFillingIt() {
        let text = "Hi {date}, clip {clipboard}{cursor} é {uuid}"
        let ranges = SnippetExpander.placeholderRanges(in: text)
        #expect(placeholders(in: text) == ["{date}", "{clipboard}", "{cursor}", "{uuid}"])
        #expect(ranges.last.map { text.distance(from: text.startIndex, to: $0.lowerBound) } == 38)
    }

    @Test func findsAPlaceholderInsideAJSONString() {
        let text = #"{"name": "{clipboard}", "count": 3}"#
        let ranges = SnippetExpander.placeholderRanges(in: text)
        #expect(placeholders(in: text) == ["{clipboard}"])
        #expect(ranges.first.map { text.distance(from: text.startIndex, to: $0.lowerBound) } == 10)
    }

    @Test func skipsUnknownNamesWhenFindingPlaceholderRanges() {
        #expect(placeholders(in: "{name} {Date} {time} {date {argument} }") == ["{time}"])
    }
}
