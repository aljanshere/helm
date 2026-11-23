import CoreGraphics
import HelmCore
import Testing

struct ListSelectionTests {
    private let copy = ItemID("copy")
    private let smartCopy = ItemID("smart-copy")
    private let paste = ItemID("paste")

    @Test func lateRowsMoveTheSelectionToTheNewTopRow() {
        var selection = ListSelection()
        #expect(selection.show([smartCopy, paste], keeping: nil) == smartCopy)
        #expect(selection.show([copy, smartCopy, paste], keeping: selection.picked) == copy)
    }

    @Test func lateRowsKeepTheRowTheUserMovedTo() {
        var selection = ListSelection()
        _ = selection.show([smartCopy, paste], keeping: nil)
        selection.userMoved(to: paste)
        #expect(selection.show([copy, smartCopy, paste], keeping: selection.picked) == paste)
    }

    @Test func theTopRowWinsWhenTheUsersRowLeaves() {
        var selection = ListSelection()
        selection.userMoved(to: paste)
        #expect(selection.show([copy, smartCopy], keeping: selection.picked) == copy)
        #expect(selection.show([smartCopy, copy, paste], keeping: selection.picked) == smartCopy)
    }

    @Test func aNewSearchStartsAtTheTopRow() {
        var selection = ListSelection()
        selection.userMoved(to: paste)
        #expect(selection.show([smartCopy, paste], keeping: nil) == smartCopy)
        #expect(selection.picked == nil)
    }

    @Test func aKeptRowStaysThroughLateRows() {
        var selection = ListSelection()
        #expect(selection.show([copy, paste], keeping: paste) == paste)
        #expect(selection.show([smartCopy, copy, paste], keeping: selection.picked) == paste)
    }

    @Test func aHeldRowThatLeavesSelectsNothingUntilTheUserMoves() {
        var selection = ListSelection()
        _ = selection.show([copy, smartCopy, paste], keeping: nil)
        selection.hold(copy)
        #expect(selection.show([copy, smartCopy, paste], keeping: selection.picked) == copy)
        #expect(selection.show([smartCopy, paste], keeping: selection.picked) == nil)
        #expect(selection.show([paste, smartCopy], keeping: selection.picked) == nil)
        selection.userMoved(to: paste)
        #expect(selection.show([smartCopy, paste], keeping: selection.picked) == paste)
    }

    @Test func aListThatHoldsLeftRowsSelectsNothingWhenTheUsersRowLeaves() {
        var selection = ListSelection()
        selection.holdsLeftRows = true
        _ = selection.show([copy, smartCopy, paste], keeping: nil)
        selection.userMoved(to: paste)
        #expect(selection.show([copy, smartCopy], keeping: selection.picked) == nil)
        #expect(selection.show([smartCopy, copy], keeping: selection.picked) == nil)
        selection.userMoved(to: copy)
        #expect(selection.show([smartCopy, copy], keeping: selection.picked) == copy)
        #expect(selection.show([paste, smartCopy], keeping: nil) == paste)
    }

    @Test func aNewSearchEndsTheHold() {
        var selection = ListSelection()
        selection.hold(copy)
        #expect(selection.show([smartCopy, paste], keeping: nil) == smartCopy)
        #expect(selection.show([paste, smartCopy], keeping: selection.picked) == paste)
    }

    @Test func anArrowMovesFromASelectionThatShows() {
        #expect(ListSelection.arrowStart(selectionShows: true, visible: [2, 3, 4], hovered: 4, down: true) == nil)
    }

    @Test func anArrowAfterScrollingLandsOnTheHoveredRow() {
        #expect(ListSelection.arrowStart(selectionShows: false, visible: [10, 11, 12], hovered: 11, down: true) == 11)
        #expect(ListSelection.arrowStart(selectionShows: false, visible: [10, 11, 12], hovered: 11, down: false) == 11)
    }

    @Test func anArrowAfterScrollingWithoutHoverLandsOnTheVisibleEdge() {
        #expect(ListSelection.arrowStart(selectionShows: false, visible: [10, 11, 12], hovered: nil, down: true) == 10)
        #expect(ListSelection.arrowStart(selectionShows: false, visible: [10, 11, 12], hovered: nil, down: false) == 12)
    }

    @Test func aCellHalfAPointPastTheEdgeStillShowsFully() {
        let shown = CGRect(x: 0, y: 120, width: 640, height: 300)
        #expect(ListSelection.showsFully(CGRect(x: 560.5, y: 120, width: 80, height: 80), in: shown))
        #expect(!ListSelection.showsFully(CGRect(x: 560, y: 100, width: 80, height: 80), in: shown))
    }

    @Test func noRowsSelectNothing() {
        var selection = ListSelection()
        #expect(selection.show([], keeping: copy) == nil)
    }
}
