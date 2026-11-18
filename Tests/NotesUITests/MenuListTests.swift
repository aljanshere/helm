import Testing
import NotesUI

struct MenuListTests {
    private let sections = [
        MenuSection(title: "One", rows: [
            MenuRow(id: "a", title: "Alpha", disabled: true),
            MenuRow(id: "b", title: "Bravo")
        ]),
        MenuSection(title: "Two", rows: [
            MenuRow(id: "c", title: "Charlie"),
            MenuRow(id: "d", title: "Delta", disabled: true)
        ])
    ]

    @Test func selectsFirstEnabledRow() {
        #expect(MenuListModel(sections: sections).selectedID == "b")
        #expect(MenuListModel(sections: sections, selectedID: "c").selectedID == "c")
        #expect(MenuListModel(sections: sections, selectedID: "d").selectedID == "b")
    }

    @Test func movesWrappingAroundAndSkippingDisabled() {
        var model = MenuListModel(sections: sections)
        model.move(by: 1)
        #expect(model.selectedID == "c")
        model.move(by: 1)
        #expect(model.selectedID == "b")
        model.move(by: -1)
        #expect(model.selectedID == "c")
        model.moveToFirst()
        #expect(model.selectedID == "b")
        model.moveToLast()
        #expect(model.selectedID == "c")
    }

    @Test func filteringCollapsesIntoOneUntitledSection() {
        let model = MenuListModel(sections: sections, term: " LT")
        #expect(model.sections.count == 1)
        #expect(model.sections[0].title == nil)
        #expect(model.rows.map(\.id) == ["d"])
        #expect(model.selectedRow == nil)
    }

    @Test func noResultsHasNoSelection() {
        var model = MenuListModel(sections: sections, term: "zzz")
        model.move(by: 1)
        #expect(model.rows.isEmpty)
        #expect(model.selectedID == nil)
    }

    @Test func activatesTheSelectedRow() {
        #expect(MenuListModel(sections: sections, term: "char").selectedRow?.id == "c")
    }
}
