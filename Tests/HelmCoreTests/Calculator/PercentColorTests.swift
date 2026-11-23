import HelmCore
import Testing

/// Percent sentences, color conversions, and the Numi forms that PR 1 and PR 2 left out.
struct PercentColorTests {
    static let answers: [(String, String)] = [
        ("5% on 30", "31.5"), ("-5% on 30", "28.5"), ("5% off 30", "28.5"), ("-5% off 30", "31.5"),
        ("-5% of 30", "-1.5"), ("30 - 5%", "28.5"), ("30 + 5%", "31.5"), ("30 - -5%", "31.5"), ("(10+10)%", "0.2"),
        ("6% off 40", "37.6"), ("50 as a % of 100", "50%"), ("70 as a % on 20", "250%"),
        ("20 as a % off 70", "71.4285714286%"), ("5% of what is 6", "120"), ("5% on what is 6", "5.71428571429"),
        ("5% off what is 6", "6.31578947368"), ("10 is what % of 50", "20%"), ("10 is what percent of 50", "20%"),
        ("10 is 20% of what", "50"), ("50 is 25% on what", "40"),
        ("45 is 10% off what", "50"), ("10 percent of 50", "5"), ("5% on 30 km", "31.5 km"),
        ("50 cm as a % of 2 m", "25%"), ("5% of what is 6 kg", "120 kg"),
        ("15% tip on 80", "92"), ("120 split 3 ways", "40"), ("120 split between 3", "40"), ("90 split by 4", "22.5"),
        ("sqrt 16", "4"), ("cbrt 8", "2"), ("ln 1", "0"), ("fact 5", "120"), ("round 3.45", "3"), ("sin 90°", "1"),
        ("sqrt 16 + 1", "5"), ("log 100", "2"),
        ("#ff6363 in rgb", "rgb(255, 99, 99)"), ("#ff6363 to hsl", "hsl(0, 100%, 69%)"),
        ("#F00 in rgb", "rgb(255, 0, 0)"),
        ("rgb(255,99,99) to hex", "#FF6363"), ("rgb(255, 99, 99) in hsl", "hsl(0, 100%, 69%)"),
        ("hsl(0, 100%, 50%) to hex", "#FF0000"), ("rgba(255,99,99,0.5) to hex", "#FF636380"),
        ("#ff636380 as rgb", "rgba(255, 99, 99, 0.5)"),
        ("8 with 2", "10"), ("8 without 2", "6"), ("8 subtract 2", "6"), ("1 meter into cm", "100 cm"),
        ("1 year in days", "365.2425 days"), ("1 month in days", "30.436875 days"), ("6 months in years", "0.5 years"),
        ("1 kibibyte in bytes", "1024 B"), ("2 mebibytes in KiB", "2048 KiB")
    ]

    static let errors: [(String, CalcError)] = [
        ("10 is what % of 0", .divisionByZero),
        ("100% off what is 6", .divisionByZero), ("5 kg as a % of 2 m", .incompatibleUnits)
    ]

    /// Words of the new forms, alone or in names, stay searches.
    static let searches = [
        "-5%", "--5%", "---5%", "--5", "5%", "10%", "5 percent",
        "on", "off", "what", "is", "what is", "50 on", "5 on 30", "5% on", "on 30", "what % of 50", "10 is what",
        "is 5% of what", "5% of what", "as a %", "with", "Open with", "8 with", "Turn off 2", "Day 2 is on",
        "#ff6363", "#ff6363 in", "#ff6363 in cmyk", "#hashtag", "#hashtag in rgb", "rgb", "hex", "rgb(300,0,0) to hex",
        "red in hex", "1 year", "6 months", "kibibyte", "what % of 50 is 10", "Tip", "Split", "tip on", "split 3",
        "120 split", "3 ways", "120 / 3 people", "tip 15% on 80", "sqrt", "log 2 8", "root 3 27", "Round Robin 2"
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

    @Test func copyAnswerCopiesTheConvertedColor() {
        #expect(Calculator.evaluate("#ff6363 in rgb")?.copyableAnswer == "rgb(255, 99, 99)")
    }
}
