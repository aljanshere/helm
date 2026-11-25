import AppKit
import NotesCore
import SwiftUI

public extension KeymapContext {
    /// The notes window's state, captured when the action panel opens.
    var actionContext: ActionContext {
        var context = Keymap.actionContext(self)
        context.isPreviewingDeletedNote = store.previewingDeletedNote != nil
        return context
    }
}

/// The action panel's view stack (ActionPanel.tsx + commands.ts): `root`, `browse`, `recently-deleted`, `settings`, or
/// an `actionMenu` submenu id.
@MainActor @Observable
public final class ActionPanelModel {
    public private(set) var stack: [String] = []
    public private(set) var context: ActionContext?
    /// Counts `show` calls, so a reopen while the last close still fades out starts with fresh views.
    public private(set) var opens = 0
    /// A leaf action was chosen: the window hides first, then the notes window runs it.
    @ObservationIgnored public var onAction: (String) -> Void = { _ in }
    @ObservationIgnored public var onClose: () -> Void = {}
    /// The window the panel opened over; alerts for its rows are sheets on it.
    @ObservationIgnored public weak var notesWindow: NSWindow?
    /// The top view's own keys (Browse's row shortcuts), tried before the root actions' shortcuts.
    @ObservationIgnored public var onViewKey: ((NSEvent) -> Bool)?

    public init() {}

    public func show(_ view: String, context: ActionContext) {
        self.context = context
        stack = [view]
        opens += 1
    }

    public func reset() {
        stack = []
    }

    /// Esc: back to the previous view, or close from the first one.
    public func pop() {
        guard stack.count > 1 else { return onClose() }
        stack.removeLast()
    }

    /// Views push onto the stack; other actions close the panel and run in the notes window.
    public func activate(_ action: Action) {
        guard !action.disabled else { return }
        if let view = action.view {
            stack.append(view)
        } else {
            onAction(action.id)
        }
    }

    /// ActionPanel.tsx key handling: ⌘K closes; a root action's shortcut activates it (or closes if it opens the
    /// current view).
    public func handle(_ event: NSEvent) -> Bool {
        if Shortcut.toggleActionPanel.matches(event) {
            onClose()
            return true
        }
        if onViewKey?(event) == true { return true }
        guard let context,
              let action = actionForEvent(
                  rootActions(context), keyCode: event.keyCode, modifiers: event.shortcutModifiers
              ),
              !action.disabled
        else { return false }
        if action.view != nil, action.view == stack.last {
            onClose()
        } else {
            activate(action)
        }
        return true
    }
}

public struct ActionPanelView: View {
    public static let width: CGFloat = 320
    public static let maxHeight: CGFloat = 420
    /// The search field, the list's padding and five 36 pt rows.
    public static let minHeight: CGFloat = MenuList.searchHeight + 16 + 5 * 36

    let model: ActionPanelModel
    let store: NoteStore
    let settings: NotesCore.Settings
    /// The content's natural height; the window caps it at `maxHeight`.
    let onHeightChange: (CGFloat) -> Void

    public init(
        model: ActionPanelModel, store: NoteStore, settings: NotesCore.Settings,
        onHeightChange: @escaping (CGFloat) -> Void
    ) {
        self.model = model
        self.store = store
        self.settings = settings
        self.onHeightChange = onHeightChange
    }

    /// In AppKit coordinates: centred on the notes window with its top 88 pt below the notes window's top, under the
    /// title row and the top-right pill, and shrunk to stay 8 pt above the window's bottom (its list scrolls). It never
    /// shrinks below `minHeight` (× zoom), so in a shorter window it hangs below the bottom, and in a narrower window
    /// it overhangs the sides. It stays 8 pt inside `screen` (the visible frame): near the screen's bottom it moves
    /// up over the window's title row, keeping its search field and rows on screen.
    public static func frame(for parent: NSRect, size: NSSize, zoom: CGFloat = 1, screen: NSRect) -> NSRect {
        let width = min(size.width, screen.width - 16)
        let height = min(size.height, max(parent.height - 88 - 8, minHeight * zoom), screen.height - 16)
        let left = parent.midX - width / 2
        let bottom = parent.maxY - 88 - height
        return NSRect(
            x: min(max(left, screen.minX + 8), screen.maxX - 8 - width),
            y: min(max(bottom, screen.minY + 8), screen.maxY - 8 - height),
            width: width,
            height: height
        )
    }

    public var body: some View {
        if let top = model.stack.last, let context = model.context {
            menu(top, context).id("\(model.opens) \(top)")
        }
    }

    @ViewBuilder
    private func menu(_ top: String, _ context: ActionContext) -> some View {
        switch top {
        case "browse":
            BrowseView(store: store, model: model, onHeightChange: onHeightChange)
        case "recently-deleted":
            RecentlyDeletedView(store: store, model: model, onHeightChange: onHeightChange)
        case "settings":
            SettingsView(settings: settings, onClose: model.onClose, onHeightChange: onHeightChange)
        default:
            let menu = actionMenu(top, context)
            let actions = menu.sections.flatMap(\.actions)
            MenuList(
                searchPlaceholder: menu.searchPlaceholder ?? "Search…",
                sections: menu.sections.map(Self.menuSection),
                onActivate: { row in
                    if let action = actions.first(where: { $0.id == row.id }) { model.activate(action) }
                },
                onEscape: { model.pop() },
                onHeightChange: onHeightChange
            )
        }
    }

    private static func menuSection(_ section: ActionSection) -> MenuSection {
        MenuSection(title: section.title, rows: section.actions.map { action in
            MenuRow(
                id: action.id, icon: action.icon, title: action.title,
                accessory: action.shortcuts.first.map { .shortcut($0.glyphs) } ?? .none,
                disabled: action.disabled, destructive: action.destructive
            )
        })
    }
}
