import AppKit
import NotesCore
import SwiftUI

/// What the counter counts; the raw value is what is persisted.
enum CounterMode: String {
    case characters, words

    var toggled: Self {
        self == .characters ? .words : .characters
    }

    func label(characters: Int, words: Int) -> String {
        self == .characters ? Format.pluralize(characters, "character") : Format.pluralize(words, "word")
    }
}

/// The bottom bar's menu popovers (BottomBar.tsx `PopoverId`).
enum FormatPopover {
    case heading, format, list

    /// BottomBar.tsx `items`: each row with its shortcut, checked when the caret has its format. Row ids are the
    /// heading level, `MarkFormat` or `ListFormat` raw value.
    func rows(marks: Set<MarkFormat>, block: BlockAttr) -> [MenuRow] {
        switch self {
        case .heading:
            headingShortcuts.indices.map { index in
                Self.row("\(index + 1)", "h.square", "Heading \(index + 1)", headingShortcuts[index],
                         checked: block == .heading(index + 1))
            }
        case .format:
            MarkFormat.allCases.filter { $0 != .code }.map { mark in
                Self.row(mark.rawValue, mark.icon, mark.title, mark.shortcut, checked: marks.contains(mark))
            }
        case .list:
            ListFormat.allCases.map { kind in
                Self.row(kind.rawValue, kind.icon, kind.title, kind.shortcut, checked: block.listFormat == kind)
            }
        }
    }

    private static func row(
        _ id: String, _ icon: String, _ title: String, _ shortcut: Shortcut, checked: Bool
    ) -> MenuRow {
        MenuRow(
            id: id, icon: icon, title: title,
            accessory: checked ? .checkedShortcut(shortcut.glyphs) : .shortcut(shortcut.glyphs)
        )
    }
}

/// The counter in the centre, with share and delete on the left and the dynamic height and format bar toggles on
/// the right while the pointer is over the window. The format bar, when on, takes the counter's place. Its buttons
/// never keep focus: every action hands it back to the editor.
struct BottomBar: View {
    /// ui.ts's localStorage keys.
    static let formatBarVisibleKey = "notes-format-bar-visible"
    static let counterModeKey = "notes-counter-mode"

    /// The side buttons show only while the pointer is over the window.
    let isHovered: Bool
    /// The note's markdown, for Share.
    let shareText: String
    /// Runs a keymap action by id: Link, Delete Note and the dynamic height toggle.
    let onAction: (String) -> Void

    @AppStorage(BottomBar.formatBarVisibleKey) private var isFormatBarVisible = false
    @AppStorage(BottomBar.counterModeKey) private var counterMode = CounterMode.characters
    @AppStorage(WindowAutoSize.enabledKey) private var isDynamicHeight = true
    @State private var popover: FormatPopover?
    private let state = EditorState.shared

    /// ⌥⌘, and the toggle button.
    static func toggleFormatBar(_ defaults: UserDefaults = .standard) {
        defaults.set(!defaults.bool(forKey: formatBarVisibleKey), forKey: formatBarVisibleKey)
    }

    static func toggleCounterMode(_ defaults: UserDefaults = .standard) {
        let mode = defaults.string(forKey: counterModeKey).flatMap(CounterMode.init) ?? .characters
        defaults.set(mode.toggled.rawValue, forKey: counterModeKey)
    }

    /// The list button shows the caret's list kind, bullets otherwise.
    static func listIcon(_ block: BlockAttr) -> String {
        (block.listFormat ?? .bullet).icon
    }

    var body: some View {
        Group {
            if isFormatBarVisible { pill } else { counter }
        }
        .frame(maxWidth: .infinity)
        .overlay(alignment: .leading) {
            if isHovered, !isFormatBarVisible {
                HStack(spacing: 0) {
                    ShareLink(item: shareText) {
                        Image(systemName: "square.and.arrow.up").font(.system(size: 14))
                            .foregroundStyle(Theme.foreground)
                            .frame(width: NotesChrome.size, height: NotesChrome.size).contentShape(Rectangle())
                    }
                    .buttonStyle(NotesChrome.chip)
                    .focusable(false)
                    .help("Share…")
                    NotesChrome.button("trash", Self.help("Delete Note", .delete)) { onAction("delete") }
                }
                .glassEffect(.regular.interactive(), in: .capsule)
                .transition(.opacity)
            }
        }
        .overlay(alignment: .trailing) {
            if isHovered || isFormatBarVisible {
                HStack(spacing: 0) {
                    if !isFormatBarVisible {
                        NotesChrome.button("arrow.up.and.down", "Dynamic Height", isOn: isDynamicHeight) {
                            onAction("toggle-auto-sizing")
                        }
                    }
                    NotesChrome.button(
                        Text("Aa").font(.system(size: 13)), Self.help("Toggle Format Bar", .toggleFormatBar),
                        isOn: isFormatBarVisible
                    ) {
                        Self.toggleFormatBar()
                        focusEditor()
                    }
                }
                .glassEffect(.regular.interactive(), in: .capsule)
                .transition(.opacity)
            }
        }
        .frame(height: NotesChrome.size)
        .padding([.horizontal, .bottom], NotesChrome.inset)
        .onChange(of: popover) {
            if popover == nil { focusEditor() }
        }
        .onChange(of: counterMode) {
            if let textView = state.textView { state.update(textView) }
        }
    }

