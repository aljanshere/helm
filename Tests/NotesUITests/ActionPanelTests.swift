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
        #expect(ActionPanelView.frame(for: parent, size: NSSize(width: 320, height: height)) == expected)
    }

    @Test func staysInsideANarrowWindow() {
        // Notes window 300×442 at (100, 100): 284 pt fit between the side margins.
        let parent = NSRect(x: 100, y: 100, width: 300, height: 442)
        let frame = ActionPanelView.frame(for: parent, size: NSSize(width: 320, height: 420))
        #expect(frame == NSRect(x: 108, y: 108, width: 284, height: 346))
    }

    @Test(arguments: [
        (1.0, NSRect(x: 280, y: -100, width: 320, height: 240)),
        (1.2, NSRect(x: 280, y: -148, width: 320, height: 288))
    ])
    func keepsFiveRowsAndHangsBelowAShortWindow(_ zoom: Double, _ expected: NSRect) {
        // Auto-size's 128 pt floor at (100, 100), top at 228: only 32 pt fit under the title row, so the panel keeps
        // its search field and five rows and hangs below the window.
        let parent = NSRect(x: 100, y: 100, width: 680, height: 128)
        let size = NSSize(width: 320, height: 420)
        #expect(ActionPanelView.frame(for: parent, size: size, zoom: zoom) == expected)
    }

    @Test func aShortListKeepsItsOwnHeightInAShortWindow() {
        let parent = NSRect(x: 100, y: 100, width: 680, height: 128)
        let frame = ActionPanelView.frame(for: parent, size: NSSize(width: 320, height: 100))
        #expect(frame == NSRect(x: 280, y: 40, width: 320, height: 100))
    }
}
