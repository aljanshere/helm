import Foundation

/// UTC RFC3339 with 9 fractional digits (`YYYY-MM-DDTHH:MM:SS.nnnnnnnnnZ`); fixed width, so it sorts lexicographically.
public enum NoteDate {
    public static func now() -> String {
        let nanos = clock_gettime_nsec_np(CLOCK_REALTIME)
        return format(seconds: Int(nanos / 1_000_000_000), nanos: Int(nanos % 1_000_000_000))
    }

    /// max(now, prev + 1ns): a row's updated_at strictly increases even if the clock does not.
    public static func step(after prev: String) -> String {
        guard case let (seconds, nanos)? = parse(prev) else {
            preconditionFailure("timestamps are written by NoteDate.now(): \(prev)")
        }
        let next = nanos == 999_999_999
            ? format(seconds: seconds + 1, nanos: 0)
            : format(seconds: seconds, nanos: nanos + 1)
        return max(now(), next)
    }

    /// Parses only the fixed-width form produced by `format`.
    public static func parse(_ string: String) -> (seconds: Int, nanos: Int)? {
        guard string.utf8.count == 30,
              let date = try? Date(String(string.prefix(19)) + "Z", strategy: .iso8601),
              let nanos = Int(string.dropFirst(20).prefix(9))
        else { return nil }
        return (Int(date.timeIntervalSince1970), nanos)
    }

    public static func format(seconds: Int, nanos: Int) -> String {
        var time = time_t(seconds)
        var parts = tm()
        gmtime_r(&time, &parts)
        return String(
            format: "%04d-%02d-%02dT%02d:%02d:%02d.%09ldZ",
            parts.tm_year + 1900, parts.tm_mon + 1, parts.tm_mday,
            parts.tm_hour, parts.tm_min, parts.tm_sec, nanos
        )
    }
}
