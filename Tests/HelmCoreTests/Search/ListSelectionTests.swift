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

    @Test func noRowsSelectNothing() {
        var selection = ListSelection()
        #expect(selection.show([], keeping: copy) == nil)
    }
}
