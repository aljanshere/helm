import Foundation

/// The quantity a unit measures. Only units of one kind convert into each other.
enum UnitKind: Hashable, Sendable {
    case length, area, volume, mass, temperature, speed, duration, data, dataRate, energy, pressure, power,
         frequency, angle
    /// `k`, `M`, `thousand`, `billion`: a bare multiplier, so `1.5k` is the number 1500.
    case scale
}

/// How a value in a unit maps to its kind's base unit (meter, kilogram, cubic meter, kelvin, bit, joule, ...).
enum UnitScale: Hashable, Sendable {
    case linear(Double)
    /// Screen units count pixels, and a pixel's length depends on the screen density: 96 per inch unless the
    /// query ends in `at <n> ppi`.
    case pixels(Double)
    /// Base value = value × factor + offset. Only temperatures have an offset.
    case affine(Double, offset: Double)
}

struct CalcUnit: Hashable, Sendable {
    let symbol: String
    let kind: UnitKind
    let scale: UnitScale

    static let inchesPerMeter = 1 / 0.0254

    func base(_ value: Double, ppi: Double) -> Double {
        switch scale {
        case .linear(let factor): value * factor
        case .pixels(let pixels): value * pixels / ppi / Self.inchesPerMeter
        case .affine(let factor, let offset): value * factor + offset
        }
    }

    func value(fromBase base: Double, ppi: Double) -> Double {
        switch scale {
        case .linear(let factor): base / factor
        case .pixels(let pixels): base * Self.inchesPerMeter * ppi / pixels
        case .affine(let factor, let offset): (base - offset) / factor
        }
    }

    /// `sq cm` and `cm2` are a length raised to 2, `cu ft` and `ft3` to 3. Screen units have no area.
    func raised(to power: Int) -> CalcUnit? {
        guard kind == .length, case .linear(let factor) = scale else { return nil }
        return CalcUnit(
            symbol: symbol + (power == 2 ? "²" : "³"), kind: power == 2 ? .area : .volume,
            scale: .linear(Foundation.pow(factor, Double(power)))
        )
    }
}

/// A conversion target that is a way of writing a number rather than a unit.
public enum NumberBase: Hashable, Sendable {
    case binary, octal, hexadecimal
}

enum NumberFormat: Hashable, Sendable {
    case base(NumberBase)
    case decimal
    case scientific
    /// A ratio written as a percent, the answer of `50 as a % of 100`.
    case percent
}

enum Units {
    /// Every unit a word can name, most likely first. `pt` is a pint next to volumes and a typographic point
    /// next to lengths, so a conversion takes the first pair of one kind.
    static func named(_ name: String) -> [CalcUnit]? {
        dataUnit(name) ?? exact[name] ?? caseless[name.lowercased()]
    }

    /// A prefixed size or rate: a capital B is bytes and a small b is bits, whatever the case of the prefix and
    /// of `ps` or `/s`. All lowercase, `mb` and `mb/s` are bytes as most people type them, while `mbps` is bits.
    private static func dataUnit(_ name: String) -> [CalcUnit]? {
        let letters = Array(name)
        guard letters.count >= 2, let factor = dataPrefixes[Character(letters[0].lowercased())],
              letters[1] == "b" || letters[1] == "B" else { return nil }
        let rest = String(letters.dropFirst(2)).lowercased()
        guard ["", "ps", "/s"].contains(rest) else { return nil }
        let bytes = letters[1] == "B" || (name == name.lowercased() && rest != "ps")
        let prefix = letters[0].lowercased() == "k" ? "k" : letters[0].uppercased()
        let symbol = prefix + (bytes ? "B" : "b") + (rest.isEmpty ? "" : bytes ? "/s" : "ps")
        return [unit(rest.isEmpty ? .data : .dataRate, symbol, factor * (bytes ? 8 : 1))]
    }

    private static let dataPrefixes: [Character: Double] = ["k": 1e3, "m": 1e6, "g": 1e9, "t": 1e12]

    static let inch = CalcUnit(symbol: "in", kind: .length, scale: .linear(0.0254))

    static let formats: [String: NumberFormat] = [
        "hex": .base(.hexadecimal), "hexadecimal": .base(.hexadecimal), "binary": .base(.binary),
        "bin": .base(.binary), "octal": .base(.octal), "oct": .base(.octal), "decimal": .decimal, "dec": .decimal,
        "sci": .scientific, "scientific": .scientific
    ]

