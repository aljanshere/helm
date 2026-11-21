import Testing
@testable import HelmCore

struct DockListTests {
    private let ids = ["a", "b", "c"].map(ItemID.init)

    @Test func resolvingDropsUnknownAndRepeatedIdsAndKeepsTheOrder() {
        let saved = ["c", "gone", "a", "c", "a"].map(ItemID.init)
        #expect(DockList.resolved(saved, known: Set(ids)) == ["c", "a"].map(ItemID.init))
    }

    @Test func unknownIdsDoNotCountTowardAFullDock() {
        let known = (0..<DockList.maximumCount).map { ItemID("\($0)") }
        let saved = known.dropLast() + ["gone"].map(ItemID.init)
        let resolved = DockList.resolved(Array(saved), known: Set(known))
        #expect(DockList.toggling(known[known.count - 1], in: resolved)?.count == DockList.maximumCount)
    }

    @Test func anAppThatComesBackPastAFullDockStaysHidden() {
        let saved = (0...DockList.maximumCount).map { ItemID("\($0)") }
        let resolved = DockList.resolved(saved, known: Set(saved))
        #expect(resolved == Array(saved.prefix(DockList.maximumCount)))
        #expect(DockList.toggling(ItemID("new"), in: resolved) == nil)
    }

    @Test func savingAnEditKeepsIdsNoKnownItemNamesYet() {
        // Before the first app scan ends only commands are known, so a docked app must survive an edit.
        let saved = ["a", "app:calc", "b", "app:calc"].map(ItemID.init)
        let edited = DockList.toggling(ItemID("b"), in: DockList.resolved(saved, known: Set(ids)))!
        #expect(DockList.saving(edited, over: saved, known: Set(ids)) == ["a", "app:calc"].map(ItemID.init))
    }

    @Test func togglingRemovesAnItemInTheDockAndAddsAnotherAtTheEnd() {
        #expect(DockList.toggling(ItemID("b"), in: ids) == ["a", "c"].map(ItemID.init))
        #expect(DockList.toggling(ItemID("d"), in: ids) == ["a", "b", "c", "d"].map(ItemID.init))
    }

    @Test func aFullDockRefusesAnotherItemButStillRemoves() {
        let full = (0..<DockList.maximumCount).map { ItemID("\($0)") }
        #expect(DockList.toggling(ItemID("new"), in: full) == nil)
        #expect(DockList.toggling(ItemID("0"), in: full)?.count == DockList.maximumCount - 1)
    }

    @Test func movingStopsAtEitherEndAndIgnoresItemsOutsideTheDock() {
        #expect(DockList.moving(ItemID("c"), by: -1, in: ids) == ["a", "c", "b"].map(ItemID.init))
        #expect(DockList.moving(ItemID("a"), by: -1, in: ids) == ids)
        #expect(DockList.moving(ItemID("c"), by: 1, in: ids) == ids)
        #expect(DockList.moving(ItemID("z"), by: 1, in: ids) == ids)
    }
}
