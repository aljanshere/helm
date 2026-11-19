import AppKit
import NotesCore
import Testing
import NotesUI

@MainActor
struct ActionPanelTests {
    private let context = ActionContext(
        note: ("Hello", nil), isPreviewingDeletedNote: false, hasSelection: false, isInList: false,
        canNavigateBack: false, canNavigateForward: false, isWindowAutoSizeEnabled: true, zoom: 1
    )

    private func action(_ id: String, in view: String = "root") throws -> Action {
        try #require(actionMenu(view, context).sections.flatMap(\.actions).first { $0.id == id })
    }

    @Test func pushesViewsAndPopsBackToClose() throws {
        let model = ActionPanelModel()
        var closed = 0
        model.onClose = { closed += 1 }
        model.show("root", context: context)
        model.activate(try action("format"))
        model.activate(try action("format-heading", in: "format"))
        #expect(model.stack == ["root", "format", "format-heading"])
        model.pop()
        model.pop()
        #expect(model.stack == ["root"])
        #expect(closed == 0)
        model.pop()
        #expect(closed == 1)
        model.reset()
        #expect(model.stack.isEmpty)
    }

    @Test func leafActionsRunAndDisabledOnesDoNot() throws {
        let model = ActionPanelModel()
        var ran: [String] = []
        model.onAction = { ran.append($0) }
        model.show("root", context: context)
        model.activate(try action("go-back"))
        model.activate(try action("toggle-pin"))
        #expect(ran == ["toggle-pin"])
        #expect(model.stack == ["root"])
    }

    @Test func commandKClosesAndRootShortcutsRun() throws {
        let model = ActionPanelModel()
        var closed = 0
        var ran: [String] = []
        model.onClose = { closed += 1 }
        model.onAction = { ran.append($0) }
        model.show("browse", context: context)
        let key = { (keyCode: UInt16) in
            try #require(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0, windowNumber: 0,
                context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: keyCode
            ))
        }
        #expect(model.handle(try key(Key.p.rawValue)))
        #expect(closed == 1)
        #expect(model.handle(try key(Key.k.rawValue)))
        #expect(closed == 2)
        #expect(model.handle(try key(Key.d.rawValue)))
        #expect(ran == ["duplicate"])
    }

    @Test(arguments: [
        (100.0, NSRect(x: 280, y: 354, width: 320, height: 100)),
        (346.0, NSRect(x: 280, y: 108, width: 320, height: 346)),
        (420.0, NSRect(x: 280, y: 108, width: 320, height: 346))
    ])
    func placesCentredUnderTheTitleRow(_ height: Double, _ expected: NSRect) {
        // Notes window 680×442 at (100, 100), top at 542: the panel's top sits 88 pt below it at any height, and a
        // taller panel stops 8 pt above the window's bottom.
        let parent = NSRect(x: 100, y: 100, width: 680, height: 442)
        let frame = ActionPanelView.frame(for: parent, size: NSSize(width: 320, height: height), screen: screen)
        #expect(frame == expected)
    }

    /// The VM's 1024×1000 screen below a 25 pt menu bar, in AppKit coordinates.
    private let screen = NSRect(x: 0, y: 0, width: 1024, height: 975)

    @Test(arguments: [
        (1.0, NSRect(x: 158, y: 108, width: 320, height: 346)),
        (1.2, NSRect(x: 126, y: 108, width: 384, height: 346))
    ])
    func followsZoomAndOverhangsANarrowWindow(_ zoom: Double, _ expected: NSRect) {
        // Notes window 336×442 at (150, 100): the panel keeps its zoomed width and overhangs both sides evenly.
        let parent = NSRect(x: 150, y: 100, width: 336, height: 442)
        let size = NSSize(width: 320 * zoom, height: 420 * zoom)
        #expect(ActionPanelView.frame(for: parent, size: size, zoom: zoom, screen: screen) == expected)
    }

    @Test(arguments: [
        (1.0, NSRect(x: 280, y: -100, width: 320, height: 240)),
        (1.2, NSRect(x: 248, y: -148, width: 384, height: 288))
    ])
    func keepsFiveRowsAndHangsBelowAShortWindow(_ zoom: Double, _ expected: NSRect) {
        // Auto-size's 128 pt floor at (100, 100), top at 228: only 32 pt fit under the title row, so the panel keeps
        // its search field and five rows and hangs below the window (the screen here reaches far below it).
        let parent = NSRect(x: 100, y: 100, width: 680, height: 128)
        let size = NSSize(width: 320 * zoom, height: 420 * zoom)
        let tall = NSRect(x: 0, y: -1000, width: 1024, height: 1975)
        #expect(ActionPanelView.frame(for: parent, size: size, zoom: zoom, screen: tall) == expected)
    }

    @Test(arguments: [
        (1.0, NSRect(x: 340, y: 8, width: 320, height: 240)),
        (1.2, NSRect(x: 308, y: 8, width: 384, height: 288))
    ])
    func movesUpOverAShortWindowAtTheScreenBottom(_ zoom: Double, _ expected: NSRect) {
        // The re-verify case: a 460×154 window resting on the screen's bottom edge. Hanging below it would put every
        // row off screen, so the panel rises to 8 pt above the bottom and covers the window's title row instead.
        let parent = NSRect(x: 270, y: 0, width: 460, height: 154)
        let size = NSSize(width: 320 * zoom, height: 420 * zoom)
        let frame = ActionPanelView.frame(for: parent, size: size, zoom: zoom, screen: screen)
        #expect(frame == expected)
        #expect(screen.insetBy(dx: 8, dy: 8).contains(frame))
    }

    @Test(arguments: [1.0, 1.2])
    func staysUnderTheTitleRowOfATallWindowAtTheScreenTop(_ zoom: Double) {
        // A window filling the screen: the panel's top stays 88 pt under the window's top, its full height fits.
        let parent = screen
        let size = NSSize(width: 320 * zoom, height: 420 * zoom)
        let frame = ActionPanelView.frame(for: parent, size: size, zoom: zoom, screen: screen)
        #expect(frame == NSRect(x: 512 - 160 * zoom, y: 975 - 88 - 420 * zoom, width: 320 * zoom, height: 420 * zoom))
    }

    @Test func keepsInsideTheScreenSidesForAWindowAtTheEdge() {
        // A 336 pt window flush with the screen's right edge at zoom 1.2: the 384 pt panel shifts left to 8 pt inside.
        let parent = NSRect(x: 688, y: 300, width: 336, height: 442)
        let size = NSSize(width: 384, height: 504)
        let frame = ActionPanelView.frame(for: parent, size: size, zoom: 1.2, screen: screen)
        #expect(frame == NSRect(x: 632, y: 308, width: 384, height: 346))
    }

    @Test func aShortListKeepsItsOwnHeightInAShortWindow() {
        let parent = NSRect(x: 100, y: 100, width: 680, height: 128)
        let frame = ActionPanelView.frame(for: parent, size: NSSize(width: 320, height: 100), screen: screen)
        #expect(frame == NSRect(x: 280, y: 40, width: 320, height: 100))
    }
}
