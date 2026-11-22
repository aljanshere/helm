import CoreGraphics
import HelmCore
import Testing

struct ModelPickerLayoutTests {
    private let visible = CGRect(x: 0, y: 70, width: 1512, height: 879)
    /// The Model button's box 272 × 36, in the middle of the screen.
    private let box = CGRect(x: 600, y: 500, width: 272, height: 36)

    @Test func theFirstSectionHasNoHeaderOrLine() {
        let layout = ModelPickerLayout.items(groups: [0, 0])
        #expect(layout.items == [.row(index: 0, top: 8), .row(index: 1, top: 44)])
        #expect(layout.height == 88)
    }

    @Test func eachLaterSectionHasALineThenItsHeader() {
        let layout = ModelPickerLayout.items(groups: [0, 2, 2, 3])
        #expect(layout.items == [
            .row(index: 0, top: 8),
            .separator(top: 44), .header(group: 2, top: 53), .row(index: 1, top: 85), .row(index: 2, top: 121),
            .separator(top: 157), .header(group: 3, top: 166), .row(index: 3, top: 198)
        ])
        #expect(layout.height == 242)
    }

    @Test func noOptionsHaveNoItems() {
        #expect(ModelPickerLayout.items(groups: []).items.isEmpty)
    }

    @Test func cardsOpenUnderTheButtonSideBySide() {
        let cards = ModelPickerLayout.cards(below: box, listHeight: 280, detailHeight: 127, visible: visible)
        #expect(cards.list == CGRect(x: 599, y: 212, width: 380, height: 280))
        #expect(cards.detail == CGRect(x: 985, y: 365, width: 200, height: 127))
    }

    @Test func bothShiftLeftJustEnoughForTheDetailCard() {
        let right = box.offsetBy(dx: 500, dy: 0)
        let cards = ModelPickerLayout.cards(below: right, listHeight: 280, detailHeight: 127, visible: visible)
        #expect(cards.detail.maxX == visible.maxX)
        #expect(cards.detail.minX - cards.list.maxX == 6)
        #expect(cards.list.maxY == cards.detail.maxY)
        #expect(cards.list.maxY == right.minY - 8)
    }

    @Test func bothMoveUpOffTheScreenBottom() {
        let low = box.offsetBy(dx: 0, dy: -300)
        let cards = ModelPickerLayout.cards(below: low, listHeight: 280, detailHeight: 127, visible: visible)
        #expect(cards.list.minY == visible.minY)
        #expect(cards.list.maxY == cards.detail.maxY)
    }

    @Test func theListStaysInsideTheScreenLeftEdge() {
        let narrow = CGRect(x: 0, y: 70, width: 500, height: 879)
        let cards = ModelPickerLayout.cards(below: box.offsetBy(dx: -600, dy: 0), listHeight: 280, detailHeight: 127,
                                            visible: narrow)
        #expect(cards.list.minX == narrow.minX)
    }
}
