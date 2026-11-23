import AppKit
import Testing
import NotesUI

@MainActor
struct ClosablePanelTests {
    @Test func menuCloseRunsOnCloseOnABorderlessPanel() {
        let panel = ClosablePanel(
            contentRect: NSRect(x: 0, y: 0, width: 100, height: 100),
            styleMask: [.borderless, .resizable, .nonactivatingPanel], backing: .buffered, defer: true
        )
        var closes = 0
        panel.onClose = { closes += 1 }
        let close = NSMenuItem(title: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        #expect(panel.validateMenuItem(close))
        panel.performClose(close)
        #expect(closes == 1)
    }
}
