import Foundation

/// What a date sentence found, written only once the whole query is read.
enum DateAnswer {
    case clock(Date, TimeZone, ClockNote)
    /// `December 25` over `Friday`.
    case day(Date)
    /// `December 12, 2026 at 6:15 AM` over `Saturday`.
    case moment(Date)
    /// `41 days` over the date it counts to.
    case count(Int, String, Date)
    /// `Jan 5 - Dec 25`: the span between the dates, over the second one.
    case span(Date, Date)
    case unix(Date)

    enum ClockNote {
        /// `GMT+9`.
        case zone
        /// `November 21 at 7:00 PM GMT+4`.
        case zonedDate
        /// `Saturday, November 21`.
        case date
    }
}

/// Writes a `DateAnswer` in the user's locale, which decides the clock (`3:15 PM` or `15:15`) and the date order.
struct DateWriter {
    let now: Date
    let calendar: Calendar
    let locale: Locale

    func written(_ answer: DateAnswer) -> CalcResult {
        switch answer {
        case .clock(let date, let zone, .zone): .dateTime(clock(date, in: zone), note: zoneLabel(zone))
        case .clock(let date, let zone, .zonedDate): .dateTime(clock(date, in: zone), note: zonedDate(date, in: zone))
        case .clock(let date, let zone, .date): .dateTime(clock(date, in: zone), note: fullDate(date))
        case .day(let date):
            .dateTime(date.formatted(isThisYear(date) ? style().month(.wide).day() : style().year().month(.wide).day()),
                      note: weekday(date))
        case .moment(let date): .dateTime(dateAndTime(date), note: weekday(date))
        case .count(let value, let unit, let date): .dateTime(Self.count(value, unit), note: fullDate(date))
        case .span(let first, let second):
            .dateTime(span(from: min(first, second), to: max(first, second)), note: fullDate(second))
        case .unix(let date): .number(date.timeIntervalSince1970.rounded(.down))
        }
    }

    /// `11 months 2 weeks 6 days`.
    private func span(from start: Date, to end: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: start, to: end)
        let days = parts.day ?? 0
        let counts = [(parts.year ?? 0, "year"), (parts.month ?? 0, "month"), (days / 7, "week"), (days % 7, "day")]
        let text = counts.filter { $0.0 > 0 }.map { Self.count($0.0, $0.1) }.joined(separator: " ")
        return text.isEmpty ? Self.count(0, "day") : text
    }

    private static func count(_ value: Int, _ unit: String) -> String {
        "\(value) \(unit)\(abs(value) == 1 ? "" : "s")"
    }

    private func style(_ zone: TimeZone? = nil) -> Date.FormatStyle {
        Date.FormatStyle(locale: locale, calendar: calendar, timeZone: zone ?? calendar.timeZone)
    }

    /// ICU puts a narrow no-break space before AM and PM; a plain space pastes cleanly everywhere.
    private static func plain(_ text: String) -> String { text.replacing("\u{202F}", with: " ") }

    private func clock(_ date: Date, in zone: TimeZone) -> String {
        Self.plain(date.formatted(style(zone).hour().minute()))
    }

    /// `GMT+9`, or `Your time` when the place keeps the local time.
    private func zoneLabel(_ zone: TimeZone) -> String {
        guard zone.secondsFromGMT(for: now) != calendar.timeZone.secondsFromGMT(for: now) else { return "Your time" }
        return now.formatted(style(zone).timeZone(.specificName(.short)))
    }

    /// `November 21 at 7:00 PM GMT+4`.
    private func zonedDate(_ date: Date, in zone: TimeZone) -> String {
        guard zone.secondsFromGMT(for: date) != calendar.timeZone.secondsFromGMT(for: date) else { return "Your time" }
        let format = style(zone).month(.wide).day().hour().minute().timeZone(.specificName(.short))
        return Self.plain(date.formatted(format))
    }

    /// `Friday, December 25`, with the year when it is not this year.
    private func fullDate(_ date: Date) -> String {
        let format = style().weekday(.wide).month(.wide).day()
        return date.formatted(isThisYear(date) ? format : format.year())
    }

    /// `December 12, 2026 at 6:15 AM`.
    private func dateAndTime(_ date: Date) -> String {
        let format = Date.FormatStyle(
            date: .long, time: .shortened, locale: locale, calendar: calendar, timeZone: calendar.timeZone
        )
        return Self.plain(date.formatted(format))
    }

    private func weekday(_ date: Date) -> String { date.formatted(style().weekday(.wide)) }

    private func isThisYear(_ date: Date) -> Bool { calendar.isDate(date, equalTo: now, toGranularity: .year) }
}
