import Foundation
import HelmCore
import Testing

/// Time zones, dates, and Unix time. Every case reads a fixed clock: Saturday, November 21, 2026,
/// 6:15 AM in London, in US English.
struct DateTimeTests {
    static let clock = Date(timeIntervalSince1970: 1_795_241_700)
    static let london = TimeZone(identifier: "Europe/London")!
    static let english = Locale(identifier: "en_US")

    static func evaluate(_ query: String, now: Date = clock, in zone: TimeZone = london, locale: Locale = english)
        -> CalcResult? {
        Calculator.evaluate(query, now: now, timeZone: zone, locale: locale)
    }

    /// Query, answer, and the line under it.
    static let answers: [(String, (String, String))] = [
        ("time in Tokyo", ("3:15 PM", "GMT+9")), ("Tokyo time", ("3:15 PM", "GMT+9")),
        ("time in London", ("6:15 AM", "Your time")), ("New York time", ("1:15 AM", "EST")),
        ("time in PST", ("10:15 PM", "PST")), ("San Francisco time", ("10:15 PM", "PST")),
        ("time in Beijing", ("2:15 PM", "GMT+8")), ("time in Baku", ("10:15 AM", "GMT+4")),
        ("time in rio de janeiro", ("3:15 AM", "GMT-3")),
        ("now in New York", ("1:15 AM", "November 21 at 1:15 AM EST")), ("now", ("6:15 AM", "Saturday, November 21")),
        ("3pm London in Baku", ("7:00 PM", "November 21 at 7:00 PM GMT+4")),
        ("3pm London to Baku", ("7:00 PM", "November 21 at 7:00 PM GMT+4")),
        ("10:30 PST to CET", ("7:30 PM", "November 21 at 7:30 PM GMT+1")),
        ("10:30 pst in cet", ("7:30 PM", "November 21 at 7:30 PM GMT+1")),
        ("15:00 GMT to JST", ("12:00 AM", "November 22 at 12:00 AM GMT+9")),
        ("noon London in Tokyo", ("9:00 PM", "November 21 at 9:00 PM GMT+9")),
        ("9am EST", ("2:00 PM", "Your time")), ("3pm in Tokyo", ("6:00 AM", "Your time")),
        ("3pm Tokyo time", ("6:00 AM", "Your time")), ("3 pm Tokyo", ("6:00 AM", "Your time")),
        ("5pm", ("5:00 PM", "Saturday, November 21")),
        ("10:30 am new york to los angeles", ("7:30 AM", "November 21 at 7:30 AM PST")),
        ("today", ("November 21", "Saturday")), ("tomorrow", ("November 22", "Sunday")),
        ("yesterday", ("November 20", "Friday")), ("today + 3 weeks", ("December 12", "Saturday")),
        ("today + 3 days", ("November 24", "Tuesday")), ("tomorrow - 1 month", ("October 22", "Thursday")),
        ("today in 3 weeks", ("December 12", "Saturday")), ("3 weeks from today", ("December 12", "Saturday")),
        ("next Friday", ("November 27", "Friday")), ("last Monday", ("November 16", "Monday")),
        ("next week", ("November 28", "Saturday")), ("3 days ago", ("November 18", "Wednesday")),
        ("Dec 25", ("December 25", "Friday")), ("1 Jan 2027", ("January 1, 2027", "Friday")),
        ("2026-12-25", ("December 25", "Friday")), ("Dec 25 2026 + 10 days", ("January 4, 2027", "Monday")),
        ("Dec 25 + 10 days", ("January 4, 2027", "Monday")),
        ("days until 1 Jan", ("41 days", "Friday, January 1, 2027")),
        ("days until Christmas", ("34 days", "Friday, December 25")),
        ("days until Dec 25", ("34 days", "Friday, December 25")),
        ("days since 1 Jan", ("324 days", "Thursday, January 1")),
        ("days until tomorrow", ("1 day", "Sunday, November 22")),
        ("days between Jan 5 and Dec 25", ("354 days", "Friday, December 25")),
        ("Jan 5 - Dec 25", ("11 months 2 weeks 6 days", "Friday, December 25")),
        ("Dec 25 - Jan 5", ("11 months 2 weeks 6 days", "Monday, January 5")),
        ("workdays between 1 Dec and 25 Dec", ("18 workdays", "Friday, December 25")),
        ("workdays from 1 Dec to 25 Dec", ("18 workdays", "Friday, December 25")),
        ("workdays until Dec 25", ("24 workdays", "Friday, December 25")),
        ("business days until Dec 25", ("24 workdays", "Friday, December 25")),
        ("3 weeks from now", ("December 12, 2026 at 6:15 AM", "Saturday")),
        ("in 3 weeks", ("December 12, 2026 at 6:15 AM", "Saturday")),
        ("in 2 hours 30 min", ("November 21, 2026 at 8:45 AM", "Saturday")),
        ("1700000000 to date", ("November 14, 2023 at 10:13 PM", "Tuesday")),
        ("1700000000 in date", ("November 14, 2023 at 10:13 PM", "Tuesday")),
        ("fromunix(1700000000)", ("November 14, 2023 at 10:13 PM", "Tuesday")),
        ("time in Kolkata", ("11:45 AM", "GMT+5:30")), ("Kolkata time", ("11:45 AM", "GMT+5:30")),
        ("Regina time", ("12:15 AM", "CST")), ("midnight in Tokyo", ("3:00 PM", "Your time")),
        ("Christmas Day", ("December 25", "Friday")), ("Jan 5", ("January 5", "Monday")),
        ("5 May", ("May 5", "Tuesday")),
        ("workdays until 1 Jan 2026", ("-232 workdays", "Thursday, January 1")),
        ("days until 1 Jan 2026", ("-324 days", "Thursday, January 1")),
        ("days until Feb 29", ("465 days", "Tuesday, February 29, 2028")),
        ("days until 29 Feb", ("465 days", "Tuesday, February 29, 2028")),
        ("days since Feb 29", ("996 days", "Thursday, February 29, 2024"))
    ]

