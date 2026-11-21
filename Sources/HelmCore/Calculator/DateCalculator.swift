import Foundation

/// Time zones, dates, and Unix time: `time in Tokyo`, `3pm London in Baku`, `today + 3 weeks`, `days until 1 Jan`,
/// `1700000000 to date`. Every sentence reads `now`, `timeZone`, and `locale` from its caller, never the system.
struct DateCalculator {
    private let tokens: [DateToken]
    private var position = 0
    private let now: Date
    private let calendar: Calendar
    private lazy var today = calendar.startOfDay(for: now)

    static func evaluate(_ query: String, now: Date, timeZone: TimeZone, locale: Locale) -> CalcResult? {
        guard let tokens = DateToken.tokens(query), tokens.first == .word("in") || tokens.contains(where: \.isAnchor)
        else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        var parser = DateCalculator(tokens: tokens, now: now, calendar: calendar)
        for form in forms {
            parser.position = 0
            guard let answer = form(&parser), parser.position == tokens.count else { continue }
            return DateWriter(now: now, calendar: calendar, locale: locale).written(answer)
        }
        return nil
    }

    private init(tokens: [DateToken], now: Date, calendar: Calendar) {
        self.tokens = tokens
        self.now = now
        self.calendar = calendar
    }

    private static let forms: [@Sendable (inout DateCalculator) -> DateAnswer?] = [
        { $0.timeInPlace() }, { $0.clockConversion() }, { $0.unix() }, { $0.dayCount() }, { $0.workdays() },
        { $0.relative() }, { $0.dateArithmetic() }
    ]

    // MARK: Sentences

    /// `time in Tokyo`, `Tokyo time`, `now in New York`, `now`.
    private mutating func timeInPlace() -> DateAnswer? {
        if take("time") {
            guard take("in"), let zone = place() else { return nil }
            return .clock(now, zone, .zone)
        }
        if take("now") {
            guard take("in") || take("to") else {
                return .clock(now, calendar.timeZone, .date)
            }
            guard let zone = place() else { return nil }
            return .clock(now, zone, .zonedDate)
        }
        guard tokens.last == .word("time"), let zone = place(), take("time") else { return nil }
        return .clock(now, zone, .zone)
    }

    /// `3pm London in Baku`, `10:30 PST to CET`: a clock time read in one zone and shown in another. `3pm Tokyo` and
    /// `3pm in Tokyo` read 3 pm in Tokyo and show it here; `5pm` alone is 5 pm here.
    private mutating func clockConversion() -> DateAnswer? {
        // `noon` and `midnight` alone are searches; `midnight in Tokyo` is a time.
        guard tokens != [.word("noon")], tokens != [.word("midnight")], let (hour, minute) = clockTime() else {
            return nil
        }
        _ = take("in")
        let source = place() ?? calendar.timeZone
        _ = take("time")
        var target = calendar.timeZone
        if take("in") || take("to") {
            guard let zone = place() else { return nil }
            target = zone
        }
        // The clock falls on today's local date, even where that date has not begun yet.
        var components = calendar.dateComponents([.year, .month, .day], from: now)
        (components.hour, components.minute, components.timeZone) = (hour, minute, source)
        guard let date = calendar.date(from: components) else { return nil }
        guard source != calendar.timeZone || target != calendar.timeZone else {
            return .clock(date, target, .date)
        }
        return .clock(date, target, .zonedDate)
    }

    /// `unix`, `now to unix`, `Dec 25 to unix`, `1700000000 to date`, `fromunix(1700000000)`.
    private mutating func unix() -> DateAnswer? {
        if take("unix") {
            _ = take("time") || take("timestamp")
            return .unix(now)
        }
        if take("fromunix") {
            let parenthesized = take(.leftParen)
            guard case .number(let seconds)? = next() else { return nil }
            guard !parenthesized || take(.rightParen) else { return nil }
            return timestamp(seconds)
        }
        if case .number(let seconds)? = peek(), tokens.last == .word("date") {
            position += 1
            guard take("to") || take("in") || take("as"), take("date") else { return nil }
            return timestamp(seconds)
        }
        guard tokens.last == .word("unix") || tokens.last == .word("timestamp"), let (date, _) = moment(),
              take("to") || take("in") || take("as"), take("unix") || take("timestamp") else { return nil }
        return .unix(date)
    }

