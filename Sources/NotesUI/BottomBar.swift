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

/// One row of a format bar menu: checked when the caret has its format.
struct FormatMenuItem: Identifiable, Equatable {
    /// The heading level, `MarkFormat` or `ListFormat` raw value.
    let id: String
    let icon: String
    let title: String
    let shortcut: Shortcut
    let checked: Bool
}

/// The format bar's pull-down menus.
enum FormatMenu {
    case heading, format, list

    func items(marks: Set<MarkFormat>, block: BlockAttr) -> [FormatMenuItem] {
        switch self {
        case .heading:
            headingShortcuts.indices.map { index in
                FormatMenuItem(id: "\(index + 1)", icon: "\(index + 1).square", title: "Heading \(index + 1)",
                               shortcut: headingShortcuts[index], checked: block == .heading(index + 1))
            }
        case .format:
            MarkFormat.allCases.filter { $0 != .code }.map { mark in
                FormatMenuItem(id: mark.rawValue, icon: mark.icon, title: mark.title, shortcut: mark.shortcut,
                               checked: marks.contains(mark))
            }
        case .list:
            ListFormat.allCases.map { kind in
                FormatMenuItem(id: kind.rawValue, icon: kind.icon, title: kind.title, shortcut: kind.shortcut,
                               checked: block.listFormat == kind)
            }
        }
    }
}

extension Shortcut {
    /// The menu item's key equivalent, shown right-aligned in grey.
    var keyboardShortcut: KeyboardShortcut {
        let flags: [(Modifier, EventModifiers)] = [
            (.control, .control), (.option, .option), (.shift, .shift), (.command, .command)
        ]
        let modifiers = flags.filter { self.modifiers.contains($0.0) }.reduce(EventModifiers()) { $0.union($1.1) }
        return KeyboardShortcut(KeyEquivalent(Character(glyphs[glyphs.count - 1].lowercased())), modifiers: modifiers)
    }
}

/// The counter in the centre, with share and delete on the left and the dynamic height and format bar toggles on
/// the right while the pointer is over the window. The format bar, when on, takes the counter's place in the centre,
/// and its toggle alone stays at the bottom right. Its buttons never keep focus: every action hands it back to the
/// editor.
struct BottomBar: View {
    /// ui.ts's localStorage keys.
    static let formatBarVisibleKey = "notes-format-bar-visible"
    static let counterModeKey = "notes-counter-mode"
    /// Each format bar button is 26 points tall; the pill is as tall as the side controls.
    static let itemSize: CGFloat = 26
    /// Measured: the on toggle is the accent at about 40% over this grey, with the label in the text colour.
    static let toggleBase = Color(nsColor: NSColor(name: nil) { appearance in
        NSColor(white: appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? 0.51 : 0.69, alpha: 1)
    })
    /// The pill fades in over 0.16 s and out over 0.08 s, as measured; under Reduce Motion it shows and hides at once.
    static let pillTransition = AnyTransition.asymmetric(
        insertion: .opacity.animation(.easeOut(duration: 0.16)),
        removal: .opacity.animation(.easeOut(duration: 0.08))
    )

    /// The side buttons show only while the pointer is over the window.
    let isHovered: Bool
    /// The note's markdown, for Share.
    let shareText: String
    /// Runs a keymap action by id: Link, Delete Note and the dynamic height toggle.
    let onAction: (String) -> Void

    @AppStorage(BottomBar.formatBarVisibleKey) private var isFormatBarVisible = false
    @AppStorage(BottomBar.counterModeKey) private var counterMode = CounterMode.characters
    @AppStorage(WindowAutoSize.enabledKey) private var isDynamicHeight = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let state = EditorState.shared

    /// ⌥⌘, and the toggle button.
    static func toggleFormatBar(_ defaults: UserDefaults = .standard) {
        defaults.set(!defaults.bool(forKey: formatBarVisibleKey), forKey: formatBarVisibleKey)
    }

    static func toggleCounterMode(_ defaults: UserDefaults = .standard) {
        let mode = defaults.string(forKey: counterModeKey).flatMap(CounterMode.init) ?? .characters
        defaults.set(mode.toggled.rawValue, forKey: counterModeKey)
    }

    /// Share's 14-point glyph in its round button. The symbol's layout box puts its ink half a point low, so it is
    /// raised by that much to center the ink.
    static var shareGlyph: some View {
        Image(systemName: "square.and.arrow.up").font(.system(size: 14))
            .offset(y: -0.5)
            .frame(width: NotesChrome.size, height: NotesChrome.size)
    }

    /// The list button shows the caret's list kind, a checklist otherwise.
    static func listIcon(_ block: BlockAttr) -> String {
        (block.listFormat ?? .task).icon
    }

