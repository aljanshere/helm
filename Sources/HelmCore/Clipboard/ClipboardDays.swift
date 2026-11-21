import Foundation

public enum ClipboardDays {
    /// Splits entries into days by when each was last copied. The list comes newest first, so each day is one run.
    public static func group(
        _ entries: [ClipboardEntry], calendar: Calendar = .current
    ) -> [(day: Date, entries: [ClipboardEntry])] {
        var days: [(day: Date, entries: [ClipboardEntry])] = []
        for entry in entries {
            let day = calendar.startOfDay(for: entry.lastCopiedAt)
            if days.last?.day == day {
                days[days.count - 1].entries.append(entry)
            } else {
                days.append((day, [entry]))
            }
        }
        return days
    }
}