    /// Names that keep their case: `B` is a byte, `M` is a million while `m` is a meter.
    private static let exact: [String: [CalcUnit]] = {
        let named: [(CalcUnit, [String])] = prefixed + [
            (unit(.data, "B", 8), ["B"]), (unit(.dataRate, "bps", 1), ["bps", "bit/s"]),
            (unit(.dataRate, "B/s", 8), ["B/s", "Bps"]), (unit(.scale, "", 1e6), ["M"])
        ]
        return Dictionary(uniqueKeysWithValues: named.flatMap { unit, names in names.map { ($0, [unit]) } })
    }()

    /// SI prefixes in their case-sensitive short form (`mW` and `MW`) and their long form (`kilowatts`).
    private static let prefixed: [(CalcUnit, [String])] = {
        let prefixes: [Character: (name: String, factor: Double)] = [
            "n": ("nano", 1e-9), "u": ("micro", 1e-6), "m": ("milli", 1e-3), "c": ("centi", 1e-2),
            "d": ("deci", 1e-1), "h": ("hecto", 1e2), "k": ("kilo", 1e3), "M": ("mega", 1e6),
            "G": ("giga", 1e9), "T": ("tera", 1e12)
        ]
        let bases = [
            SIBase(symbol: "m", kind: .length, factor: 1, names: ["meter", "meters", "metre", "metres"],
                   prefixes: "num"),
            SIBase(symbol: "g", kind: .mass, factor: 1e-3, names: ["gram", "grams"], prefixes: "um"),
            SIBase(symbol: "L", kind: .volume, factor: 1e-3, names: ["liter", "liters", "litre", "litres"],
                   prefixes: "mcd"),
            SIBase(symbol: "W", kind: .power, factor: 1, names: ["watt", "watts"], prefixes: "mkMGT"),
            SIBase(symbol: "J", kind: .energy, factor: 1, names: ["joule", "joules"], prefixes: "kMG"),
            SIBase(symbol: "Wh", kind: .energy, factor: 3600, names: ["watthour", "watthours"], prefixes: "kMGT"),
            SIBase(symbol: "Hz", kind: .frequency, factor: 1, names: ["hertz"], prefixes: "kMGT"),
            SIBase(symbol: "Pa", kind: .pressure, factor: 1, names: ["pascal", "pascals"], prefixes: "hkMG")
        ]
        return bases.flatMap { base in
            base.prefixes.map { key in
                let prefix = prefixes[key]!
                let symbol = (key == "u" ? "µ" : String(key)) + base.symbol
                let unit = CalcUnit(symbol: symbol, kind: base.kind, scale: .linear(prefix.factor * base.factor))
                let shortNames = base.symbol == "L" ? ["\(key)L", "\(key)l"] : ["\(key)\(base.symbol)"]
                return (unit, shortNames + base.names.map { prefix.name + $0 })
            }
        }
    }()

    private struct SIBase {
        let symbol: String
        let kind: UnitKind
        let factor: Double
        let names: [String]
        /// The prefix letters this unit takes in practice, so `mm` and `kW` exist but `Mm` does not.
        let prefixes: String
    }

    /// Names matched in any case. A prefixed short name joins them when no other prefixed name shares its
    /// lowercase form, so `kpa` and `ghz` work while `mw` stays unknown (milliwatt or megawatt).
    private static let caseless: [String: [CalcUnit]] = {
        var table: [String: [CalcUnit]] = [:]
        for (unit, names) in families {
            for name in names { table[name, default: []].append(unit) }
        }
        let lowered = Dictionary(grouping: exact.keys, by: { $0.lowercased() })
        for (unit, names) in prefixed {
            for name in names where lowered[name.lowercased()]?.count ?? 1 == 1 && table[name.lowercased()] == nil {
                table[name.lowercased()] = [unit]
            }
        }
        return table
    }()

    private static func unit(_ kind: UnitKind, _ symbol: String, _ factor: Double) -> CalcUnit {
        CalcUnit(symbol: symbol, kind: kind, scale: .linear(factor))
    }

    private static let families: [(CalcUnit, [String])] = volume + length + area + mass + time + other

    private static let point = CalcUnit(symbol: "pt", kind: .length, scale: .linear(0.0254 / 72))

