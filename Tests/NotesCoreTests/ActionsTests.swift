import Testing
@testable import NotesCore

struct ActionsTests {
    private func ctx(_ patch: (inout ActionContext) -> Void = { _ in }) -> ActionContext {
        var ctx = ActionContext(
            note: ("Hello", nil), isPreviewingDeletedNote: false, hasSelection: false, isInList: true,
            canNavigateBack: true, canNavigateForward: true, isWindowAutoSizeEnabled: true, zoom: 1.5
        )
        patch(&ctx)
        return ctx
    }

    private func ids(_ ctx: ActionContext) -> [[String]] {
        rootActions(ctx).map { $0.actions.map(\.id) }
    }

    private func disabled(_ ctx: ActionContext) -> [String] {
        rootActions(ctx).flatMap(\.actions).filter(\.disabled).map(\.id)
    }

    private func action(_ id: String, _ ctx: ActionContext) -> Action? {
        rootActions(ctx).flatMap(\.actions).first { $0.id == id }
    }

    @Test func listsSectionsAndActionsInPanelOrder() {
        #expect(rootActions(ctx()).map(\.id) == [
            "note-management", "copy-export", "editing", "window-settings", "zoom", "note-settings",
            "note-actions-destructive"
        ])
        #expect(ids(ctx()) == [
            ["new", "duplicate", "toggle-pin", "browse", "go-back", "go-forward"],
            ["find", "copy-note-as", "copy-deeplink", "create-quicklink", "export"],
            ["move-list-item-up", "move-list-item-down", "format"],
            ["toggle-auto-sizing", "toggle-format-bar"],
            ["actual-size", "zoom-in", "zoom-out"],
            ["open-settings"],
            ["recently-deleted", "delete"]
        ])
    }

    @Test func isEmptyWithoutCurrentNote() {
        #expect(rootActions(ctx { $0.note = nil }).isEmpty)
    }

    @Test func previewHidesDuplicatePinAndEditing() {
        let previewing = ctx { $0.isPreviewingDeletedNote = true }
        #expect(ids(previewing)[0] == ["new", "browse", "go-back", "go-forward"])
        #expect(!rootActions(previewing).map(\.id).contains("editing"))
        #expect(!ids(previewing).joined().contains("format"))
    }

    @Test func enablesEverythingByDefault() {
        #expect(disabled(ctx()).isEmpty)
    }

    @Test func disablesNewDuplicateHistoryAndListMoves() {
        let context = ctx {
            $0.note = ("  \n", nil)
            $0.canNavigateBack = false
            $0.canNavigateForward = false
            $0.isInList = false
        }
        #expect(disabled(context) == [
            "new", "duplicate", "go-back", "go-forward", "move-list-item-up", "move-list-item-down"
        ])
    }

    @Test func disablesZoomAtLimits() {
        #expect(disabled(ctx { $0.zoom = 1 }) == ["actual-size"])
        #expect(disabled(ctx { $0.zoom = 2 }) == ["zoom-in"])
        #expect(disabled(ctx { $0.zoom = 0.75 }) == ["zoom-out"])
    }

    @Test func titlesAndIconsFollowState() {
        let pin = action("toggle-pin", ctx { $0.note = ("a", 1000) })
        #expect(pin?.title == "Unpin Note")
        #expect(pin?.icon == "pin.slash")
        #expect(action("toggle-pin", ctx())?.icon == "pin")
        #expect(action("copy-note-as", ctx { $0.hasSelection = true })?.title == "Copy Selection As…")
        #expect(action("toggle-auto-sizing", ctx { $0.isWindowAutoSizeEnabled = false })?.title
            == "Enable Window Auto-Sizing")
        #expect(action("delete", ctx())?.destructive == true)
    }

    @Test func rootMenuSearchesForActions() {
        #expect(actionMenu("root", ctx()).searchPlaceholder == "Search for actions…")
    }

    @Test func formatSubmenu() {
        let menu = actionMenu("format", ctx())
        #expect(menu.searchPlaceholder == "Search for actions...")
        #expect(menu.sections.map(\.title) == ["Inline", "Block", "List"])
        #expect(menu.sections.map { $0.actions.map(\.id) } == [
            [
                "format-heading", "format-bold", "format-italic", "format-strikethrough", "format-underline",
                "format-code", "format-link"
            ],
            ["format-codeBlock", "format-blockquote"],
            ["format-orderedList", "format-bulletList", "format-taskList"]
        ])
    }

    @Test func otherSubmenus() {
        let copy = actionMenu("copy-note-as", ctx { $0.hasSelection = true })
        #expect(copy.sections.map(\.title) == ["Copy Selection As…"])
        #expect(copy.sections[0].actions.map(\.id) == ["copy-markdown", "copy-html", "copy-plaintext"])
        #expect(actionMenu("export", ctx()).sections[0].actions.map(\.title) == ["Markdown", "HTML", "Plain Text"])
        let heading = actionMenu("format-heading", ctx()).sections[0]
        #expect(heading.title == "Heading…")
        #expect(heading.actions.map(\.id) == ["heading1", "heading2", "heading3"])
        #expect(heading.actions.map { $0.shortcuts[0].displayString } == ["⌥⌘1", "⌥⌘2", "⌥⌘3"])
        #expect(actionMenu("root", ctx()).sections == rootActions(ctx()))
    }

    @Test func actionForEventMatchesPrimaryAndAlternativeShortcuts() {
        let sections = rootActions(ctx())
        let find = { (keyCode: UInt16, modifiers: Set<Modifier>) in
            actionForEvent(sections, keyCode: keyCode, modifiers: modifiers)?.id
        }
        #expect(find(Key.d.rawValue, [.command]) == "duplicate")
        #expect(find(Key.arrowDown.rawValue, [.command, .option]) == "go-back")
        #expect(find(Key.equal.rawValue, [.command]) == "zoom-in")
        #expect(find(Key.x.rawValue, [.control]) == "delete")
        #expect(find(Key.b.rawValue, [.command]) == nil)
    }
}