    /// `days until 1 Jan`, `days since Jan 5`, `days between Jan 5 and Dec 25`. A date with no year is the next one
    /// for `until` and the last one for `since`.
    private mutating func dayCount() -> DateAnswer? {
        guard take("days") else { return nil }
        if take("between") {
            guard let first = date(rolling: .none), take("and"), let last = date(rolling: .none) else { return nil }
            return .count(abs(days(from: first, to: last)), "day", last)
        }
        if take("until") || take("till") || take("to") {
            guard let date = date(rolling: .forward) else { return nil }
            return .count(days(from: today, to: date), "day", date)
        }
        guard take("since") || take("from"), let date = date(rolling: .backward) else { return nil }
        return .count(days(from: date, to: today), "day", date)
    }

    /// `workdays until Dec 25`, `workdays between 1 Dec and 25 Dec`: Monday to Friday from the first day up to,
    /// not including, the last. Like `days until`, a past date counts down: `-232 workdays`.
    private mutating func workdays() -> DateAnswer? {
        guard take("workdays") || take("weekdays") || (take("business") || take("working")) && take("days") else {
            return nil
        }
        let start: Date
        let end: Date
        var sign = 1
        if take("until") || take("till") || take("to") {
            guard let date = date(rolling: .forward) else { return nil }
            (start, end, sign) = (today, date, date < today ? -1 : 1)
        } else if take("between") || take("from") {
            guard let first = date(rolling: .none), take("and") || take("to"), let last = date(rolling: .none) else {
                return nil
            }
            (start, end) = (first, last)
        } else {
            return nil
        }
        let span = abs(days(from: start, to: end))
        let from = min(start, end)
        // Whole weeks hold five workdays each; only the days past them need a weekday check.
        var count = span / 7 * 5
        for offset in span / 7 * 7..<span {
            guard let day = calendar.date(byAdding: .day, value: offset, to: from) else { return nil }
            if !calendar.isDateInWeekend(day) { count += 1 }
        }
        return .count(sign * count, "workday", end)
    }

    /// `in 3 weeks` and `3 weeks from now` keep the time of day; `3 days ago` is a date.
    private mutating func relative() -> DateAnswer? {
        if take("in") {
            guard let duration = duration(), let date = shifted(now, by: duration, sign: 1) else { return nil }
            return .moment(date)
        }
        guard let duration = duration() else { return nil }
        if take("ago") {
            guard let date = shifted(now, by: duration, sign: -1) else { return nil }
            return duration.hasTimeOfDay ? .moment(date) : .day(date)
        }
        if take("later") {
            guard let date = shifted(now, by: duration, sign: 1) else { return nil }
            return .moment(date)
        }
        // `3 weeks from now` keeps the time of day; `3 weeks from today` is a date.
        guard take("from"), let (start, hasTime) = moment(), let date = shifted(start, by: duration, sign: 1) else {
            return nil
        }
        return hasTime || duration.hasTimeOfDay ? .moment(date) : .day(date)
    }

    /// `today`, `next Friday`, `Dec 25 2026 + 10 days`, and `Jan 5 - Dec 25`, the span between two dates.
    private mutating func dateArithmetic() -> DateAnswer? {
        guard var (date, hasTime) = moment() else { return nil }
        // `Christmas`, `May 5`, and `December 25` alone read as searches; `Christmas Day` and `Dec 25` are dates.
        if position == tokens.count, case .word(let first) = tokens[0],
           tokens == [.word("christmas")] || Self.monthNames.contains(first) {
            return nil
        }
        if peek() == .minus {
            let start = position
            position += 1
            if let other = self.date(rolling: .none), position == tokens.count {
                return .span(date, other)
            }
            position = start
        }
        // `today in 3 weeks` is `today + 3 weeks`.
        while let sign = take(.plus) || take("in") ? 1 : take(.minus) ? -1 : nil {
            guard let duration = duration(), let shifted = shifted(date, by: duration, sign: sign) else { return nil }
            date = shifted
            hasTime = hasTime || duration.hasTimeOfDay
        }
        return hasTime ? .moment(date) : .day(date)
    }

}

