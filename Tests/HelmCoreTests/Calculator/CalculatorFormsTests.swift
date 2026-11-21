import HelmCore
import Testing

/// Number bases, word and bitwise operators, scales, and the functions beyond the basic set.
struct CalculatorFormsTests {
    static let answers: [(String, String)] = [
        ("0b1010 + 1", "0b1011"), ("0o17 + 1", "0o20"), ("0xff + 1", "0x100"), ("0XFF * 2", "0x1FE"), ("0x1+1", "0x2"),
        ("0b1010 + 0x0f", "0b11001"), ("0xff / 2", "127.5"), ("0xff", "255"), ("0b101", "5"), ("-0x10", "-16"),
        ("255 in hex", "0xFF"), ("255 in binary", "0b11111111"), ("255 in octal", "0o377"), ("0xff in decimal", "255"),
        ("-255 in hex", "-0xFF"), ("0xff + 1 in decimal", "256"), ("10 to bin", "0b1010"), ("8 as oct", "0o10"),
        ("123456 in sci", "1.23456e5"), ("0.00042 in scientific", "4.2e-4"), ("2^53 in hex", "0x20000000000000"),
        ("5 plus 3", "8"), ("10 minus 4", "6"), ("6 times 7", "42"), ("20 divided by 4", "5"), ("20 divide by 4", "5"),
        ("3 multiplied by 4", "12"), ("10 mod 3", "1"), ("5 plus 3 times 2", "11"), ("8 MINUS 3", "5"),
        ("12 and 10", "22"), ("12 xor 10", "6"), ("12 & 10", "8"), ("12 | 10", "14"),
        ("1 << 4", "16"), ("256 >> 2", "64"), ("1 + 1 << 2", "8"), ("6 & 3 | 8", "10"), ("-8 >> 1", "-4"),
        ("1.5k + 200", "1700"), ("2M * 3", "6000000"), ("3 billion / 1000", "3000000"), ("2 thousand + 1", "2001"),
        ("1 million / 4", "250000"),
        ("2(3+4)", "14"), ("2pi", "6.28318530718"), ("2sqrt(9)", "6"),
        ("cbrt(27)", "3"), ("cbrt(-8)", "-2"), ("root 3 (27)", "3"), ("root 2 (16)", "4"), ("root 3 (-27)", "-3"),
        ("root 3 of 27", "3"),
        ("log 2 (8)", "3"), ("log 10 (1000)", "3"), ("log(100)", "2"), ("5!", "120"), ("0!", "1"), ("3!+1", "7"),
        ("2^3!", "64"), ("fact(5)", "120"), ("factorial(4)", "24"), ("ceil(2.1)", "3"), ("floor(2.9)", "2"),
        ("round(2.567)", "3"), ("abs(-3)", "3"), ("sinh(0)", "0"), ("cosh(0)", "1"), ("tanh(0)", "0"),
        ("asin(1)", "1.57079632679 rad"), ("arcsin(1)", "1.57079632679 rad"), ("acos(1)", "0 rad"),
        ("arccos(0)", "1.57079632679 rad"), ("atan(1)", "0.785398163397 rad"), ("arctan(0)", "0 rad"),
        ("asin(1) in deg", "90°"), ("sin(90 deg)", "1"), ("cos(180°)", "-1")
    ]

    static let errors: [(String, CalcError)] = [
        ("171!", .overflow), ("(-1)!", .domain), ("2.5!", .domain), ("fact(-3)", .domain), ("1 << 70", .overflow),
        ("1.5 & 1", .domain), ("2^60 | 1", .domain), ("255.5 in hex", .domain), ("2^70 in hex", .overflow),
        ("root 0 (8)", .domain), ("root 2 (-4)", .domain), ("log 1 (8)", .domain), ("log 2 (0)", .domain),
        ("asin(2)", .domain), ("sinh(1000)", .overflow), ("1/0 in hex", .divisionByZero), ("1 >> -1", .domain)
    ]

    /// App, file, and word searches that contain operator words, unit words, or numbers must stay searches.
    static let searches = [
        "pt", "in", "or", "and", "xor", "hex", "plus", "times", "at", "sq", "root", "fact", "k", "M", "m", "px",
        "2 in 1 printer", "Day One", "Microsoft Word and Excel", "Tower or Fork", "Hex Fiend", "Cut and Paste",
        "1Password 7", "Top 10 apps", "readme.md", "IMG_1234.png", "report 2024.pdf", "3 Body Problem",
        "Final Cut Pro", "Things 3", "Pixelmator Pro", "Photos", "Calendar", "Notes and Reminders",
        "12 or 10", "5 ft", "12 pt", "2km", "1.5k", "10 mm", "@2x", "100 @2", "0x", "root 3 27", "root(27)",
        "log 2 8",
        "in hex", "255 in", "255 in hexx", "5 km 3", "0xfg", "0b102", "12 pt in", "at 326 ppi"
    ]

    @Test(arguments: answers) func evaluatesTo(query: String, answer: String) {
        #expect(Calculator.evaluate(query)?.answer == answer)
    }

    @Test(arguments: errors) func reportsError(query: String, error: CalcError) {
        #expect(Calculator.evaluate(query) == .error(error))
    }

    @Test(arguments: searches) func staysASearch(query: String) {
        #expect(Calculator.evaluate(query) == nil)
    }

    @Test func tenThousandNewFormEvaluationsTakeUnder100Milliseconds() {
        let fixture = Self.answers.map(\.0) + Self.searches + UnitsTests.conversions.map(\.0)
            + ["2 GB at 50 Mbps", "5 ft 3 in in cm", "1 meter 20 cm", "2 inch in px at 326 ppi", "3 sq ft in sq m"]
            + DateTimeTests.searches
        let queries = (0..<10_000).map { fixture[$0 % fixture.count] }
        var evaluated = 0
        // The fastest of three runs, because other tests and host load only ever add time to one run.
        let elapsed = (0..<3).map { _ in
            ContinuousClock().measure {
                evaluated = 0
                for query in queries where Calculator.evaluate(query) != nil { evaluated += 1 }
            }
        }.min()!
        print("Calculator forms: 10,000 evaluations in \(elapsed)")
        #expect(evaluated > 0)
        #expect(elapsed < .milliseconds(100))
    }
}
