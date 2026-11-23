import AppKit
import Testing
import NotesUI

@MainActor
struct NotesWindowStyleTests {
    private func window() -> ClosablePanel {
        let panel = ClosablePanel(
            contentRect: NSRect(x: 0, y: 0, width: 440, height: 181), styleMask: NotesWindowStyle.mask,
            backing: .buffered, defer: true
        )
        NotesWindowStyle.apply(to: panel)
        return panel
    }

    /// AppKit gives the resize band outside the frame and the corner handles only to a titled window.
    @Test func resizesFromEdgesAndCornersLikeATitledWindow() {
        #expect(window().styleMask.isSuperset(of: [.titled, .resizable]))
    }

    @Test func glassFillsTheWholeWindowWithNoTitleBarOrButtons() {
        let panel = window()
        #expect(panel.contentRect(forFrameRect: panel.frame) == panel.frame)
        #expect(panel.titleVisibility == .hidden)
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            #expect(panel.standardWindowButton(button)?.isHidden ?? true)
        }
    }

    /// Measured on the reference by dragging each edge by hand: 420 to 620 wide, at least 180 tall.
    @Test func dragByHandStaysWithinTheMeasuredSizes() {
        let panel = window()
        #expect(panel.minSize == NSSize(width: 420, height: 180))
        #expect(panel.maxSize.width == 620)
    }
}