/// The parts sentences are built from: dates, clocks, places, and durations.
extension DateCalculator {
    private enum Rolling { case none, forward, backward }

    /// A date or the current moment, and whether its time of day matters.
    private mutating func moment() -> (Date, Bool)? {
        if take("now") { return (now, true) }
        return date(rolling: .none).map { ($0, false) }
    }

    private mutating func date(rolling: Rolling) -> Date? {
        let start = position
        var found: Date?
        switch next() {
        case .word(let name)? where Self.months[name] != nil:
            if case .number(let day)? = next() {
                found = calendarDate(month: Self.months[name]!, day: day, year: year(), rolling: rolling)
            }
        case .word(let name)?:
            found = namedDay(name, rolling: rolling)
        case .number(let day)?:
            if case .word(let name)? = next(), let month = Self.months[name] {
                found = calendarDate(month: month, day: day, year: year(), rolling: rolling)
            }
        case .isoDate(let year, let month, let day)?:
            found = calendarDate(month: month, day: Double(day), year: year, rolling: .none)
        default:
            break
        }
        if found == nil { position = start }
        return found
    }

    /// `today`, `tomorrow`, `next Friday`, `last Monday`, `next week`, `Christmas`.
    private mutating func namedDay(_ name: String, rolling: Rolling) -> Date? {
        switch name {
        case "today": return today
        case "tomorrow": return calendar.date(byAdding: .day, value: 1, to: today)
        case "yesterday": return calendar.date(byAdding: .day, value: -1, to: today)
        case "christmas":
            _ = take("day")
            return calendarDate(month: 12, day: 25, year: year(), rolling: rolling)
        case "next" where take("week"): return calendar.date(byAdding: .day, value: 7, to: today)
        case "next", "last", "this":
            guard case .word(let day)? = next(), let weekday = Self.weekdays[day] else { return nil }
            return calendar.nextDate(
                after: today, matching: DateComponents(weekday: weekday), matchingPolicy: .nextTime,
                direction: name == "last" ? .backward : .forward
            )
        default: return nil
        }
    }

    private mutating func year() -> Int? {
        guard case .number(let value)? = peek(), value >= 1000, value < 10_000, value == value.rounded() else {
            return nil
        }
        position += 1
        return Int(value)
    }

    private mutating func calendarDate(month: Int, day: Double, year: Int?, rolling: Rolling) -> Date? {
        guard day == day.rounded(), day >= 1, day <= 31 else { return nil }
        let thisYear = calendar.component(.year, from: now)
        // With no year, `until` takes the next such date and `since` the last one; the next `Feb 29` can be 4 years
        // away, and 8 years covers the gap across 2100.
        let years: [Int] = switch (year, rolling) {
        case (let year?, _): [year]
        case (nil, .none): [thisYear]
        case (nil, .forward): Array(thisYear...thisYear + 8)
        case (nil, .backward): Array((thisYear - 8...thisYear).reversed())
        }
        for candidate in years {
            let components = DateComponents(year: candidate, month: month, day: Int(day))
            // Reject `Feb 31` instead of letting the calendar move it into March.
            guard components.isValidDate(in: calendar), let date = calendar.date(from: components) else { continue }
            if year == nil, rolling == .forward && date < today || rolling == .backward && date > today { continue }
            return date
        }
        return nil
    }

    /// `3pm`, `3 pm`, `10:30`, `10:30 am`, `noon`. A bare number is no clock.
    private mutating func clockTime() -> (Int, Int)? {
        let start = position
        var hour: Int
        var minute = 0
        switch next() {
        case .word("noon")?:
            return (12, 0)
        case .word("midnight")?:
            return (0, 0)
        case .clock(let clockHour, let clockMinute)?:
            (hour, minute) = (clockHour, clockMinute)
        case .number(let value)? where value == value.rounded() && value >= 1 && value <= 12
            && (peek() == .word("am") || peek() == .word("pm")):
            hour = Int(value)
        default:
            position = start
            return nil
        }
        if take("am") || take("pm") {
            guard hour >= 1, hour <= 12 else { position = start; return nil }
            hour = hour % 12 + (tokens[position - 1] == .word("pm") ? 12 : 0)
        }
        return (hour, minute)
    }

