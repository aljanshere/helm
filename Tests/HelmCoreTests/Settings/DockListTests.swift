import Testing
@testable import HelmCore

struct DockListTests {
    private let ids = ["a", "b", "c"].map(ItemID.init)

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
