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

    @Test func staysInsideAShortNarrowWindow() {
        // Notes window 300×200 at (100, 100): 104 pt fit under the title row, 284 pt between the side margins.
        let parent = NSRect(x: 100, y: 100, width: 300, height: 200)
        let frame = ActionPanelView.frame(for: parent, size: NSSize(width: 320, height: 420))
        #expect(frame == NSRect(x: 108, y: 108, width: 284, height: 104))
    }
}
