import Foundation
import Testing
@testable import NotesCore

struct FormatTests {
    private static let calendar = Calendar(identifier: .gregorian)
    private static let now = date(2026, 10, 12, 15, 30)
    private static let minute = 60.0
    private static let hour = 60 * minute
    private static let day = 24 * hour

    private static func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private static func ago(_ seconds: Double) -> Date {
        now.addingTimeInterval(-seconds)
    }

    @Test(arguments: [
        (ago(0), "just now"),
        (ago(59), "just now"),
        (ago(minute), "1 minute ago"),
        (ago(59 * minute), "59 minutes ago"),
        (ago(hour), "1 hour ago"),
        (ago(15 * hour), "15 hours ago"),
        (date(2026, 10, 11, 23), "yesterday"),
        (date(2026, 10, 10, 23), "2 days ago"),
        (ago(6 * day), "6 days ago"),
        (ago(7 * day), "last week"),
        (ago(20 * day), "2 weeks ago"),
        (date(2026, 9, 1), "last month"),
        (date(2026, 4, 1), "6 months ago"),
        (date(2025, 9, 1), "last year"),
        (date(2023, 1, 1), "3 years ago"),
        (date(2026, 10, 13, 15, 30), "1 days ago")
    ])
    func relativeTime(_ date: Date, _ expected: String) {
        #expect(Format.relativeTime(date, now: Self.now) == expected)
    }

    @Test func noteTitlePrefersTitleThenFirstLineThenUntitled() {
        #expect(Format.noteTitle(title: "Saved", text: "Body") == "Saved")
        #expect(Format.noteTitle(title: nil, text: "  First line  \nsecond") == "First line")
        #expect(Format.noteTitle(title: "", text: "") == "Untitled")
        #expect(Format.untitled(nil) == "Untitled")
    }

    @Test func pluralize() {
        #expect(Format.pluralize(1, "character") == "1 character")
        #expect(Format.pluralize(0, "word") == "0 words")
        #expect(Format.pluralize(2, "word") == "2 words")
    }

    @Test(arguments: [
        ("example.com/a", "https://example.com/a"),
        ("localhost:3000", "https://localhost:3000"),
        ("127.0.0.1:8080/x", "https://127.0.0.1:8080/x"),
        ("the target app://extensions", "the target app://extensions"),
        ("  mailto:a@b.co ", "mailto:a@b.co"),
        ("//cdn.example.com", "https://cdn.example.com"),
        ("https://example.com/a b", "https://example.com/a%20b")
    ])
    func normalizeLink(_ input: String, _ expected: String) {
        #expect(Format.normalizeLink(input) == expected)
    }

    @Test(arguments: [
        "javascript:alert(1)", "JavaScript:alert(1)", "not a link", "   ", "http://", "HTTPS://", "https:"
    ])
    func normalizeLinkRejects(_ input: String) {
        #expect(Format.normalizeLink(input) == nil)
    }

    @Test func counters() {
        #expect(Format.countCharacters("  héllo 👍🏽\n") == 7)
        #expect(Format.countCharacters(" \n ") == 0)
        #expect(Format.countWords("Hello, world! It's 2026.") == 4)
        #expect(Format.countWords("  ") == 0)
    }
}