    var body: some View {
        Group {
            if isFormatBarVisible { pill.transition(reduceMotion ? .identity : Self.pillTransition) } else { counter }
        }
        .frame(maxWidth: .infinity)
        .overlay(alignment: .leading) {
            if isHovered, !isFormatBarVisible {
                HStack(spacing: 0) {
                    ShareLink(item: shareText) {
                        Self.shareGlyph.foregroundStyle(Theme.foreground).contentShape(Rectangle())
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
            if isFormatBarVisible {
                onToggle.glassEffect(.regular.interactive(), in: .capsule).transition(.opacity)
            } else if isHovered {
                HStack(spacing: 0) {
                    NotesChrome.button("arrow.up.and.down", "Dynamic Height", isOn: isDynamicHeight) {
                        onAction("toggle-auto-sizing")
                    }
                    NotesChrome.button(Text("Aa").font(.system(size: 13)), toggleHelp, action: toggleBar)
                }
                .glassEffect(.regular.interactive(), in: .capsule)
                .transition(.opacity)
            }
        }
        .frame(height: NotesChrome.size)
        .padding([.horizontal, .bottom], NotesChrome.inset)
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
            menuButton(.heading, "Heading", active: isHeading) {
                Text("H").font(.system(size: 15, weight: .semibold))
            }
            menuButton(.format, "Text Style", active: !marks.isDisjoint(with: [.bold, .italic, .strike, .underline])) {
                Image(systemName: "italic")
            }
            iconButton(Self.help("Link", .link), icon: "link", active: state.isInLink) { _ in onAction("format-link") }
            iconButton(
                Self.help(MarkFormat.code.title, .code), icon: MarkFormat.code.icon, active: marks.contains(.code)
            ) { $0.toggleMark(.code) }
            divider
            iconButton(
                Self.help(BlockFormat.blockquote.title, .blockquote), icon: BlockFormat.blockquote.icon,
                active: block == .quote
            ) { $0.toggleBlockquote() }
            iconButton(
                Self.help(BlockFormat.codeBlock.title, .codeBlock), icon: BlockFormat.codeBlock.icon,
                active: isCodeBlock
            ) { $0.toggleCodeBlock() }
            divider
            menuButton(.list, "List", active: block.listFormat != nil) {
                Image(systemName: Self.listIcon(block))
            }
        }
        .font(.system(size: 15))
        .padding(.horizontal, 3)
        .frame(height: NotesChrome.size)
        .glassEffect(.regular.interactive(), in: .capsule)
    }

    /// The on format bar toggle, alone at the bottom right while the bar shows.
    private var onToggle: some View {
        Button(action: toggleBar) {
            Text("Aa").font(.system(size: 13)).foregroundStyle(Theme.foreground.opacity(0.9))
                .frame(width: NotesChrome.size - 4, height: NotesChrome.size - 4)
                .background(Theme.accent.opacity(0.4), in: .circle)
                .background(Self.toggleBase, in: .circle)
                .overlay(Circle().strokeBorder(Theme.accent.opacity(0.6)))
                .frame(width: NotesChrome.size, height: NotesChrome.size)
                .contentShape(Rectangle())
        }
        .buttonStyle(NotesChrome.chip)
        .focusable(false)
        .help(toggleHelp)
        .accessibilityLabel(toggleHelp)
    }

    private var divider: some View {
        Rectangle().fill(Theme.foreground.opacity(0.16)).frame(width: 1, height: 16).padding(.horizontal, 2)
    }

    private var toggleHelp: String {
        Self.help("Toggle Format Bar", .toggleFormatBar)
    }

    private func toggleBar() {
        Self.toggleFormatBar()
        focusEditor()
    }

    private func iconButton(
        _ help: String, icon: String, active: Bool, action: @escaping (NotesTextView) -> Void
    ) -> some View {
        Button { run(action) } label: {
            Image(systemName: icon).frame(width: 28).formatBarItem()
        }
        .buttonStyle(FormatButtonStyle(active: active))
        .focusable(false)
        .help(help)
        .accessibilityLabel(help)
    }

    /// A pull-down of native menu items: a checkmark on the caret's formats, the shortcut in grey on the right.
    private func menuButton(
        _ menu: FormatMenu, _ help: String, active: Bool, @ViewBuilder label: () -> some View
    ) -> some View {
        Menu {
            ForEach(menu.items(marks: state.activeMarks, block: state.currentBlock)) { item in
                Toggle(isOn: Binding { item.checked } set: { _ in select(menu, item) }) {
                    Label(item.title, systemImage: item.icon)
                }
                .labelStyle(.titleAndIcon)
                .keyboardShortcut(item.shortcut.keyboardShortcut)
            }
        } label: {
            HStack(spacing: 2) {
                label()
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
            }
            .padding(.horizontal, 7)
            .formatBarItem()
        }
        .menuStyle(.button)
        .buttonStyle(FormatButtonStyle(active: active))
        .menuIndicator(.hidden)
        .fixedSize()
        .focusable(false)
        .help(help)
        .accessibilityLabel(help)
    }

    private func select(_ menu: FormatMenu, _ item: FormatMenuItem) {
        run { textView in
            switch menu {
            case .heading: if let level = Int(item.id) { textView.toggleHeading(level) }
            case .format: if let mark = MarkFormat(rawValue: item.id) { textView.toggleMark(mark) }
            case .list: if let kind = ListFormat(rawValue: item.id) { textView.toggleList(kind) }
            }
        }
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

private extension View {
    /// A format bar button's face: at least 26 points square, hit anywhere inside.
    func formatBarItem() -> some View {
        frame(minWidth: BottomBar.itemSize, minHeight: BottomBar.itemSize).contentShape(Rectangle())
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
