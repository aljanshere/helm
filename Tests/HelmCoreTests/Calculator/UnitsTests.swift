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
        ("90 min in h", "1.5 hours"), ("2 h to s", "7200 s"),
        ("1 gib in mb", "1073.741824 MB"), ("8 bits in bytes", "1 B"), ("1 tb in bytes", "1000000000000 B"),
        ("100 Mb in MB", "12.5 MB"), ("1 MB in Mb", "8 Mb"), ("1 Gb in Mb", "1000 Mb"), ("8 Kb in byte", "1000 B"),
        ("1 day in h", "24 hours"), ("2 weeks in days", "14 days"), ("36 h in days", "1.5 days"),
        ("1 wk in min", "10080 min"),
        ("3 d to s", "259200 s"), ("1 w in day", "7 days"), ("48 hours in d", "2 days"),
        ("2km in m", "2000 m"), ("5 kg to g", "5000 g"), ("3h in min", "180 min"),
        ("1e5 m in km", "100 km"), ("2.5E-3 km in m", "2.5 m"), ("1e3m in km", "1 km"),
        ("2h 30m + 45m", "3 hours 15 min"), ("2h 30min + 45min", "3 hours 15 min"), ("90 min in hours", "1.5 hours"),
        ("1 day 3 hours in minutes", "1620 min"), ("1h 30m in min", "90 min"),
        ("2 hours + 30 minutes", "2 hours 30 min"), ("3 days in hours", "72 hours"), ("1 week in days", "7 days"),
        ("2h 30m", "2 hours 30 min"), ("1 day 3 hours", "1 day 3 hours"), ("24 h in days", "1 day"),
        ("30 min * 2", "60 min"), ("1 m 20 cm in cm", "120 cm"), ("5 m + 30 m", "35 m"),
        ("1h 30m", "1 hour 30 min"), ("5m 30s", "5 min 30 s"), ("1m 30s", "1 min 30 s"), ("10 min + 20 m", "30 min"),
        ("2h 30m in min", "150 min"), ("100 m / 10 s", "10 m/s"), ("100 m / 10 min", "10 m/min"),
        ("100 km / 2 h", "50 km/h"), ("100 m / 10 s in km/h", "36 km/h"),
        ("100 ms + 50 ms", "150 ms"), ("500 ms - 100 ms", "400 ms"), ("30 s + 30 s", "60 s"), ("1 h + 1 h", "2 hours")
    ]

    /// Screen units, data rates, the newer families, sq/cu and SI prefixes, and mixed units.
    static let families: [(String, String)] = [
        ("16px in rem", "1rem"), ("2 rem in px", "32px"), ("1.5 em in px", "24px"), ("12 pt in px", "16px"),
        ("12pt in px", "16px"), ("100 px in pt", "75 pt"), ("1 pint in ml", "473.176473 mL"),
        ("2 pt in ml", "946.352946 mL"),
        ("10 cm in px", "377.952755906px"), ("2 inch in px at 326 ppi", "652px"), ("48 dp in px", "28.8px"),
        ("48 dp in px at 480 ppi", "144px"), ("100 px @2x", "200px"), ("50 px @3x in rem", "9.375rem"),
        ("100 Mbps in MB/s", "12.5 MB/s"), ("1 Gbps in Mbps", "1000 Mbps"), ("2 GB at 50 Mbps", "5 min 20 s"),
        ("1 GB / 10 MB/s", "100 s"), ("1 MB at 8 Mbps", "1 s"), ("1 TB at 100 Mbps", "22 hours 13 min 20 s"),
        ("1 kB at 1 Mbps", "0.008 s"), ("1 GB at 10 MBps", "1 min 40 s"), ("10 MBps in Mbps", "80 Mbps"),
        ("1 GBps in Gbps", "8 Gbps"), ("1 GB at 1 mBps", "16 min 40 s"), ("1 GB at 1 gBps", "1 s"),
        ("1 GB at 1 Mb/S", "2 hours 13 min 20 s"), ("1 Mb/S in bps", "1000000 bps"),
        ("1 Gb/S in bps", "1000000000 bps"),
        ("1 mb/s in bps", "8000000 bps"), ("1 mbps in bps", "1000000 bps"), ("1 Mb in kB", "125 kB"),
        ("2 GB at 50 Mbps in min", "5.33333333333 min"),
        ("1 kWh in J", "3600000 J"), ("100 kcal in kJ", "418.4 kJ"), ("1 atm in psi", "14.6959487755 psi"),
        ("100 kPa in bar", "1 bar"), ("100 kPa in psi", "14.503773773 psi"), ("1 hp in kW", "0.745699871582 kW"),
        ("1 GHz in MHz", "1000 MHz"), ("3 MHz in kHz", "3000 kHz"), ("1 kilowatt in watts", "1000 W"),
        ("5 GW in MW", "5000 MW"), ("90 deg in rad", "1.57079632679 rad"), ("1 rad in deg", "57.2957795131°"),
        ("200 grad in deg", "180°"), ("1 mile in furlong", "8 fur"), ("1 league in km", "4.828032 km"),
        ("10 mil in mm", "0.254 mm"), ("10 mils in mm", "0.254 mm"), ("1 nautical mile in km", "1.852 km"),
        ("1 chain in ft", "66 ft"), ("1 rod in ft", "16.5 ft"), ("1 hand in in", "4 in"), ("12 lines in in", "1 in"),
        ("10 cables in nmi", "1 nmi"), ("1 tonne in lb", "2204.62262185 lb"), ("5 carat in g", "1 g"),
        ("1 carat in g", "0.2 g"), ("1 centner in kg", "100 kg"), ("1 mm in um", "1000 µm"), ("1 µm in nm", "1000 nm"),
        ("1 cubic meter in liters", "1000 L"), ("1 cu ft in l", "28.316846592 L"), ("1 m3 in l", "1000 L"),
        ("100 cc in ml", "100 mL"), ("1 sq mi in km2", "2.58998811034 km²"), ("3 sq ft in sq m", "0.27870912 m²"),
        ("1 meter 20 cm", "1.2 m"), ("1 meter 20 cm in cm", "120 cm"), ("5 ft 3 in in cm", "160.02 cm"),
        ("5 km + 300 m", "5.3 km"), ("5 km - 300 m in m", "4700 m"), ("2 km * 3", "6 km"), ("10 km / 4", "2.5 km"),
        ("1 km / 250 m", "4"), ("12 cm in in", "4.72440944882 in"), ("20% of 50 km", "10 km"), ("50 km + 10%", "55 km"),
        ("100 °F in °C", "37.7777777778 °C"), ("300k in c", "26.85 °C"), ("0 c to k", "273.15 K"), ("100 in m", "100 m")
    ]

    static let unknownUnits = [
        "10 parsecs in m", "10 km in smoots", "10 apples to oranges", "10 km into mi", "12 mw in w", "5 zorks + 1"
    ]

    static let mismatchedFamilies = [
        "10 km in kg", "5 c to mph", "1 gb in s", "3 l in m2", "5 km + 3 kg", "1 m 20 kg", "2 km * 3 km",
        "2 GB at 5 km", "sqrt(4 km)", "5 km ^ 2", "5 km in hex", "2 at 3", "1 m + 1 s", "1 m + 1 h", "10 m in s",
        "5 m in min"
    ]

    static let divisionsByZero = ["2 GB at 0 Mbps", "1 km / 0 m", "10 km / 0", "100 m / 0 s"]

    @Test(arguments: families) func convertsFamily(query: String, answer: String) {
        #expect(Calculator.evaluate(query)?.answer == answer)
    }

    @Test(arguments: divisionsByZero) func divisionByZeroWithUnits(query: String) {
        #expect(Calculator.evaluate(query) == .error(.divisionByZero))
    }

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