    private var counter: some View {
        Button {
            Self.toggleCounterMode()
            focusEditor()
        } label: {
            Text(counterMode.label(characters: state.characterCount, words: state.wordCount))
                .font(.system(size: 12))
                .monospacedDigit()
                .foregroundStyle(Theme.foreground.opacity(0.45))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
        }
        .buttonStyle(FormatButtonStyle(shape: AnyShape(Capsule())))
        .focusable(false)
        .help("Toggle between character count and word count")
    }

    private var pill: some View {
        let marks = state.activeMarks
        let block = state.currentBlock
        let isHeading = if case .heading = block { true } else { false }
        let isCodeBlock = if case .code = block { true } else { false }
        return HStack(spacing: 4) {
            menuButton(.heading, "Heading", icon: "h.square", active: isHeading)
            menuButton(
                .format, "Format", icon: "character.cursor.ibeam",
                active: !marks.isDisjoint(with: [.bold, .italic, .strike, .underline])
            )
            iconButton(Self.help("Link", .link), icon: "link", active: state.isInLink) { _ in onAction("format-link") }
            iconButton(
                Self.help(MarkFormat.code.title, .code), icon: MarkFormat.code.icon, active: marks.contains(.code)
            ) { $0.toggleMark(.code) }
            divider
            iconButton(
                Self.help(BlockFormat.codeBlock.title, .codeBlock), icon: BlockFormat.codeBlock.icon,
                active: isCodeBlock
            ) { $0.toggleCodeBlock() }
            iconButton(
                Self.help(BlockFormat.blockquote.title, .blockquote), icon: BlockFormat.blockquote.icon,
                active: block == .quote
            ) { $0.toggleBlockquote() }
            divider
            menuButton(.list, "List", icon: Self.listIcon(block), active: block.listFormat != nil)
        }
        .padding(4)
        .glassEffect(in: .capsule)
    }

    private var divider: some View {
        Divider().frame(height: 16).padding(.horizontal, 4)
    }

    private func iconButton(
        _ help: String, icon: String, active: Bool, action: @escaping (NotesTextView) -> Void
    ) -> some View {
        formatButton(help, active: active) { run(action) } label: {
            Image(systemName: icon).frame(width: 24)
        }
    }

    private func menuButton(_ popover: FormatPopover, _ help: String, icon: String, active: Bool) -> some View {
        formatButton(help, active: active) { self.popover = popover } label: {
            HStack(spacing: 2) {
                Image(systemName: icon)
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
            }
            .padding(.horizontal, 4)
        }
        .popover(
            isPresented: Binding { self.popover == popover } set: { if !$0 { self.popover = nil } },
            arrowEdge: .top
        ) {
            MenuList(
                searchPlaceholder: nil,
                sections: [MenuSection(rows: popover.rows(marks: state.activeMarks, block: state.currentBlock))],
                onActivate: { select(popover, $0) },
                onEscape: { self.popover = nil }
            )
            .frame(width: 240)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// A pill button: primary and filled when the caret has its format.
    private func formatButton(
        _ help: String, active: Bool, action: @escaping () -> Void, @ViewBuilder label: () -> some View
    ) -> some View {
        Button(action: action) {
            label().frame(height: 24).contentShape(Rectangle())
        }
        .buttonStyle(FormatButtonStyle(active: active))
        .focusable(false)
        .help(help)
    }

    /// Heading and list menus close after a choice; the format menu stays open (BottomBar.tsx `select`).
    private func select(_ popover: FormatPopover, _ row: MenuRow) {
        run { textView in
            switch popover {
            case .heading: if let level = Int(row.id) { textView.toggleHeading(level) }
            case .format: if let mark = MarkFormat(rawValue: row.id) { textView.toggleMark(mark) }
            case .list: if let kind = ListFormat(rawValue: row.id) { textView.toggleList(kind) }
            }
        }
        if popover != .format { self.popover = nil }
    }

    /// Runs `command` on the editor, then gives it focus back.
    private func run(_ command: (NotesTextView) -> Void) {
        guard let textView = state.textView else { return }
        command(textView)
        focusEditor()
    }

    private func focusEditor() {
        guard let textView = state.textView else { return }
        textView.window?.makeFirstResponder(textView)
    }

    private static func help(_ label: String, _ shortcut: Shortcut) -> String {
        "\(label) \(shortcut.displayString)"
    }
}

/// A format pill button: primary and filled when the caret has its format, lit in one frame under the pointer, and one
/// step darker while pressed. The notes window's other buttons use the same fill in their own `shape`, `inset` points
/// inside their larger hit area.
struct FormatButtonStyle: ButtonStyle {
    var active = false
    var inset: CGFloat = 0
    var shape = AnyShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

    func makeBody(configuration: Configuration) -> some View {
        Hoverable(
            label: configuration.label, active: active, isPressed: configuration.isPressed, inset: inset, shape: shape
        )
    }

    private struct Hoverable: View {
        let label: ButtonStyleConfiguration.Label
        let active: Bool
        let isPressed: Bool
        let inset: CGFloat
        let shape: AnyShape
        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovered = false

        var body: some View {
            let isLit = isEnabled && (isHovered || isPressed)
            label
                .foregroundStyle(active || isLit ? Theme.foreground : Theme.secondary)
                .opacity(isEnabled ? 1 : 0.5)
                .background {
                    shape
                        .fill(fill(isLit: isLit))
                        .padding(inset)
                }
                .background(PointerHover { isHovered = $0 })
        }

        private func fill(isLit: Bool) -> Color {
            switch (active, isEnabled && isPressed) {
            case (true, true): Theme.pressed
            case (true, false), (false, true): Theme.selection
            case (false, false): isLit ? Theme.hover : .clear
            }
        }
    }
}
