import Foundation
import HelmCore
import Testing

struct TranslateQueryTests {
    @Test func readsTextAndTargetLanguage() throws {
        let query = try #require(TranslateQuery("今は今 in english"))
        #expect(query.text == "今は今")
        #expect(query.target.code == "en")
        #expect(query.target.name == "English")
        #expect(TranslateQuery("salam necəsən IN Turkish")?.target.code == "tr")
        #expect(TranslateQuery("hello into japanese")?.target.code == "ja")
    }

    @Test func splitsAtTheLastSeparatorThatNamesALanguage() {
        #expect(TranslateQuery("log in in english")?.text == "log in")
        #expect(TranslateQuery("made in japan in russian")?.target.code == "ru")
        #expect(TranslateQuery("words in norwegian bokmål")?.target.name == "Norwegian Bokmål")
    }

    @Test func matchesAPrefixOfThreeOrMoreLettersAndOneTypo() {
        #expect(TranslateQuery("hello in tur")?.target.code == "tr")
        #expect(TranslateQuery("hello in azerbaijani")?.target.code == "az")
        #expect(TranslateQuery("hello in englsih")?.target.code == "en")
        #expect(TranslateQuery("hello in turksh")?.target.code == "tr")
        #expect(TranslateQuery("hello in mal")?.target.name == "Malay")
    }

    @Test func leavesOtherQueriesAlone() {
        for query in [
            "in", "in english", " in english", "hello in", "hello in tu", "hello in de", "find in files",
            "5 km in miles", "255 in hex", "hello english", "hello in xyzzy", "hello in englishes"
        ] {
            #expect(TranslateQuery(query) == nil, "\(query)")
        }
    }
}

struct TranslationLogicTests {
    @Test func detectsAzerbaijaniBeforeTheRecognizer() {
        #expect(LanguageDetector.language(of: "salam necəsən") == .azerbaijani)
        #expect(LanguageDetector.language(of: "TƏŞƏKKÜR") == .azerbaijani)
        #expect(LanguageDetector.language(of: "今は今")?.base == "ja")
        #expect(LanguageDetector.language(of: "Good morning, how are you today?")?.base == "en")
        #expect(LanguageDetector.language(of: "123") == nil)
    }

    @Test func appleTranslatesOnlyAKnownSourceWithAnInstalledPair() {
        let english = TranslationLanguage(code: "en")
        #expect(TranslationEngine.pick(source: english, appleInstalled: true) == .apple)
        #expect(TranslationEngine.pick(source: english, appleInstalled: false) == .aiModel)
        #expect(TranslationEngine.pick(source: nil, appleInstalled: true) == .aiModel)
    }

    @Test func cacheKeepsTheNewestHundredByTextAndTarget() throws {
        var cache = TranslationCache()
        let turkish = TranslationLanguage(code: "tr")
        let first = TranslateQuery(text: "0", target: turkish)
        cache.store(.translated("sıfır", source: nil, engine: .apple), for: first)
        #expect(cache[first] == .translated("sıfır", source: nil, engine: .apple))
        #expect(cache[TranslateQuery(text: "0", target: TranslationLanguage(code: "ru"))] == nil)
        cache.store(.failed("x"), for: first)
        #expect(cache[first] == .failed("x"))
        for index in 1...100 { cache.store(.sameLanguage, for: TranslateQuery(text: "\(index)", target: turkish)) }
        #expect(cache[first] == nil)
        #expect(cache[TranslateQuery(text: "1", target: turkish)] == .sameLanguage)
    }

    @Test func rootSearchPutsTheCardOnTopUntilTheTextIsInTheTarget() throws {
        var search = RootSearch()
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let pending = search.sections(for: "hello in turkish", items: [], frecency: [:], now: now)
        #expect(pending.first?.kind == .translate)
        guard case .translation(let card) = pending.first?.rows.first?.kind else { return #expect(Bool(false)) }
        #expect(card.outcome == nil)
        #expect(card.query.text == "hello")
        let query = try #require(TranslateQuery("hello in turkish"))
        search.translations.store(.translated("merhaba", source: nil, engine: .apple), for: query)
        let landed = search.sections(for: "hello in turkish", items: [], frecency: [:], now: now)
        guard case .translation(let shown) = landed.first?.rows.first?.kind else { return #expect(Bool(false)) }
        #expect(shown.translation == "merhaba")
        search.translations.store(.sameLanguage, for: query)
        #expect(search.sections(for: "hello in turkish", items: [], frecency: [:], now: now).first?.kind != .translate)
        #expect(search.sections(for: "in", items: [], frecency: [:], now: now).first?.kind != .translate)
    }
}
