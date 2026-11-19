import HelmCore
import Testing

struct MenuPathTests {
    @Test(arguments: [
        (["Format", "Font", "Bold"], "Format › Font › Bold"),
        (["File", "Export", "PDF"], "File › Export › PDF"),
        (["Edit", "Undo"], "Edit › Undo"),
        (["Help"], "Help")
    ])
    func joinsTitlesWithTheChevron(path: [String], display: String) {
        #expect(MenuItemRecord(path: path, shortcut: nil, isEnabled: true).displayPath == display)
    }

    @Test func rowKeepsItsIDAcrossWalksAndTellsSamePathsApart() {
        let bold = MenuItemRecord(path: ["Format", "Font", "Bold"], shortcut: nil, isEnabled: true)
        let first = RootItem(menuItem: bold, occurrence: 0, icon: .symbol("menubar.rectangle"))
        #expect(first.title == "Format › Font › Bold")
        #expect(first.id == RootItem(menuItem: bold, occurrence: 0, icon: .symbol("menubar.rectangle")).id)
        #expect(first.id != RootItem(menuItem: bold, occurrence: 1, icon: .symbol("menubar.rectangle")).id)
    }
}