    static let numbers: [(String, String)] = [
        ("unix", "1795241700"), ("unix time", "1795241700"), ("now to unix", "1795241700"),
        ("now in unix", "1795241700"), ("now to timestamp", "1795241700"), ("Dec 25 to unix", "1798156800"),
        ("2026-12-25 in unix", "1798156800"), ("25 Dec to unix", "1798156800"), ("25 Dec to timestamp", "1798156800")
    ]

    static let searches = [
        "Tokyo", "London", "Baku", "New York", "PST", "Paris photos", "Tokyo Drift.mp4", "London Bridge", "time",
        "friday", "1700000000", "Time Machine", "Clock", "World Clock", "next", "May", "March 2024 report",
        "Unix Executable", "Christmas playlist", "3 days", "in 3", "3pm London in", "time in Atlantis", "Feb 30",
        "13pm", "25:00 GMT to JST", "days until", "workdays", "Notes 2026-12", "Final Cut Pro", "Day One",
        "Christmas time", "Easter time", "Christmas", "Noon", "Midnight", "May 5", "June 5", "December 25",
        "Center time", "Troll time", "Nome time", "Jersey time", "Casey time", "Calcutta time"
    ]

    @Test(arguments: answers) func answersWithNote(query: String, expected: (answer: String, note: String)) {
        let result = Self.evaluate(query)
        #expect(result?.answer == expected.answer)
        #expect(result?.note == expected.note)
    }

    @Test(arguments: numbers) func evaluatesTo(query: String, answer: String) {
        #expect(Self.evaluate(query)?.answer == answer)
    }

    @Test(arguments: searches) func staysASearch(query: String) {
        #expect(Self.evaluate(query) == nil)
    }

    @Test func followsDaylightSavingTimeOfEachPlace() {
        // October 28, 2026: London is back on GMT, New York still on daylight time.
        let october = Date(timeIntervalSince1970: 1_793_188_800)
        #expect(Self.evaluate("3pm London in New York", now: october)?.answer == "11:00 AM")
        #expect(Self.evaluate("time in New York", now: october)?.note == "EDT")
        // A day across New York's change on November 1 is a calendar day, not 24 hours.
        let newYork = TimeZone(identifier: "America/New_York")!
        let halloweenNoon = Date(timeIntervalSince1970: 1_793_462_400)
        #expect(Self.evaluate("now + 1 day", now: halloweenNoon, in: newYork)?.answer == "November 1, 2026 at 12:00 PM")
    }

    @Test func writesTimesInTheLocaleClock() {
        let british = Locale(identifier: "en_GB")
        #expect(Self.evaluate("time in Tokyo", locale: british)?.answer == "15:15")
        #expect(Self.evaluate("Dec 25", locale: british)?.answer == "25 December")
        #expect(Self.evaluate("in 3 weeks", locale: british)?.answer == "12 December 2026 at 06:15")
        #expect(Self.evaluate("now", locale: british)?.answer == "06:15")
    }

    @Test func readsTheGivenTimeZone() {
        let baku = TimeZone(identifier: "Asia/Baku")!
        #expect(Self.evaluate("now", in: baku)?.answer == "10:15 AM")
        #expect(Self.evaluate("time in Baku", in: baku)?.note == "Your time")
        #expect(Self.evaluate("5pm London", in: baku)?.answer == "9:00 PM")
        // London kept summer time all through 1970, so its midnight on January 1 was an hour before the epoch.
        #expect(Self.evaluate("1 Jan 1970 to unix", in: TimeZone(identifier: "UTC")!)?.answer == "0")
        #expect(Self.evaluate("1 Jan 1970 to unix")?.answer == "-3600")
    }

    @Test func copyAnswerCopiesTheAnswerWithoutItsNote() {
        #expect(Self.evaluate("time in Tokyo")?.copyableAnswer == "3:15 PM")
    }

    /// A date answer writes two strings through ICU and does calendar math, about 10 µs in a debug build, so this
    /// budget is twice the one for numbers. Searches and units keep theirs: `CalculatorFormsTests` runs this file's
    /// searches under 100 ms.
    @Test func tenThousandDateEvaluationsTakeUnder200Milliseconds() {
        let fixture = Self.answers.map(\.0) + Self.numbers.map(\.0) + Self.searches
        let queries = (0..<10_000).map { fixture[$0 % fixture.count] }
        var evaluated = 0
        // The fastest of three runs, because other tests and host load only ever add time to one run.
        let elapsed = (0..<3).map { _ in
            ContinuousClock().measure {
                evaluated = 0
                for query in queries where Self.evaluate(query) != nil { evaluated += 1 }
            }
        }.min()!
        print("Calculator dates: 10,000 evaluations in \(elapsed)")
        #expect(evaluated > 0)
        #expect(elapsed < .milliseconds(200))
    }
}
