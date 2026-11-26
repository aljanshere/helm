import Foundation
import HelmCore
import Testing

struct SourcePickTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let indonesian = TranslationLanguage(code: "id")
    private let turkish = TranslationLanguage(code: "tr")

    private func card(_ search: RootSearch, _ query: String) -> TranslationCard? {
        let row = search.sections(for: query, items: [], frecency: [:], now: now).first?.rows.first
        guard case .translation(let card) = row?.kind else { return nil }
        return card
    }

    @Test func aPickedSourceNeverShowsTheDetectedTranslation() throws {
        var search = RootSearch()
        let detected = try #require(TranslateQuery("salam in turkish"))
        search.translations.store(.translated("selamlar", source: indonesian, engine: .aiModel), for: detected)
        search.sourcePick = SourcePick(text: "salam", language: .azerbaijani)
        let picked = try #require(card(search, "salam in turkish"))
        #expect(picked.query == TranslateQuery(text: "salam", target: turkish, source: .azerbaijani))
        #expect(picked.outcome == nil)
        #expect(picked.source == .azerbaijani)
        #expect(picked.detected == indonesian)
        var queue = TranslationQueue()
        _ = queue.want(detected, known: { search.translations[$0] })
        #expect(queue.want(picked.query, known: { search.translations[$0] }).start?.query == picked.query)
    }

    @Test func aLandedPickedTranslationMatchesTheShownQuery() {
        var search = RootSearch()
        search.sourcePick = SourcePick(text: "salam", language: .azerbaijani)
        let landed = TranslateQuery(text: "salam", target: turkish, source: .azerbaijani)
        #expect(search.translateQuery(for: "salam in turkish") == landed)
        #expect(search.translateQuery(for: "salam in turkish") != TranslateQuery("salam in turkish"))
    }

    @Test func thePickHoldsUntilTheTextChanges() throws {
        var search = RootSearch()
        search.sourcePick = SourcePick(text: "salam", language: .azerbaijani)
        search.follow("salam in english")
        #expect(card(search, "salam in english")?.source == .azerbaijani)
        search.follow("salamlar in english")
        #expect(search.sourcePick == nil)
        search.follow("salam in english")
        #expect(card(search, "salam in english")?.query.source == nil)
    }

    @Test func thePickHoldsWhileTheTargetIsRetyped() {
        var search = RootSearch()
        search.sourcePick = SourcePick(text: "salam", language: .azerbaijani)
        var query = "salam in turkish"
        for _ in 0..<7 {
            query.removeLast()
            search.follow(query)
        }
        for letter in "russian" {
            query.append(letter)
            search.follow(query)
        }
        #expect(query == "salam in russian")
        #expect(card(search, query)?.source == .azerbaijani)
        search.follow("salamlar in russian")
        #expect(search.sourcePick == nil)
    }

    @Test func anEmptyFieldDropsThePick() {
        var search = RootSearch()
        search.sourcePick = SourcePick(text: "salam", language: .azerbaijani)
        search.follow("s")
        #expect(search.sourcePick != nil)
        search.follow("")
        #expect(search.sourcePick == nil)
        search.follow("salam in turkish")
        #expect(card(search, "salam in turkish")?.query.source == nil)
    }

    @Test func pickingTheDetectedLanguageGoesBackToTheCachedTranslation() throws {
        var search = RootSearch()
        let detected = try #require(TranslateQuery("salam in turkish"))
        search.translations.store(.translated("selamlar", source: indonesian, engine: .aiModel), for: detected)
        search.pickSource(.azerbaijani, for: try #require(card(search, "salam in turkish")))
        search.pickSource(indonesian, for: try #require(card(search, "salam in turkish")))
        #expect(search.sourcePick == nil)
        let shown = try #require(card(search, "salam in turkish"))
        #expect(shown.query == detected)
        #expect(shown.translation == "selamlar")
        var queue = TranslationQueue()
        #expect(queue.want(shown.query, known: { search.translations[$0] }).start == nil)
    }

    @Test func listsEveryLanguageButTheTargetAndMarksTheDetectedOne() throws {
        let query = TranslateQuery(text: "salam", target: turkish)
        let actions = SourceLanguages.actions(for: TranslationCard(query: query, outcome: nil, detected: indonesian))
        #expect(actions.count == TranslationLanguage.listed.count - 1)
        #expect(!actions.contains { $0.title == "Turkish" })
        #expect(actions.contains { $0.title == "Indonesian (Detected)" })
        #expect(Set(actions.map(\.id)).count == actions.count)
        let languages = actions.compactMap { SourceLanguages.language(picking: $0.id) }
        #expect(languages.count == actions.count)
        #expect(SourceLanguages.language(picking: "copyTranslation") == nil)
    }

    @Test func searchMatchesANamePrefixAndACode() {
        let query = TranslateQuery(text: "salam", target: turkish)
        let sections = [ActionSection(title: nil, actions: SourceLanguages.actions(for: TranslationCard(
            query: query, outcome: nil
        )))]
        let first = { (text: String) in
            ActionFilter.filter(sections, by: text).first?.actions.first.flatMap {
                SourceLanguages.language(picking: $0.id)
            }
        }
        #expect(first("aze") == .azerbaijani)
        #expect(first("az") == .azerbaijani)
        #expect(first("Pers")?.code == "fa")
        #expect(first("fa")?.code == "fa")
    }

    @Test func theAIIsToldAPickedSource() {
        let picked = TranslateQuery(text: "salam", target: turkish, source: .azerbaijani)
        #expect(picked.aiInstructions.hasPrefix("Translate the user's message from Azerbaijani into Turkish."))
        #expect(TranslateQuery(text: "salam", target: turkish).aiInstructions.hasPrefix(
            "Translate the user's message into Turkish."
        ))
    }
}
