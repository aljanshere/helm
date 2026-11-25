import Foundation
import NotesCore
import Testing

struct HeadingFoldTests {
    // # A, text, ## B, text, # C, text
    private let levels: [Int?] = [1, nil, 2, nil, 1, nil]

    @Test func foldHidesUpToTheNextHeadingOfTheSameOrHigherLevel() {
        #expect(HeadingFold.hidden(levels: levels, folded: [0]) == IndexSet(1...3))
        #expect(HeadingFold.hidden(levels: levels, folded: [2]) == IndexSet([3]))
        #expect(HeadingFold.hidden(levels: levels, folded: [4]) == IndexSet([5]))
    }

    @Test func nestedFoldsJoinAndNonHeadingsAreIgnored() {
        #expect(HeadingFold.hidden(levels: levels, folded: [0, 2]) == IndexSet(1...3))
        #expect(HeadingFold.hidden(levels: levels, folded: [1]).isEmpty)
    }

    @Test func aLowerHeadingDoesNotStopTheFold() {
        #expect(HeadingFold.hidden(levels: [3, nil, 2, nil], folded: [0]) == IndexSet([1]))
        #expect(HeadingFold.hidden(levels: [2, 3, nil, 1], folded: [0]) == IndexSet(1...2))
    }

    @Test func hidingNamesTheFoldAndEveryFoldedParent() {
        #expect(HeadingFold.hiding(3, levels: levels, folded: [0, 2]) == [0, 2])
        #expect(HeadingFold.hiding(3, levels: levels, folded: [2, 4]) == [2])
        #expect(HeadingFold.hiding(2, levels: levels, folded: [0, 2]) == [0])
        #expect(HeadingFold.hiding(5, levels: levels, folded: [0, 2]).isEmpty)
        for index in levels.indices {
            #expect(HeadingFold.hiding(index, levels: levels, folded: [0, 2, 4]).isEmpty
                == !HeadingFold.hidden(levels: levels, folded: [0, 2, 4]).contains(index))
        }
    }

    @Test func keysCountEarlierHeadingsWithTheSameText() {
        #expect(HeadingFold.keys(titles: ["A", "B", "A"]) == ["0:A", "0:B", "1:A"])
    }
}
