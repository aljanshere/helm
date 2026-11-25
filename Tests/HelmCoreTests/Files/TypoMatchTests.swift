import Foundation
import HelmCore
import Testing

struct TypoMatchTests {
    @Test(arguments: [(4, 0), (5, 1), (8, 1), (9, 2), (20, 2)])
    func allowedEditsGrowWithLength(length: Int, edits: Int) {
        #expect(TypoMatch.allowedEdits(forLength: length) == edits)
    }

    @Test(arguments: [
        ("Developer", "developre", 1), ("Developer", "devloper", 1), ("Developer", "develpoer", 1),
        ("Developer", "developper", 1), ("Developer", "devaloper", 1), ("Documents", "Doucments", 1),
        ("Screenshot 2026-11-24 at 10.00.png", "scrrenshot", 1), ("Applications", "aplications", 1),
        ("Developer", "dxveloprr", 2), ("my-developer-notes.md", "developre", 1), ("ÉCOLE", "ecloe", 1)
    ])
    func findsTheMeantName(name: String, text: String, edits: Int) {
        #expect(TypoMatch.edits(of: name, to: text) == edits)
    }

    @Test(arguments: [
        ("Developer", "dxxxxxer"), ("Developer", "dvlpr"), ("Documents", "doc"), ("Developer", "dvl"),
        ("Developer", "devxxlopr"), ("kumquat.txt", "zzqxjv"), ("undeveloped", "devloper")
    ])
    func skipsFarOrShortText(name: String, text: String) {
        #expect(TypoMatch.edits(of: name, to: text) == nil)
    }

    @Test func keepsTheClosestNamesWhenMoreThanTheLimitMatch() {
        let names: [String?] = (1...400).map { "developing \($0).txt" }
            + [nil, "kumquat.txt", "Developers", "Developer"]
        let kept = TypoMatch.closest(names, to: "developre", limit: 200) { true }
        #expect(kept?.count == 200)
        #expect(kept.map { Array($0.prefix(2)) } == [403, 402])
    }

    @Test func stopsOnceTheSearchIsNoLongerWanted() {
        var checks = 0
        let kept = TypoMatch.closest(Array(repeating: "Developer", count: 10), to: "developre", limit: 200) {
            checks += 1
            return checks < 3
        }
        #expect(kept == nil)
        #expect(checks == 3)
    }

    @Test func noPredicateUnderFiveLetters() {
        #expect(TypoMatch.predicate(for: " docs ") == nil)
    }

    @Test func oneTypoReplacesEachLetterPairOfEscapedText() {
        #expect(TypoMatch.predicate(for: #"a"bcd"#) == #"kMDItemFSName == "*bcd*"cdw || kMDItemFSName == "a*cd*"cdw"#
            + #" || kMDItemFSName == "a\"*d*"cdw || kMDItemFSName == "a\"b**"cdw"#)
    }

    @Test func twoTyposReplaceTwoLetterPairsOfTheFirstTenLetters() {
        let terms = TypoMatch.predicate(for: "abcdefghijklmn")?.components(separatedBy: " || ")
        #expect(terms?.count == 28)
        #expect(terms?.first == #"kMDItemFSName == "**efghij*"cdw"#)
        #expect(terms?.last == #"kMDItemFSName == "abcdef***"cdw"#)
    }
}
