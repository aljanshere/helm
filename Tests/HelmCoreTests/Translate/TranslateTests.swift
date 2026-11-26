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

    @Test func matchesAFullNameOrANameStillBeingTyped() {
        #expect(TranslateQuery("hello in japanese")?.target.code == "ja")
        #expect(TranslateQuery("hello in jap")?.target.code == "ja")
        #expect(TranslateQuery("hello in tur")?.target.code == "tr")
        #expect(TranslateQuery("hello in azerbaijani")?.target.code == "az")
        #expect(TranslateQuery("hello in mal")?.target.name == "Malay")
        #expect(TranslateQuery("notes in icelandic")?.target.code == "is")
        #expect(TranslateQuery("hello in polish")?.target.code == "pl")
    }

    @Test func namesFilipinoFarsiAndTraditionalChinese() {
        #expect(TranslateQuery("hello in filipino")?.target.code == "fil")
        #expect(TranslateQuery("hello in farsi")?.target.code == "fa")
        #expect(TranslateQuery("hello in persian")?.target.code == "fa")
        let traditional = TranslateQuery("hello in traditional chinese")?.target
        #expect(traditional?.code == "zh-Hant")
        #expect(traditional?.name == "Traditional Chinese")
        #expect(TranslateQuery("hello in chinese")?.target.code == "zh")
    }

    @Test func leavesPlacesWordsAndTyposAlone() {
        for query in [
            "time in japan", "jobs in germany", "made in japan", "hotels in georgia",
            "hello in englsih", "hello in englishes", "in", "in english", " in english", "hello in", "hello in tu",
            "hello in de", "find in files", "5 km in miles", "255 in hex", "hello english", "hello in xyzzy"
        ] {
            #expect(TranslateQuery(query) == nil, "\(query)")
        }
    }

    @Test func tellsAHalfTypedNameFromAFullOne() {
        #expect(TranslateQuery("hello in japanese")?.isPrefix == false)
        #expect(TranslateQuery("hello in jap")?.isPrefix == true)
        #expect(TranslateQuery("salam in english")?.isPrefix == false)
        #expect(TranslateQuery("hello in jap")?.target.code == "ja")
    }

    @Test func putsAHalfTypedNameUnderTheOtherRows() {
        let google = RootItem(command: Command(
            id: CommandID("helm.search-google"), title: "Search Google", icon: .symbol("globe"), fallback: .takesQuery
        ))
        let preferences = [google.id: ItemPreferences(item: google.id, fallbackOrder: 0)]
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let kinds = { (query: String) in
            RootSearch().sections(for: query, items: [google], frecency: [:], preferences: preferences, now: now)
                .map(\.kind)
        }
        for query in [
            "screenshot in mac", "ssh into mac", "hello world in java", "hotels in tibet", "hotels in gujarat",
            "farms in punjab", "photos in kashmir", "hotels in sindh", "tea in assam", "notes in ice", "hello in jap"
        ] {
            #expect(TranslateQuery(query)?.isPrefix == true, "\(query)")
            #expect(kinds(query) == [.fallback(term: query), .translate], "\(query)")
        }
        #expect(kinds("hello in japanese") == [.translate, .fallback(term: "hello in japanese")])
    }

    @Test func speaksAndTranslatesNorwegianAsBokmal() {
        #expect(TranslateQuery("hello in norwegian")?.target.systemCode == "nb")
        #expect(TranslationLanguage(code: "zh-Hant").systemCode == "zh-Hant")
    }
}

struct TranslationQueueTests {
    private let hello = TranslateQuery(text: "hello", target: .azerbaijani)
    private let world = TranslateQuery(text: "world", target: .azerbaijani)

    @Test func aFailureIsNotRetriedUntilTheQueryChanges() throws {
        var queue = TranslationQueue()
        var outcomes: [TranslateQuery: TranslationOutcome] = [:]
        let first = try #require(queue.want(hello, known: { outcomes[$0] }).start)
        outcomes[hello] = .failed("Add an AI Provider in Settings to Translate")
        let landing = queue.land(first, known: { outcomes[$0] })
        #expect(landing == .landed(next: nil))
        var retries = 0
        for _ in 1...100 where queue.want(hello, known: { outcomes[$0] }).start != nil {
            retries += 1
        }
        #expect(retries == 0)
        let next = try #require(queue.want(world, known: { outcomes[$0] }).start)
        #expect(next.query == world)
        outcomes[world] = .failed("x")
        let nextLanding = queue.land(next, known: { outcomes[$0] })
        #expect(nextLanding == .landed(next: nil))
        let back = queue.want(hello, known: { outcomes[$0] })
        #expect(back.start?.query == hello)
    }

    /// Plays Translator's loop: every job fails at once, its landing refreshes root search, and the refresh wants the
    /// query on screen again, up to 100 rounds a query. Returns how many translations started.
    private func attempts(typing queries: [TranslateQuery]) -> Int {
        var queue = TranslationQueue()
        var outcomes: [TranslateQuery: TranslationOutcome] = [:]
        var started = 0
        for query in queries {
            var job = queue.want(query, known: { outcomes[$0] }).start
            for _ in 1...100 {
                guard let running = job else { break }
                started += 1
                outcomes[running.query] = .failed("Add an AI Provider in Settings to Translate")
                let landing = queue.land(running, known: { outcomes[$0] })
                guard case .landed(let next) = landing else { break }
                job = next ?? queue.want(query, known: { outcomes[$0] }).start
            }
        }
        return started
    }

    @Test func aFailureStartsOneTranslationPerQueryChange() {
        #expect(attempts(typing: [hello]) == 1)
        #expect(attempts(typing: [hello, hello, hello]) == 1)
        #expect(attempts(typing: [hello, world, hello]) == 3)
    }

    @Test func runsOneAtATimeAndThenTheNewest() throws {
        var queue = TranslationQueue()
        let first = try #require(queue.want(hello, known: { _ in nil }).start)
        let whileRunning = queue.want(world, known: { _ in nil })
        #expect(!whileRunning.cancel)
        #expect(whileRunning.start == nil)
        let landing = queue.land(first, known: { _ in nil })
        guard case .landed(let next) = landing else { return #expect(Bool(false)) }
        #expect(next?.query == world)
    }

    @Test func aNewQueryCancelsAnAITranslationWaitingForATypingPause() throws {
        var queue = TranslationQueue()
        let first = try #require(queue.want(hello, known: { _ in nil }).start)
        let waits = queue.waitForAI(first)
        #expect(waits)
        let change = queue.want(world, known: { _ in nil })
        #expect(change.cancel)
        #expect(change.start?.query == world)
        let landing = queue.land(first, known: { _ in nil })
        #expect(landing == .replaced)
    }

    @Test func aQueryWithATranslationDoesNotStart() {
        var queue = TranslationQueue()
        let change = queue.want(hello, known: { _ in .sameLanguage })
        #expect(change.start == nil)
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
