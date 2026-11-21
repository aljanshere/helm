import HelmCore
import Testing

struct CalculatorTests {
    static let answers: [(String, String)] = [
        ("2+2*3", "8"), ("2*3+4", "10"), ("(2+2)*3", "12"), ("10-4-3", "3"), ("100/10/2", "5"),
        ("2^3^2", "512"), ("2^3*2", "16"), ("2*3^2", "18"), ("8/2*4", "16"), ("1+2*3-4/2", "5"),
        ("2 x 3", "6"), ("2x3", "6"), ("3 X 4", "12"), ("((1+2)*(3+4))", "21"), ("0.1+0.2", "0.3"),
        ("1/3", "0.333333333333"), ("10 - 2.5", "7.5"), (".5*4", "2"), ("  7 * 6  ", "42"),
        ("-2+5", "3"), ("-2^2", "-4"), ("(-2)^2", "4"), ("2*-3", "-6"), ("--4", "4"), ("2^-1", "0.5"),
        ("-(3+4)", "-7"), ("5--2", "7"), ("-pi/2", "-1.57079632679"),
        ("20% of 50", "10"), ("50 + 10%", "55"), ("50 - 10%", "45"), ("10%", "0.1"), ("200 * 15%", "30"),
        ("(10+10)% of 50", "10"), ("100 + 50%", "150"), ("7.5% of 200", "15"),
        ("sqrt(16)", "4"), ("sqrt(2)^2", "2"), ("abs(-5)", "5"), ("round(2.5)", "3"), ("round(-2.5)", "-3"),
        ("floor(2.7)", "2"), ("floor(-2.1)", "-3"), ("ceil(2.1)", "3"), ("sin(0)", "0"), ("sin(pi)", "0"),
        ("cos(pi)", "-1"), ("sin(pi/2)", "1"), ("tan(pi/4)", "1"), ("log(1000)", "3"), ("ln(e)", "1"),
        ("ln(1)", "0"), ("SQRT(9)", "3"), ("sqrt(9)+1", "4"), ("pi*2", "6.28318530718"), ("e^2", "7.38905609893"),
        ("2^40", "1099511627776"), ("2^53", "9007199254740992"), ("-2^53", "-9007199254740992"),
        ("123456789*123456789", "1.52415787501905e+16"),
        ("7 mod 3", "1"), ("7 % 3", "1"), ("7%3", "1"), ("7 % (1+2)", "1"), ("7.5 mod 2", "1.5"), ("2 + 7 mod 3", "3"),
        ("2 * 7 % 3", "2"), ("(-7) % 3", "-1"), ("-7 mod 3", "-1"), ("7 mod -3", "1"), ("10 MOD 4", "2"),
        ("2(3)", "6"), ("(2)(3)", "6"), ("2 (3+1)", "8"), ("2pi", "6.28318530718"), ("3e", "8.15484548538"),
        ("2^3(2)", "16"), ("8/2(2)", "8"), ("2(3)^2", "18"), ("-2(3)", "-6"), ("2(3)+1", "7"),
        ("1e-20*1", "1e-20"), ("1e5+1", "100001"), ("2E+3/2", "1000"), ("1.5e3+1", "1501"), ("3e2*1", "300"),
        ("3 e", "8.15484548538"), ("3e+1*2", "60"), ("2^53+1", "9007199254740992"), ("0x10", "16"), ("0X9", "9")
    ]

    static let errors: [(String, CalcError)] = [
        ("1/0", .divisionByZero), ("0/0", .divisionByZero), ("5/(2-2)", .divisionByZero),
        ("sqrt(-1)", .domain), ("log(0)", .domain), ("ln(-5)", .domain), ("(-8)^(1/3)", .domain),
        ("10^400", .overflow), ("0^-1", .divisionByZero), ("0^(-2)", .divisionByZero)
    ]

    static let notCalculations = [
        "1", "42", "3.14", "-1", "(5)", "pi", "-pi", "e", "(2+3", "2+", "2*", "sqrt", "sqrt(", ")", "", "   ",
        "1password", "safari", "x", "2 3", "1.2.3+1", "2 of 3", "1,000+1", "10 km in",
        "7 % 0", "7 mod 0", "5 % (2-2)", "7 mod", "mod 3", "pi 2", "2km", "3h", "5 kg",
        "1e-20", "1e5", "2E+3", "-1e5", "3e+", "2e-",
        String(repeating: "(", count: 10_000) + "1", String(repeating: "-", count: 10_000) + "1"
    ]

    @Test(arguments: answers) func evaluatesTo(query: String, answer: String) {
        #expect(Calculator.evaluate(query)?.answer == answer)
    }

    @Test(arguments: errors) func reportsError(query: String, error: CalcError) {
        #expect(Calculator.evaluate(query) == .error(error))
    }

    @Test(arguments: notCalculations) func notACalculation(query: String) {
        #expect(Calculator.evaluate(query) == nil)
    }

    @Test func copyAnswerCopiesNothingFromAnError() {
        #expect(Calculator.evaluate("1/0")?.copyableAnswer == nil)
        #expect(Calculator.evaluate("2+2")?.copyableAnswer == "4")
    }

    @Test func tenThousandEvaluationsTakeUnder100Milliseconds() {
        let fixture = Self.answers.map(\.0) + Self.errors.map(\.0) + ["safari", "1", "(2+3", "10 km in mi"]
        let queries = (0..<10_000).map { fixture[$0 % fixture.count] }
        var evaluated = 0
        // The fastest of three runs, because other tests and host load only ever add time to one run.
        let elapsed = (0..<3).map { _ in
            ContinuousClock().measure {
                evaluated = 0
                for query in queries where Calculator.evaluate(query) != nil { evaluated += 1 }
            }
        }.min()!
        print("Calculator: 10,000 evaluations in \(elapsed)")
        #expect(evaluated > 0)
        #expect(elapsed < .milliseconds(100))
    }
}
