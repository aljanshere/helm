import HelmCore
import Testing

struct GridPositionTests {
    /// Two sections: 10 cells (a full row of 8 and a row of 2), then 20.
    private let counts = [10, 20]

    private func move(_ section: Int, _ item: Int, _ move: GridPosition.Move) -> GridPosition {
        GridPosition(section: section, item: item).moved(move, counts: counts, columns: 8)
    }

    @Test func rightThenDownFromTheFirstCellReachesIndexNine() {
        let right = move(0, 0, .right)
        #expect(right == GridPosition(section: 0, item: 1))
        #expect(right.moved(.rowBelow, counts: counts, columns: 8) == GridPosition(section: 0, item: 9))
    }

    @Test func downOntoAShorterRowLandsOnItsLastCell() {
        #expect(move(0, 5, .rowBelow) == GridPosition(section: 0, item: 9))
    }

    @Test func downFromTheLastRowKeepsTheColumnInTheNextSection() {
        #expect(move(0, 9, .rowBelow) == GridPosition(section: 1, item: 1))
    }

    @Test func upFromTheFirstRowKeepsTheColumnInThePreviousSectionsLastRow() {
        #expect(move(1, 1, .rowAbove) == GridPosition(section: 0, item: 9))
        #expect(move(1, 6, .rowAbove) == GridPosition(section: 0, item: 9))
    }

    @Test func leftAndRightCrossSections() {
        #expect(move(1, 0, .left) == GridPosition(section: 0, item: 9))
        #expect(move(0, 9, .right) == GridPosition(section: 1, item: 0))
    }

    @Test func movesPastEitherEndStayPut() {
        #expect(move(0, 0, .left) == GridPosition(section: 0, item: 0))
        #expect(move(0, 3, .rowAbove) == GridPosition(section: 0, item: 3))
        #expect(move(1, 19, .right) == GridPosition(section: 1, item: 19))
        #expect(move(1, 17, .rowBelow) == GridPosition(section: 1, item: 17))
    }
}
