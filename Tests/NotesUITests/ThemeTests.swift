import Testing
import NotesUI

struct ThemeTests {
    @Test func windowAndPanelRadii() {
        #expect(Theme.windowRadius == 26)
        #expect(Theme.panelRadius == 18)
    }
}
