import Foundation

enum Units {
    /// Converts `<number> <unit> in|to <unit>`. Returns nil when the query is not that shape or names an unknown unit.
    static func convert(_ query: String) -> CalcResult? {
        guard let conversion = Conversion(query), let target = unit(named: conversion.target),
              let unit = unit(named: conversion.source) else { return nil }
        // Built-in units are private subclasses, so compare families by base unit, not by dynamic type.
        guard type(of: unit).baseUnit() == type(of: target).baseUnit() else { return .error(.incompatibleUnits) }
        let converted = Measurement(value: conversion.value, unit: unit).converted(to: target).value
        guard converted.isFinite else { return .error(.overflow) }
        return .quantity(converted, symbol: target.symbol)
    }

    private static func unit(named name: Substring) -> Dimension? {
        bits[String(name)] ?? units[name.lowercased()]
    }

    /// A lowercase `b` means bits, so `Mb` is megabits while `MB` and `mb` stay megabytes.
    private static let bits: [String: Dimension] = [
        "Kb": UnitInformationStorage.kilobits, "Mb": UnitInformationStorage.megabits,
        "Gb": UnitInformationStorage.gigabits, "Tb": UnitInformationStorage.terabits
    ]

    /// Custom linear units replace Foundation units whose coefficients are rounded to six digits,
    /// so `10 m/s to kmh` reads 36 and not 35.9999712.
    private static let units: [String: Dimension] = {
        let families: [(Dimension, [String])] = [
            (UnitLength.meters, ["m", "meter", "meters", "metre", "metres"]),
            (UnitLength.kilometers, ["km", "kilometer", "kilometers", "kilometre", "kilometres"]),
            (UnitLength.centimeters, ["cm", "centimeter", "centimeters"]),
            (UnitLength.millimeters, ["mm", "millimeter", "millimeters"]),
            (UnitLength.miles, ["mi", "mile", "miles"]),
            (UnitLength.yards, ["yd", "yard", "yards"]),
            (UnitLength.feet, ["ft", "foot", "feet"]),
            (UnitLength.inches, ["in", "inch", "inches"]),
            (UnitMass.kilograms, ["kg", "kilogram", "kilograms"]),
            (UnitMass.grams, ["g", "gram", "grams"]),
            (UnitMass.milligrams, ["mg", "milligram", "milligrams"]),
            (linear(UnitMass.self, "lb", 0.45359237), ["lb", "lbs", "pound", "pounds"]),
            (linear(UnitMass.self, "oz", 0.028349523125), ["oz", "ounce", "ounces"]),
            (linear(UnitMass.self, "st", 6.35029318), ["st", "stone", "stones"]),
            (UnitVolume.liters, ["l", "liter", "liters", "litre", "litres"]),
            (UnitVolume.milliliters, ["ml", "milliliter", "milliliters", "millilitre", "millilitres"]),
            (linear(UnitVolume.self, "gal", 3.785411784), ["gal", "gallon", "gallons"]),
            (linear(UnitVolume.self, "qt", 0.946352946), ["qt", "quart", "quarts"]),
            (linear(UnitVolume.self, "pt", 0.473176473), ["pt", "pint", "pints"]),
            (UnitVolume.cups, ["cup", "cups"]),
            (linear(UnitVolume.self, "fl oz", 0.0295735295625), ["floz"]),
            (linear(UnitVolume.self, "tbsp", 0.01478676478125), ["tbsp", "tablespoon", "tablespoons"]),
            (linear(UnitVolume.self, "tsp", 0.00492892159375), ["tsp", "teaspoon", "teaspoons"]),
            (UnitTemperature.celsius, ["c", "celsius"]),
            (UnitTemperature.fahrenheit, ["f", "fahrenheit"]),
            (UnitTemperature.kelvin, ["k", "kelvin"]),
            (linear(UnitSpeed.self, "km/h", 1 / 3.6), ["kmh", "km/h", "kph"]),
            (UnitSpeed.milesPerHour, ["mph"]),
            (UnitSpeed.metersPerSecond, ["m/s", "mps"]),
            (linear(UnitSpeed.self, "kn", 1852.0 / 3600), ["kn", "knot", "knots"]),
            (UnitArea.squareMeters, ["m2", "sqm"]),
            (UnitArea.squareKilometers, ["km2"]),
            (UnitArea.squareFeet, ["ft2", "sqft"]),
            (UnitArea.squareMiles, ["mi2"]),
            (UnitArea.acres, ["acre", "acres"]),
            (UnitArea.hectares, ["ha", "hectare", "hectares"]),
            (UnitDuration.milliseconds, ["ms", "millisecond", "milliseconds"]),
            (UnitDuration.seconds, ["s", "sec", "second", "seconds"]),
            (UnitDuration.minutes, ["min", "minute", "minutes"]),
            (UnitDuration.hours, ["h", "hr", "hour", "hours"]),
            (linear(UnitDuration.self, "d", 86_400), ["d", "day", "days"]),
            (linear(UnitDuration.self, "wk", 604_800), ["w", "wk", "week", "weeks"]),
            (UnitInformationStorage.bits, ["bit", "bits"]),
            (UnitInformationStorage.bytes, ["byte", "bytes"]),
            (UnitInformationStorage.kilobytes, ["kb"]),
            (UnitInformationStorage.megabytes, ["mb"]),
            (UnitInformationStorage.gigabytes, ["gb"]),
            (UnitInformationStorage.terabytes, ["tb"]),
            (UnitInformationStorage.kibibytes, ["kib"]),
            (UnitInformationStorage.mebibytes, ["mib"]),
            (UnitInformationStorage.gibibytes, ["gib"]),
            (UnitInformationStorage.tebibytes, ["tib"]),
            (UnitInformationStorage.megabits, ["mbit"]),
            (UnitInformationStorage.gigabits, ["gbit"])
        ]
        return Dictionary(uniqueKeysWithValues: families.flatMap { unit, names in names.map { ($0, unit) } })
    }()

    private static func linear<Family: Dimension>(_: Family.Type, _ symbol: String, _ coefficient: Double)
        -> Dimension {
        Family(symbol: symbol, converter: UnitConverterLinear(coefficient: coefficient))
    }
}

/// `<number> <name> in|to <name>`, shared by units and currencies.
struct Conversion {
    let value: Double
    let source: Substring
    let target: Substring

    init?(_ query: String) {
        guard let first = query.utf8.first, first == UInt8(ascii: "-") || first == UInt8(ascii: ".")
            || (first >= 48 && first <= 57) else { return nil }
        let words = query.split(whereSeparator: \.isWhitespace)
        guard words.count == 3 || words.count == 4, ["in", "to"].contains(words[words.count - 2].lowercased())
        else { return nil }
        let source = words[0..<words.count - 2].joined()
        let bytes = Array(source.utf8)
        guard let digitsEnd = bytes.firstIndex(where: { !"-.0123456789".utf8.contains($0) }) else { return nil }
        let nameOffset = Lexer.exponentEnd(bytes, from: digitsEnd)
        guard nameOffset < bytes.count else { return nil }
        let nameStart = source.utf8.index(source.startIndex, offsetBy: nameOffset)
        guard let value = Double(source[..<nameStart]) else { return nil }
        self.value = value
        self.source = Substring(source[nameStart...])
        target = words[words.count - 1]
    }
}
