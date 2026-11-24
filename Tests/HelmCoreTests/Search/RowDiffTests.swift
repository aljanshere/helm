import HelmCore
import Testing

struct RowDiffTests {
    @Test func sameRowsReplaceNothing() {
        let diff = RowDiff.replaced(["h", "r", "r"], ["h", "r", "r"])
        #expect(diff.removed == 3..<3)
        #expect(diff.inserted == 3..<3)
    }

    @Test func landedFilesAreInsertedAboveTheKeptFallbacks() {
        let diff = RowDiff.replaced(["fallbacks", "r", "r"], ["files", "r", "r", "fallbacks", "r", "r"])
        #expect(diff.removed == 0..<0)
        #expect(diff.inserted == 0..<3)
    }

    @Test func fewerMatchesRemoveOnlyTheRowsThatLeft() {
        let diff = RowDiff.replaced(["h", "r", "r", "r", "h", "r"], ["h", "r", "h", "r"])
        #expect(diff.removed == 2..<4)
        #expect(diff.inserted == 2..<2)
    }

    @Test func aChangeInTheMiddleReplacesOnlyIt() {
        let diff = RowDiff.replaced(["h", "calc", "h", "r"], ["h", "color", "h", "r"])
        #expect(diff.removed == 1..<2)
        #expect(diff.inserted == 1..<2)
    }

    @Test func sharedEndsNeverOverlap() {
        let diff = RowDiff.replaced(["r", "r"], ["r", "r", "r"])
        #expect(diff.removed == 2..<2)
        #expect(diff.inserted == 2..<3)
    }

    @Test func emptyListsInsertOrRemoveAll() {
        #expect(RowDiff.replaced([String](), ["h", "r"]).inserted == 0..<2)
        #expect(RowDiff.replaced(["h", "r"], [String]()).removed == 0..<2)
    }
}
