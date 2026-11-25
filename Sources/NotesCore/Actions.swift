import Foundation

// The notes window's action model as pure data, run by id in NotesUI.
public struct Action: Equatable, Sendable {
    public let id: String
    public let title: String
    /// SF Symbol name.
    public let icon: String
    /// The first shortcut is the one displayed.
    public var shortcuts: [Shortcut] = []
    public var disabled = false
    public var destructive = false
    /// Activating pushes this action panel view instead of running the action.
    public var view: String?
}

public struct ActionSection: Equatable, Sendable {
    public let id: String
    public var title: String?
    public let actions: [Action]
}

public struct ActionMenu: Equatable, Sendable {
    public var searchPlaceholder: String?
    public let sections: [ActionSection]
}

public struct ActionContext: Sendable {
    public var note: (text: String, pinned: Double?)?
    public var isPreviewingDeletedNote: Bool
    public var hasSelection: Bool
    public var isInList: Bool
    public var canNavigateBack: Bool
    public var canNavigateForward: Bool
    public var isWindowAutoSizeEnabled: Bool
    public var zoom: Double

    public init(
        note: (text: String, pinned: Double?)?, isPreviewingDeletedNote: Bool, hasSelection: Bool, isInList: Bool,
        canNavigateBack: Bool, canNavigateForward: Bool, isWindowAutoSizeEnabled: Bool, zoom: Double
    ) {
        self.note = note
        self.isPreviewingDeletedNote = isPreviewingDeletedNote
        self.hasSelection = hasSelection
        self.isInList = isInList
        self.canNavigateBack = canNavigateBack
        self.canNavigateForward = canNavigateForward
        self.isWindowAutoSizeEnabled = isWindowAutoSizeEnabled
        self.zoom = zoom
    }
}

// MARK: - Formats (`MARK_FORMATS`, `HEADINGS`, `BLOCKS`, `LISTS`)

/// Raw value: the action id suffix (`format-<id>`).
public enum MarkFormat: String, CaseIterable, Sendable {
    case bold, italic, strike = "strikethrough", underline, code

    public var title: String {
        switch self {
        case .bold: "Bold"
        case .italic: "Italic"
        case .strike: "Strikethrough"
        case .underline: "Underline"
        case .code: "Code"
        }
    }

    public var icon: String {
        switch self {
        case .bold: "bold"
        case .italic: "italic"
        case .strike: "strikethrough"
        case .underline: "underline"
        case .code: "chevron.left.forwardslash.chevron.right"
        }
    }

    public var shortcut: Shortcut {
        switch self {
        case .bold: .bold
        case .italic: .italic
        case .strike: .strikethrough
        case .underline: .underline
        case .code: .code
        }
    }
}

/// Heading levels 1–6; ids `heading1`…`heading6`.
public let headingShortcuts: [Shortcut] = [.heading1, .heading2, .heading3, .heading4, .heading5, .heading6]

public enum BlockFormat: String, CaseIterable, Sendable {
    case codeBlock, blockquote

    public var title: String { self == .codeBlock ? "Code Block" : "Blockquote" }
    public var icon: String { self == .codeBlock ? "curlybraces" : "text.quote" }
    public var shortcut: Shortcut { self == .codeBlock ? .codeBlock : .blockquote }
}

/// Raw value: the list kind; the action id suffix is `<kind>List`.
public enum ListFormat: String, CaseIterable, Sendable {
    case ordered, bullet, task

    public var id: String { rawValue + "List" }

    public var title: String {
        switch self {
        case .ordered: "Ordered List"
        case .bullet: "Bullet List"
        case .task: "Task List"
        }
    }

    public var icon: String {
        switch self {
        case .ordered: "list.number"
        case .bullet: "list.bullet"
        case .task: "checklist"
        }
    }

    public var shortcut: Shortcut {
        switch self {
        case .ordered: .orderedList
        case .bullet: .bulletList
        case .task: .taskList
        }
    }
}

// MARK: - Menus

public func rootActions(_ ctx: ActionContext) -> [ActionSection] {
    guard let note = ctx.note else { return [] }
    let isEmpty = note.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    // Read-only (deleted-note preview) hides duplicate, pin and the editing section.
    return [
        noteManagement(ctx, isEmpty: isEmpty, isPinned: note.pinned != nil),
        ActionSection(id: "copy-export", actions: [
            Action(id: "find", title: "Find in Note", icon: "magnifyingglass", shortcuts: [.find]),
            Action(
                id: "copy-note-as", title: ctx.hasSelection ? "Copy Selection As…" : "Copy Note As…",
                icon: "doc.on.clipboard", shortcuts: [.copyAs], view: "copy-note-as"
            ),
            Action(id: "copy-deeplink", title: "Copy Deeplink", icon: "doc.on.clipboard", shortcuts: [.copyDeeplink]),
            Action(id: "create-quicklink", title: "Create Quicklink", icon: "link"),
            Action(id: "export", title: "Export…", icon: "square.and.arrow.up", shortcuts: [.export], view: "export")
        ]),
        ctx.isPreviewingDeletedNote ? nil : ActionSection(id: "editing", actions: [
            Action(
                id: "move-list-item-up", title: "Move List Item Up", icon: "arrow.up",
                shortcuts: [.moveListItemUp], disabled: !ctx.isInList
            ),
            Action(
                id: "move-list-item-down", title: "Move List Item Down", icon: "arrow.down",
                shortcuts: [.moveListItemDown], disabled: !ctx.isInList
            ),
            Action(id: "format", title: "Format…", icon: "textformat", shortcuts: [.format], view: "format")
        ]),
        ActionSection(id: "window-settings", actions: [
            Action(
                id: "toggle-auto-sizing",
                title: ctx.isWindowAutoSizeEnabled ? "Disable Window Auto-Sizing" : "Enable Window Auto-Sizing",
                icon: "macwindow", shortcuts: [.autoSize]
            ),
            Action(
                id: "toggle-format-bar", title: "Toggle Format Bar", icon: "textformat", shortcuts: [.toggleFormatBar]
            )
        ]),
        zoomSection(ctx.zoom),
        ActionSection(id: "note-settings", actions: [
            Action(id: "open-settings", title: "Open Notes Settings", icon: "gearshape", shortcuts: [.settings])
        ]),
        ActionSection(id: "note-actions-destructive", actions: [
            Action(
                id: "recently-deleted", title: "Show Recently Deleted Notes", icon: "trash", view: "recently-deleted"
            ),
            Action(id: "delete", title: "Delete Note", icon: "trash", shortcuts: [.delete], destructive: true)
        ])
    ].compactMap(\.self)
}

