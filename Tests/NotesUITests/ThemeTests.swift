import Testing
import NotesUI

struct ThemeTests {
    @Test func windowAndPanelRadii() {
        #expect(Theme.windowRadius == 28)
        #expect(Theme.panelRadius == 18)
    }
}
