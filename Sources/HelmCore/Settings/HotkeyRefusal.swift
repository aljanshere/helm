import Carbon.HIToolbox

/// Why a recorded hotkey was not saved. Settings shows `message` under the recorder, which keeps the old keys.
public enum HotkeyRefusal: Equatable, Sendable {
    /// The Helm hotkey or a Helm command holds the keys.
    case usedBy(String)
    /// An enabled macOS shortcut, such as Spotlight's ⌘Space, takes the keys before any app sees them.
    case system(KeyCombo)
    /// The recorder never takes the keys (⌘Q, a bare letter), or `RegisterEventHotKey` refused them.
    case notAllowed(KeyCombo)

    private static let spotlight: Set<KeyCombo?> = [KeyCombo("cmd+space"), KeyCombo("opt+cmd+space")]

    /// A Helm owner wins over macOS, because the user can free a Helm hotkey here and a macOS one only in System
    /// Settings.
    public init?(_ combo: KeyCombo, helmOwner: String?, systemShortcuts: Set<KeyCombo>) {
        if let helmOwner {
            self = .usedBy(helmOwner)
        } else if systemShortcuts.contains(combo) {
            self = .system(combo)
        } else {
            return nil
        }
    }

    /// Keys the recorder never takes. Spotlight's ⌘Space is among them, so it still says who holds it.
    public init(recorderRefused combo: KeyCombo, systemShortcuts: Set<KeyCombo>) {
        self = systemShortcuts.contains(combo) ? .system(combo) : .notAllowed(combo)
    }

    public var message: String {
        switch self {
        case .usedBy(let owner): "Used by \(owner)"
        case .system(let combo):
            "\(combo.symbols) is used by \(Self.spotlight.contains(combo) ? "Spotlight" : "macOS")"
        case .notAllowed(let combo): "\(combo.symbols) cannot be a hotkey"
        }
    }
}

extension KeyCombo {
    /// The keys as macOS menus write them, such as `⌥⌘Space`.
    public var symbols: String {
        let glyphs: [(Modifiers, String)] = [(.ctrl, "⌃"), (.opt, "⌥"), (.shift, "⇧"), (.cmd, "⌘")]
        let key = Self.keyNames[keyCode] ?? "key\(keyCode)"
        return glyphs.filter { modifiers.contains($0.0) }.map(\.1).joined()
            + (key.count == 1 ? key.uppercased() : key.prefix(1).uppercased() + key.dropFirst())
    }

    /// Keys macOS always reports with the fn bit, because on a laptop keyboard they are reached through fn.
    private static let fnKeyCodes = functionKeyCodes.union([
        kVK_LeftArrow, kVK_RightArrow, kVK_UpArrow, kVK_DownArrow,
        kVK_Home, kVK_End, kVK_PageUp, kVK_PageDown, kVK_ForwardDelete
    ].map(UInt16.init))

    /// Reads a key from Carbon's code and modifier mask, as `CopySymbolicHotKeys` reports them. A Globe (fn) shortcut
    /// such as fn+⌃F is nil, because Helm's hotkeys carry no fn and the same keys without fn stay free.
    public init?(keyCode: UInt16, carbonModifiers: UInt32) {
        guard carbonModifiers & UInt32(kEventKeyModifierFnMask) == 0 || Self.fnKeyCodes.contains(keyCode) else {
            return nil
        }
        let modifiers = Modifiers.names.filter { carbonModifiers & UInt32($0.carbon) != 0 }
            .reduce(into: Modifiers()) { $0.insert($1.modifier) }
        self.init(keyCode: keyCode, modifiers: modifiers)
    }
}
