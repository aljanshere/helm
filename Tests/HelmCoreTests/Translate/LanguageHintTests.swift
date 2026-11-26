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

    @Test func azerbaijaniStillGoesByItsLetter() {
        #expect(LanguageDetector.language(of: "salam necəsən", preferring: ["en-US"]) == .azerbaijani)
    }

    @Test func mapsLocaleIdentifiersToTheRecognizersNames() {
        let languages = LanguageDetector.recognizerLanguages(["en-US", "de", "zh-Hans-CN", "zh-TW", "az-AZ"])
        #expect(languages.map(\.rawValue) == ["en", "de", "zh-Hans", "zh-Hant", "az"])
    }
}