private func noteManagement(_ ctx: ActionContext, isEmpty: Bool, isPinned: Bool) -> ActionSection {
    let editable = ctx.isPreviewingDeletedNote ? [] : [
        Action(id: "duplicate", title: "Duplicate Note", icon: "plus.square.on.square", shortcuts: [.duplicate],
               disabled: isEmpty),
        Action(
            id: "toggle-pin", title: isPinned ? "Unpin Note" : "Pin Note", icon: isPinned ? "pin.slash" : "pin",
            shortcuts: [.togglePin]
        )
    ]
    return ActionSection(id: "note-management", actions: [
        Action(id: "new", title: "New Note", icon: "plus", shortcuts: [.new], disabled: isEmpty)
    ] + editable + [
        Action(id: "browse", title: "Browse Notes", icon: "doc.on.doc", shortcuts: [.browse], view: "browse"),
        Action(
            id: "go-back", title: "Go Back", icon: "arrow.left.circle", shortcuts: [.goBack, .goBackAlternative],
            disabled: !ctx.canNavigateBack
        ),
        Action(
            id: "go-forward", title: "Go Forward", icon: "arrow.right.circle",
            shortcuts: [.goForward, .goForwardAlternative], disabled: !ctx.canNavigateForward
        )
    ])
}

private func zoomSection(_ zoom: Double) -> ActionSection {
    ActionSection(id: "zoom", actions: [
        Action(
            id: "actual-size", title: "Actual Size", icon: "1.magnifyingglass", shortcuts: [.zoomDefault],
            disabled: zoom == Zoom.default
        ),
        Action(
            id: "zoom-in", title: "Zoom In", icon: "plus.magnifyingglass", shortcuts: [.zoomIn, .zoomInAlternative],
            disabled: zoom >= Zoom.maximum
        ),
        Action(
            id: "zoom-out", title: "Zoom Out", icon: "minus.magnifyingglass", shortcuts: [.zoomOut],
            disabled: zoom <= Zoom.minimum
        )
    ])
}

/// Submenus; a submenu's header title renders as its first section's title. Unknown ids give the root menu.
public func actionMenu(_ view: String, _ ctx: ActionContext) -> ActionMenu {
    switch view {
    case "copy-note-as":
        ActionMenu(sections: [
            ActionSection(
                id: "copy-formats", title: ctx.hasSelection ? "Copy Selection As…" : "Copy Note As…",
                actions: exportFormats("copy")
            )
        ])
    case "export":
        ActionMenu(sections: [ActionSection(id: "export-formats", title: "Export…", actions: exportFormats("export"))])
    case "format":
        ActionMenu(searchPlaceholder: "Search for actions...", sections: [
            ActionSection(
                id: "inline", title: "Inline",
                actions: [Action(id: "format-heading", title: "Heading…", icon: "h.square", view: "format-heading")]
                    + MarkFormat.allCases.map {
                        Action(id: "format-\($0.rawValue)", title: $0.title, icon: $0.icon, shortcuts: [$0.shortcut])
                    }
                    + [Action(id: "format-link", title: "Link", icon: "link", shortcuts: [.link])]
            ),
            ActionSection(id: "block", title: "Block", actions: BlockFormat.allCases.map {
                Action(id: "format-\($0.rawValue)", title: $0.title, icon: $0.icon, shortcuts: [$0.shortcut])
            }),
            ActionSection(id: "list", title: "List", actions: ListFormat.allCases.map {
                Action(id: "format-\($0.id)", title: $0.title, icon: $0.icon, shortcuts: [$0.shortcut])
            })
        ])
    case "format-heading":
        ActionMenu(sections: [
            ActionSection(id: "heading-options", title: "Heading…", actions: headingShortcuts.indices.map {
                Action(id: "heading\($0 + 1)", title: "Heading \($0 + 1)", icon: "h.square",
                       shortcuts: [headingShortcuts[$0]])
            })
        ])
    default:
        ActionMenu(searchPlaceholder: "Search for actions…", sections: rootActions(ctx))
    }
}

private func exportFormats(_ prefix: String) -> [Action] {
    [
        Action(id: "\(prefix)-markdown", title: "Markdown", icon: "m.square"),
        Action(id: "\(prefix)-html", title: "HTML", icon: "chevron.left.forwardslash.chevron.right"),
        Action(id: "\(prefix)-plaintext", title: "Plain Text", icon: "paragraphsign")
    ]
}

public func actionForEvent(_ sections: [ActionSection], keyCode: UInt16, modifiers: Set<Modifier>) -> Action? {
    sections.lazy.flatMap(\.actions).first { action in
        action.shortcuts.contains { $0.matches(keyCode: keyCode, modifiers: modifiers) }
    }
}
