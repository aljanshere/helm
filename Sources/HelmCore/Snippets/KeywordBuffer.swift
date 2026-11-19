import Carbon.HIToolbox

/// What the keyword tap saw. Every event that moves the caret away from the typed text clears the buffer.
public enum KeywordEvent: Equatable, Sendable {
    case typed(String)
    case backspace
    case click
    case arrow
    case commandShortcut
    case appSwitch
    /// A key that jumps the caret or deletes more than one character: ⌥⌫, ⌘⌫, ⌃A, ⌃E, Home, End, Page Up,
    /// Page Down. The buffer cannot know what it removed or where the caret went.
    case caretJump
}

extension KeywordEvent {
    private static let arrows: Set<Int> = [kVK_LeftArrow, kVK_RightArrow, kVK_UpArrow, kVK_DownArrow]
    private static let jumps: Set<Int> = [kVK_Home, kVK_End, kVK_PageUp, kVK_PageDown]

    /// Reads a key-down. Nil for a key that changes nothing before the caret, such as Shift alone, an F key, or a
    /// dead key's first press.
    public init?(keyCode: Int, modifiers: Modifiers, characters: String) {
        if modifiers.contains(.cmd) {
            self = .commandShortcut
        } else if modifiers.contains(.ctrl) || Self.jumps.contains(keyCode) {
            self = .caretJump
        } else if Self.arrows.contains(keyCode) {
            self = .arrow
        } else if keyCode == kVK_Delete {
            self = modifiers.contains(.opt) ? .caretJump : .backspace
        } else if keyCode == kVK_ForwardDelete || characters.isEmpty {
            return nil
        } else {
            self = .typed(characters)
        }
    }
}

public struct KeywordMatch: Equatable, Sendable {
    public let keyword: String

    public init(keyword: String) {
        self.keyword = keyword
    }

    /// One Backspace per character removes the keyword the user typed.
    public var deleteCount: Int { keyword.count }
}

/// Keeps the last typed characters and reports a keyword the moment the buffer ends with it.
public struct KeywordBuffer: Sendable {
    public static let capacity = 64

    /// Longest first, so `;sig` wins over `sig` when both end the buffer.
    private let keywords: [String]
    public private(set) var text = ""

    public init(keywords: some Sequence<String>) {
        self.keywords = Set(keywords).filter { !$0.isEmpty }.sorted { $0.count > $1.count }
    }

    public mutating func handle(_ event: KeywordEvent) -> KeywordMatch? {
        switch event {
        case .typed(let characters):
            text = String((text + characters).suffix(Self.capacity))
        case .backspace:
            text = String(text.dropLast())
            return nil
        case .click, .arrow, .commandShortcut, .appSwitch, .caretJump:
            text = ""
            return nil
        }
        guard let keyword = keywords.first(where: text.hasSuffix) else { return nil }
        // The expansion replaces the keyword, so its characters must not complete another keyword later.
        text = ""
        return KeywordMatch(keyword: keyword)
    }
}