    private static let length: [(CalcUnit, [String])] = [
        (unit(.length, "m", 1), ["m", "meter", "meters", "metre", "metres"]),
        (unit(.length, "km", 1000), ["km", "kilometer", "kilometers", "kilometre", "kilometres"]),
        (unit(.length, "cm", 0.01), ["cm", "centimeter", "centimeters", "centimetre", "centimetres"]),
        (unit(.length, "mm", 0.001), ["mm", "millimeter", "millimeters", "millimetre", "millimetres"]),
        (unit(.length, "mi", 1609.344), ["mi", "mile", "miles"]),
        (unit(.length, "yd", 0.9144), ["yd", "yard", "yards"]),
        (unit(.length, "ft", 0.3048), ["ft", "foot", "feet"]),
        (inch, ["inch", "inches"]),
        (unit(.length, "mil", 0.0000254), ["mil", "mils", "thou"]),
        (unit(.length, "line", 0.0254 / 12), ["line", "lines"]),
        (unit(.length, "hand", 0.1016), ["hand", "hands"]),
        (unit(.length, "rod", 5.0292), ["rod", "rods"]),
        (unit(.length, "ch", 20.1168), ["ch", "chain", "chains"]),
        (unit(.length, "fur", 201.168), ["fur", "furlong", "furlongs"]),
        (unit(.length, "cable", 185.2), ["cable", "cables"]),
        (unit(.length, "nmi", 1852), ["nmi", "nauticalmile", "nauticalmiles"]),
        (unit(.length, "lea", 4828.032), ["lea", "league", "leagues"]),
        (point, ["pt", "point", "points"]),
        (CalcUnit(symbol: "px", kind: .length, scale: .pixels(1)), ["px", "pixel", "pixels"]),
        (CalcUnit(symbol: "em", kind: .length, scale: .pixels(16)), ["em", "ems"]),
        (CalcUnit(symbol: "rem", kind: .length, scale: .pixels(16)), ["rem", "rems"]),
        // An Android density-independent pixel is 1/160 inch.
        (unit(.length, "dp", 0.0254 / 160), ["dp", "dip", "dips"])
    ]

    private static let area: [(CalcUnit, [String])] = [
        (unit(.area, "m²", 1), ["sqm"]),
        (unit(.area, "ft²", 0.09290304), ["sqft"]),
        (unit(.area, "km²", 1e6), ["sqkm"]),
        (unit(.area, "ac", 4046.8564224), ["acre", "acres"]),
        (unit(.area, "ha", 10_000), ["ha", "hectare", "hectares"]),
        (unit(.area, "a", 100), ["are", "ares"])
    ]

    private static let volume: [(CalcUnit, [String])] = [
        (unit(.volume, "L", 0.001), ["l", "liter", "liters", "litre", "litres"]),
        (unit(.volume, "mL", 1e-6), ["ml", "milliliter", "milliliters", "millilitre", "millilitres", "cc"]),
        (unit(.volume, "m³", 1), ["cbm"]),
        (unit(.volume, "gal", 0.003785411784), ["gal", "gallon", "gallons"]),
        (unit(.volume, "qt", 0.000946352946), ["qt", "quart", "quarts"]),
        (unit(.volume, "pt", 0.000473176473), ["pt", "pint", "pints"]),
        (unit(.volume, "cup", 0.00024), ["cup", "cups"]),
        (unit(.volume, "fl oz", 0.0000295735295625), ["floz", "fluidounce", "fluidounces"]),
        (unit(.volume, "tbsp", 0.00001478676478125), ["tbsp", "tablespoon", "tablespoons"]),
        (unit(.volume, "tsp", 0.00000492892159375), ["tsp", "teaspoon", "teaspoons"])
    ]

    private static let mass: [(CalcUnit, [String])] = [
        (unit(.mass, "kg", 1), ["kg", "kilogram", "kilograms"]),
        (unit(.mass, "g", 0.001), ["g", "gram", "grams"]),
        (unit(.mass, "mg", 1e-6), ["mg", "milligram", "milligrams"]),
        (unit(.mass, "lb", 0.45359237), ["lb", "lbs", "pound", "pounds"]),
        (unit(.mass, "oz", 0.028349523125), ["oz", "ounce", "ounces"]),
        (unit(.mass, "st", 6.35029318), ["st", "stone", "stones"]),
        (unit(.mass, "t", 1000), ["t", "tonne", "tonnes"]),
        (unit(.mass, "ct", 0.0002), ["ct", "carat", "carats"]),
        (unit(.mass, "centner", 100), ["centner", "centners"])
    ]

