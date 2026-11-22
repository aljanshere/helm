// Physical-key shortcuts with macOS modifier glyphs.
public enum Modifier: Hashable, Sendable, CaseIterable {
    // Glyph order: ⌃ ⌥ ⇧ ⌘.
    case control, option, shift, command

    var glyph: String {
        switch self {
        case .control: "⌃"
        case .option: "⌥"
        case .shift: "⇧"
        case .command: "⌘"
        }
    }
}

// swiftlint:disable identifier_name
/// Raw value: the macOS virtual key code (kVK_*, US ANSI positions).
public enum Key: UInt16, Hashable, Sendable {
    case a = 0x00, s = 0x01, d = 0x02, f = 0x03, h = 0x04, g = 0x05, z = 0x06, x = 0x07, c = 0x08, v = 0x09
    case b = 0x0B, q = 0x0C, w = 0x0D, e = 0x0E, r = 0x0F, y = 0x10, t = 0x11, o = 0x1F, u = 0x20, i = 0x22
    case p = 0x23, l = 0x25, j = 0x26, k = 0x28, n = 0x2D, m = 0x2E
    case digit1 = 0x12, digit2 = 0x13, digit3 = 0x14, digit4 = 0x15, digit6 = 0x16, digit5 = 0x17
    case digit9 = 0x19, digit7 = 0x1A, digit8 = 0x1C, digit0 = 0x1D
    case equal = 0x18, minus = 0x1B, bracketRight = 0x1E, bracketLeft = 0x21, comma = 0x2B, slash = 0x2C
    case period = 0x2F
    /// shortcut.tsx matches `e.key === "+"` without ⇧, which on a US layout is only the keypad plus.
    case plus = 0x45
    case enter = 0x24, tab = 0x30, space = 0x31, backspace = 0x33, escape = 0x35
    case arrowLeft = 0x7B, arrowRight = 0x7C, arrowDown = 0x7D, arrowUp = 0x7E

    var glyph: String {
        switch self {
        case .enter: "↵"
        case .escape: "Esc"
        case .tab: "⇥"
        case .backspace: "⌫"
        case .space: "␣"
        case .arrowUp: "↑"
        case .arrowDown: "↓"
        case .arrowLeft: "←"
        case .arrowRight: "→"
        case .comma: ","
        case .period: "."
        case .slash: "/"
        case .bracketLeft: "["
        case .bracketRight: "]"
        case .plus: "+"
        case .equal: "="
        case .minus: "-"
        default: String(String(describing: self).trimmingPrefix("digit")).uppercased()
        }
    }
}
// swiftlint:enable identifier_name

public struct Shortcut: Hashable, Sendable {
    public let modifiers: Set<Modifier>
    public let key: Key

    public init(_ key: Key, _ modifiers: Modifier...) {
        self.key = key
        self.modifiers = Set(modifiers)
    }

    /// One glyph per key cap, modifiers first in ⌃ ⌥ ⇧ ⌘ order.
    public var glyphs: [String] {
        Modifier.allCases.filter(modifiers.contains).map(\.glyph) + [key.glyph]
    }

    public var displayString: String {
        glyphs.joined()
    }

    // ponytail: physical US-layout key positions, like shortcut.tsx; map via the layout if non-US layouts matter.
    public func matches(keyCode: UInt16, modifiers: Set<Modifier>) -> Bool {
        keyCode == key.rawValue && modifiers == self.modifiers
    }
}

// shortcuts-CslcL67B.js / notes-window.js key bindings (actions.ts `SHORTCUTS`).
public extension Shortcut {
    static let toggleActionPanel = Shortcut(.k, .command)
    static let browse = Shortcut(.p, .command)
    static let new = Shortcut(.n, .command)
    static let duplicate = Shortcut(.d, .command)
    static let togglePin = Shortcut(.p, .shift, .command)
    static let goBack = Shortcut(.bracketLeft, .command)
    static let goBackAlternative = Shortcut(.arrowDown, .option, .command)
    static let goForward = Shortcut(.bracketRight, .command)
    static let goForwardAlternative = Shortcut(.arrowUp, .option, .command)
    static let find = Shortcut(.f, .command)
    static let copyAs = Shortcut(.c, .shift, .command)
    static let copyDeeplink = Shortcut(.d, .shift, .command)
    static let export = Shortcut(.e, .shift, .command)
    static let moveListItemUp = Shortcut(.arrowUp, .control, .command)
    static let moveListItemDown = Shortcut(.arrowDown, .control, .command)
    static let format = Shortcut(.comma, .shift, .command)
    static let autoSize = Shortcut(.slash, .shift, .command)
    static let toggleFormatBar = Shortcut(.comma, .option, .command)
    static let zoomDefault = Shortcut(.digit0, .command)
    static let zoomIn = Shortcut(.plus, .command)
    static let zoomInAlternative = Shortcut(.equal, .command)
    static let zoomOut = Shortcut(.minus, .command)
    static let settings = Shortcut(.comma, .command)
    static let delete = Shortcut(.x, .control)
    static let bold = Shortcut(.b, .command)
    static let italic = Shortcut(.i, .command)
    static let strikethrough = Shortcut(.s, .shift, .command)
    static let underline = Shortcut(.u, .command)
    static let code = Shortcut(.e, .command)
    static let link = Shortcut(.l, .command)
    static let heading1 = Shortcut(.digit1, .option, .command)
    static let heading2 = Shortcut(.digit2, .option, .command)
    static let heading3 = Shortcut(.digit3, .option, .command)
    static let heading4 = Shortcut(.digit4, .option, .command)
    static let heading5 = Shortcut(.digit5, .option, .command)
    static let heading6 = Shortcut(.digit6, .option, .command)
    static let codeBlock = Shortcut(.c, .option, .command)
    static let blockquote = Shortcut(.b, .shift, .command)
    static let orderedList = Shortcut(.digit7, .shift, .command)
    static let bulletList = Shortcut(.digit8, .shift, .command)
    static let taskList = Shortcut(.digit9, .shift, .command)

    /// ⌘1–⌘9 open the pinned notes.
    static let pinned: [Shortcut] = [
        .digit1, .digit2, .digit3, .digit4, .digit5, .digit6, .digit7, .digit8, .digit9
    ].map { Shortcut($0, .command) }
}
