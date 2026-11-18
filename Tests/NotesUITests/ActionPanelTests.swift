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
        (100.0, NSRect(x: 280, y: 100, width: 320, height: 100)),
        (354.0, NSRect(x: 280, y: 100, width: 320, height: 354)),
        (420.0, NSRect(x: 280, y: 34, width: 320, height: 420))
    ])
    func placesCentredOverTheBottomEdge(_ height: Double, _ expected: NSRect) {
        // Notes window 680×442 at (100, 100): the panel's top is capped 88 pt below the notes window's top.
        let parent = NSRect(x: 100, y: 100, width: 680, height: 442)
        #expect(ActionPanelView.frame(for: parent, size: NSSize(width: 320, height: height)) == expected)
    }
}
