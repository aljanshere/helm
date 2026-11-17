import HelmCore
import Testing

struct RankKeyTests {
    private static func key(
        exactAlias: Bool = false, exactSearchTerm: Bool = false, exactTitle: Bool = false, aliasPrefix: Bool = false,
        searchTermPrefix: Bool = false, fuzzyScore: Int = 500, frecency: Double = 1, typePriority: Int = 4,
        title: String = "Beta"
    ) -> RankKey {
        RankKey(
            exactAlias: exactAlias, exactSearchTerm: exactSearchTerm, exactTitle: exactTitle, aliasPrefix: aliasPrefix,
            searchTermPrefix: searchTermPrefix, fuzzyScore: fuzzyScore, frecency: frecency,
            typePriority: typePriority, collationKey: title
        )
    }

    private static let beatsEveryFieldBelowExactTitle = key(
        aliasPrefix: true, searchTermPrefix: true, fuzzyScore: 999, frecency: 500, typePriority: 5, title: "Alpha"
    )

    @Test func exactAliasWins() {
        #expect(Self.key(exactAlias: true) < Self.key(
            exactSearchTerm: true, exactTitle: true, aliasPrefix: true, searchTermPrefix: true, fuzzyScore: 999,
            frecency: 500, typePriority: 5, title: "Alpha"
        ))
    }

    @Test func exactSearchTermWinsWhenAliasesTie() {
        #expect(Self.key(exactSearchTerm: true) < Self.key(
            exactTitle: true, aliasPrefix: true, searchTermPrefix: true, fuzzyScore: 999, frecency: 500,
            typePriority: 5, title: "Alpha"
        ))
    }

    @Test func exactTitleWinsWhenTermsTie() {
        #expect(Self.key(exactTitle: true) < Self.beatsEveryFieldBelowExactTitle)
    }

    @Test func aliasPrefixWinsWhenTitlesTie() {
        #expect(Self.key(aliasPrefix: true) < Self.key(
            searchTermPrefix: true, fuzzyScore: 999, frecency: 500, typePriority: 5, title: "Alpha"
        ))
    }

    @Test func searchTermPrefixWinsWhenAliasPrefixesTie() {
        #expect(Self.key(searchTermPrefix: true) < Self.key(
            fuzzyScore: 999, frecency: 500, typePriority: 5, title: "Alpha"
        ))
    }

    @Test func higherFuzzyScoreWinsWhenPrefixesTie() {
        #expect(Self.key(fuzzyScore: 600) < Self.key(fuzzyScore: 599, frecency: 500, typePriority: 5, title: "Alpha"))
    }

    @Test func higherFrecencyWinsWhenScoresTie() {
        #expect(Self.key(frecency: 2) < Self.key(frecency: 1.5, typePriority: 5, title: "Alpha"))
    }

    @Test func higherTypePriorityWinsWhenFrecencyTies() {
        #expect(Self.key(typePriority: 5) < Self.key(typePriority: 4, title: "Alpha"))
    }

    @Test func titleCollationDecidesLastWithNumbersInOrder() {
        #expect(Self.key(title: "Alpha") < Self.key(title: "Beta"))
        #expect(Self.key(title: "Item 2") < Self.key(title: "Item 10"))
        #expect(!(Self.key(title: "Beta") < Self.key(title: "Beta")))
    }
}
