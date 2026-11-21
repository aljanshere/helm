import Foundation

/// City names and time zone abbreviations, lowercased, to the time zone they name.
enum Places {
    /// The longest place name, in words: `rio de janeiro`.
    static let maxWords = 3

    static func timeZone(named name: String) -> TimeZone? {
        guard let identifier = identifiers[name] else { return nil }
        return TimeZone(identifier: identifier)
    }

    /// Every region identifier gives its city (`America/New_York` → `new york`). Abbreviations such as `pst` follow
    /// the region, so `pst` in July reads Pacific daylight time. A few large cities have no identifier of their own.
    private static let identifiers: [String: String] = {
        let regions: Set = [
            "Africa", "America", "Antarctica", "Asia", "Atlantic", "Australia", "Europe", "Indian", "Pacific"
        ]
        var names: [String: String] = [:]
        for identifier in TimeZone.knownTimeZoneIdentifiers {
            let parts = identifier.split(separator: "/")
            guard parts.count > 1, regions.contains(String(parts[0])) else { continue }
            names[parts.last!.replacingOccurrences(of: "_", with: " ").lowercased()] = identifier
        }
        for (abbreviation, identifier) in TimeZone.abbreviationDictionary {
            names[abbreviation.lowercased()] = identifier
        }
        return names.merging(aliases) { _, alias in alias }
    }()

    private static let aliases: [String: String] = [
        "utc": "UTC", "gmt": "GMT",
        "san francisco": "America/Los_Angeles", "seattle": "America/Los_Angeles", "las vegas": "America/Los_Angeles",
        "washington": "America/New_York", "boston": "America/New_York", "miami": "America/New_York",
        "atlanta": "America/New_York", "philadelphia": "America/New_York", "dallas": "America/Chicago",
        "houston": "America/Chicago", "austin": "America/Chicago", "san diego": "America/Los_Angeles",
        "montreal": "America/Toronto", "rio de janeiro": "America/Sao_Paulo", "beijing": "Asia/Shanghai",
        "shenzhen": "Asia/Shanghai", "delhi": "Asia/Kolkata", "new delhi": "Asia/Kolkata", "mumbai": "Asia/Kolkata",
        "bangalore": "Asia/Kolkata", "osaka": "Asia/Tokyo", "kyoto": "Asia/Tokyo", "abu dhabi": "Asia/Dubai",
        "hanoi": "Asia/Bangkok", "munich": "Europe/Berlin", "frankfurt": "Europe/Berlin", "hamburg": "Europe/Berlin",
        "milan": "Europe/Rome", "barcelona": "Europe/Madrid", "geneva": "Europe/Zurich",
        "st petersburg": "Europe/Moscow", "saint petersburg": "Europe/Moscow", "edinburgh": "Europe/London",
        "manchester": "Europe/London", "tel aviv": "Asia/Jerusalem"
    ]
}
