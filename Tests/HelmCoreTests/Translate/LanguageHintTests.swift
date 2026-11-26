@testable import HelmCore
import NaturalLanguage
import Testing

struct LanguageHintTests {
    @Test func shortUnclearTextLeansToTheMacsLanguages() {
        #expect(LanguageDetector.language(of: "turkish salam", preferring: []) == TranslationLanguage(code: "id"))
        let english = TranslationLanguage(code: "en")
        #expect(LanguageDetector.language(of: "turkish salam", preferring: ["en-US"]) == english)
    }

    @Test func clearTextInAnotherLanguageStillWins() {
        let german = "Ich habe heute keine Zeit, weil ich arbeiten muss."
        #expect(LanguageDetector.language(of: german, preferring: ["en-US"]) == TranslationLanguage(code: "de"))
        let french = "Bonjour, comment allez-vous?"
        let preferred = ["en-US", "az-AZ"]
        #expect(LanguageDetector.language(of: french, preferring: preferred) == TranslationLanguage(code: "fr"))
        #expect(LanguageDetector.language(of: "merhaba", preferring: ["en-US"]) == TranslationLanguage(code: "tr"))
    }

    @Test func aSureWordKeepsItsOwnLanguageAndNeverBecomesTheTarget() {
        let preferred = ["en-US", "az-AZ"]
        // Each case is the text, the target, and the source it must keep.
        let cases = [
            ["salam", "en", "id"], ["bonjour", "de", "fr"], ["merci beaucoup", "en", "fr"], ["hola", "en", "es"],
            ["turkish salam", "ru", "en"], ["salam friend", "en", "id"],
            ["Ich habe heute keine Zeit, weil ich arbeiten muss.", "en", "de"],
            ["Je ne peux pas venir ce soir parce que je dois travailler.", "en", "fr"],
            ["Bugün çok yorgunum çünkü bütün gün çalıştım.", "en", "tr"],
            ["Я сегодня очень устал, потому что работал весь день.", "en", "ru"]
        ]
        for item in cases {
            let (text, target, source) = (item[0], item[1], item[2])
            let answers = (0..<20).map { _ in
                LanguageDetector.language(of: text, preferring: preferred, target: TranslationLanguage(code: target))
            }
            #expect(Set(answers) == [TranslationLanguage(code: source)], "\(text) in \(target)")
        }
    }

    @Test func azerbaijaniStillGoesByItsLetter() {
        #expect(LanguageDetector.language(of: "salam necəsən", preferring: ["en-US"]) == .azerbaijani)
    }

    @Test func mapsLocaleIdentifiersToTheRecognizersNames() {
        let languages = LanguageDetector.recognizerLanguages(["en-US", "de", "zh-Hans-CN", "zh-TW", "az-AZ"])
        #expect(languages.map(\.rawValue) == ["en", "de", "zh-Hans", "zh-Hant", "az"])
    }
}
