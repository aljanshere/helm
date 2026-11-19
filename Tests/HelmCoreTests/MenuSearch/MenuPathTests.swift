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
}