    private static let time: [(CalcUnit, [String])] = [
        (unit(.duration, "ms", 0.001), ["ms", "millisecond", "milliseconds"]),
        (unit(.duration, "s", 1), ["s", "sec", "second", "seconds"]),
        // `m` is a meter first; after a duration (`2h 30m`, `10 min + 20 m`) or before one in `5m 30s`, a minute.
        (unit(.duration, "min", 60), ["min", "mins", "minute", "minutes", "m"]),
        (unit(.duration, "hours", 3600), ["h", "hr", "hrs", "hour", "hours"]),
        (unit(.duration, "days", 86_400), ["d", "day", "days"]),
        (unit(.duration, "weeks", 604_800), ["w", "wk", "week", "weeks"]),
        // A year is the mean Gregorian year of 365.2425 days, and a month is a twelfth of it.
        (unit(.duration, "months", 2_629_746), ["month", "months"]),
        (unit(.duration, "years", 31_556_952), ["yr", "yrs", "year", "years"])
    ]

    private static let other: [(CalcUnit, [String])] = [
        (CalcUnit(symbol: "°C", kind: .temperature, scale: .affine(1, offset: 273.15)), ["c", "celsius"]),
        (CalcUnit(symbol: "°F", kind: .temperature, scale: .affine(5.0 / 9, offset: 459.67 * 5 / 9)),
         ["f", "fahrenheit"]),
        (unit(.scale, "", 1000), ["k", "thousand"]),
        (unit(.temperature, "K", 1), ["k", "kelvin"]),
        (unit(.scale, "", 1e6), ["million"]),
        (unit(.scale, "", 1e9), ["billion", "bn"]),
        (unit(.scale, "", 1e12), ["trillion"]),
        (unit(.speed, "km/h", 1 / 3.6), ["kmh", "km/h", "kph"]),
        (unit(.speed, "mph", 0.44704), ["mph"]),
        (unit(.speed, "m/s", 1), ["m/s", "mps"]),
        (unit(.speed, "kn", 1852.0 / 3600), ["kn", "knot", "knots"]),
        (unit(.data, "bit", 1), ["bit", "bits"]),
        (unit(.data, "B", 8), ["byte", "bytes"]),
        (unit(.data, "kB", 8e3), ["kilobyte", "kilobytes"]),
        (unit(.data, "MB", 8e6), ["megabyte", "megabytes"]),
        (unit(.data, "GB", 8e9), ["gigabyte", "gigabytes"]),
        (unit(.data, "TB", 8e12), ["terabyte", "terabytes"]),
        (unit(.data, "KiB", 8 * 1024), ["kib", "kibibyte", "kibibytes"]),
        (unit(.data, "MiB", 8 * 1_048_576), ["mib", "mebibyte", "mebibytes"]),
        (unit(.data, "GiB", 8 * 1_073_741_824), ["gib", "gibibyte", "gibibytes"]),
        (unit(.data, "TiB", 8 * 1_099_511_627_776), ["tib", "tebibyte", "tebibytes"]),
        (unit(.data, "Mb", 1e6), ["mbit", "megabit", "megabits"]),
        (unit(.data, "Gb", 1e9), ["gbit", "gigabit", "gigabits"]),
        (unit(.power, "W", 1), ["w", "watt", "watts"]),
        (unit(.energy, "J", 1), ["j", "joule", "joules"]),
        (unit(.energy, "Wh", 3600), ["wh"]),
        (unit(.frequency, "Hz", 1), ["hz", "hertz"]),
        (unit(.pressure, "Pa", 1), ["pa", "pascal", "pascals"]),
        (unit(.energy, "cal", 4.184), ["cal", "calorie", "calories"]),
        (unit(.energy, "kcal", 4184), ["kcal", "kilocalorie", "kilocalories"]),
        (unit(.energy, "eV", 1.602176634e-19), ["ev", "electronvolt", "electronvolts"]),
        (unit(.energy, "BTU", 1055.05585262), ["btu", "btus"]),
        (unit(.pressure, "bar", 100_000), ["bar", "bars"]),
        (unit(.pressure, "mbar", 100), ["mbar", "millibar", "millibars"]),
        (unit(.pressure, "atm", 101_325), ["atm", "atmosphere", "atmospheres"]),
        (unit(.pressure, "psi", 6894.757293168361), ["psi"]),
        (unit(.pressure, "Torr", 101_325.0 / 760), ["torr"]),
        (unit(.pressure, "mmHg", 133.322387415), ["mmhg"]),
        (unit(.power, "hp", 745.69987158227022), ["hp", "horsepower"]),
        (unit(.angle, "rad", 1), ["rad", "radian", "radians"]),
        (unit(.angle, "°", Double.pi / 180), ["deg", "degree", "degrees"]),
        (unit(.angle, "grad", Double.pi / 200), ["grad", "gradian", "gradians", "gon"])
    ]
}

/// `<number> <name> in|to <name>`, the shape of a currency conversion.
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
