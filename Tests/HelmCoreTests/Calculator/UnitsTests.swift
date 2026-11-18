import HelmCore
import Testing

struct UnitsTests {
    static let conversions: [(String, String)] = [
        ("10 km in mi", "6.21371192237 mi"), ("5ft in cm", "152.4 cm"), ("12 in to ft", "1 ft"),
        ("10 KM IN MI", "6.21371192237 mi"),
        ("1 kg to lb", "2.20462262185 lb"), ("16 oz in lb", "1 lb"),
        ("1 gal in l", "3.785411784 L"), ("1000 ml to l", "1 L"),
        ("100 f to c", "37.7777777778 °C"), ("-40 c in f", "-40 °F"), ("0 c to k", "273.15 K"),
        ("100 kmh in mph", "62.1371192237 mph"), ("10 m/s to kmh", "36 km/h"),
        ("1 km2 in ha", "100 ha"), ("1 acre in m2", "4046.8564224 m²"),
        ("1 lb in g", "453.59237 g"), ("1 gal in ml", "3785.411784 mL"),
        ("90 min in h", "1.5 hr"), ("2 h to s", "7200 s"),
        ("1 gib in mb", "1073.741824 MB"), ("8 bits in bytes", "1 B"), ("1 tb in bytes", "1000000000000 B"),
        ("100 Mb in MB", "12.5 MB"), ("1 MB in Mb", "8 Mb"), ("1 Gb in Mb", "1000 Mb"), ("8 Kb in byte", "1000 B"),
        ("1 day in h", "24 hr"), ("2 weeks in days", "14 d"), ("36 h in days", "1.5 d"), ("1 wk in min", "10080 min"),
        ("3 d to s", "259200 s"), ("1 w in day", "7 d"), ("48 hours in d", "2 d"),
        ("2km in m", "2000 m"), ("5 kg to g", "5000 g"), ("3h in min", "180 min"),
        ("1e5 m in km", "100 km"), ("2.5E-3 km in m", "2.5 m"), ("1e3m in km", "1 km")
    ]

    static let unknownUnits = ["10 parsecs in m", "10 km in furlongs", "10 apples to oranges", "10 km into mi"]

    static let mismatchedFamilies = ["10 km in kg", "5 c to mph", "1 gb in s", "3 l in m2"]

    @Test(arguments: conversions) func converts(query: String, answer: String) {
        #expect(Calculator.evaluate(query)?.answer == answer)
    }

    @Test func aNumberPastDoubleIsTooLarge() {
        #expect(Calculator.evaluate("\(String(repeating: "9", count: 400)) m in mm")?.answer == "Too large")
    }

    @Test(arguments: unknownUnits) func unknownUnitIsNotACalculation(query: String) {
        #expect(Calculator.evaluate(query) == nil)
    }

    @Test(arguments: mismatchedFamilies) func mismatchedFamiliesReportAnError(query: String) {
        #expect(Calculator.evaluate(query) == .error(.incompatibleUnits))
    }
}