    /// The longest city or abbreviation at the cursor: `new york` before `york`.
    private mutating func place() -> TimeZone? {
        for length in stride(from: min(Places.maxWords, tokens.count - position), through: 1, by: -1) {
            let words = tokens[position..<position + length].compactMap(\.word)
            guard words.count == length, let zone = Places.timeZone(named: words.joined(separator: " ")) else {
                continue
            }
            position += length
            return zone
        }
        return nil
    }

    /// `3 weeks`, `1 day 3 hours`. Calendar units, so a day across a DST change stays one day.
    private mutating func duration() -> DateComponents? {
        var components = DateComponents()
        var found = false
        while case .number(let value)? = peek(), value == value.rounded(), value < 1e6,
              case .word(let name)? = token(at: position + 1), let component = Self.durationUnits[name] {
            position += 2
            components.setValue((components.value(for: component) ?? 0) + Int(value), for: component)
            found = true
        }
        return found ? components : nil
    }

    private func shifted(_ date: Date, by duration: DateComponents, sign: Int) -> Date? {
        var signed = DateComponents()
        for unit in [Calendar.Component.second, .minute, .hour, .day, .weekOfYear, .month, .year] {
            if let value = duration.value(for: unit) { signed.setValue(sign * value, for: unit) }
        }
        return calendar.date(byAdding: signed, to: date)
    }

    private func timestamp(_ seconds: Double) -> DateAnswer? {
        guard abs(seconds) < 1e11 else { return nil }
        return .moment(Date(timeIntervalSince1970: seconds))
    }

    private func days(from start: Date, to end: Date) -> Int {
        calendar.dateComponents([.day], from: start, to: end).day ?? 0
    }
    // MARK: Cursor

    private func token(at index: Int) -> DateToken? { index < tokens.count ? tokens[index] : nil }

    private func peek() -> DateToken? { token(at: position) }

    private mutating func next() -> DateToken? {
        defer { position += 1 }
        return token(at: position)
    }

    private mutating func take(_ word: String) -> Bool { take(.word(word)) }

    private mutating func take(_ token: DateToken) -> Bool {
        guard peek() == token else { return false }
        position += 1
        return true
    }

    // MARK: Words

    private static let weekdays: [String: Int] = [
        "sunday": 1, "sun": 1, "monday": 2, "mon": 2, "tuesday": 3, "tue": 3, "tues": 3, "wednesday": 4, "wed": 4,
        "thursday": 5, "thu": 5, "thurs": 5, "friday": 6, "fri": 6, "saturday": 7, "sat": 7
    ]

    static func isMonth(_ word: String) -> Bool { months[word] != nil }

    private static let monthNames: Set = [
        "january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november",
        "december"
    ]

    private static let months: [String: Int] = [
        "january": 1, "jan": 1, "february": 2, "feb": 2, "march": 3, "mar": 3, "april": 4, "apr": 4, "may": 5,
        "june": 6, "jun": 6, "july": 7, "jul": 7, "august": 8, "aug": 8, "september": 9, "sep": 9, "sept": 9,
        "october": 10, "oct": 10, "november": 11, "nov": 11, "december": 12, "dec": 12
    ]

    private static let durationUnits: [String: Calendar.Component] = [
        "s": .second, "sec": .second, "secs": .second, "second": .second, "seconds": .second,
        "min": .minute, "mins": .minute, "minute": .minute, "minutes": .minute,
        "h": .hour, "hr": .hour, "hrs": .hour, "hour": .hour, "hours": .hour,
        "d": .day, "day": .day, "days": .day, "w": .weekOfYear, "wk": .weekOfYear, "wks": .weekOfYear,
        "week": .weekOfYear, "weeks": .weekOfYear, "mo": .month, "month": .month, "months": .month,
        "y": .year, "yr": .year, "yrs": .year, "year": .year, "years": .year
    ]
}

extension DateComponents {
    fileprivate var hasTimeOfDay: Bool { hour != nil || minute != nil || second != nil }
}
