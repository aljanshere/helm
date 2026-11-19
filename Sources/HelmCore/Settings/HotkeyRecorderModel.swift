import Foundation

/// The hotkey recorder shows keys live and saves 1.5 s after the last key, or at once on ↵. Backspace clears the
/// hotkey, and Esc drops the pending keys. Modifiers alone show but never save. Only F1–F20 save without ⌘, ⌃ or ⌥.
/// Recording that ends any other way, such as a reserved combo like ⌘W or the window closing, saves the pending keys,
/// because the user already sees them as the hotkey.
public struct HotkeyRecorderModel: Equatable, Sendable {
    public enum Event: Equatable, Sendable {
        /// `end` is the field losing focus or leaving its window.
        case modifiers(Modifiers), key(KeyCombo), tick, end
    }

    public static let saveDelay: TimeInterval = 1.5
    private static let save = KeyCombo(keyCode: KeyCombo.keyCodes["return"] ?? 0, modifiers: [])
    private static let clear = KeyCombo(keyCode: KeyCombo.keyCodes["delete"] ?? 0, modifiers: [])
    private static let cancel = KeyCombo(keyCode: KeyCombo.keyCodes["esc"] ?? 0, modifiers: [])

    public private(set) var saved: KeyCombo?
    public private(set) var candidate: KeyCombo?
    public private(set) var heldModifiers: Modifiers = []
    public private(set) var saveAt: Date?
    /// The keys the last event pressed when they cannot be a hotkey and nothing was pending, so the recorder can say
    /// why it stopped instead of only stopping.
    public private(set) var refused: KeyCombo?

    public init(saved: KeyCombo?) {
        self.saved = saved
    }

    /// Returns true when the event wrote `saved`.
    public mutating func receive(_ event: Event, at now: Date) -> Bool {
        refused = nil
        switch event {
        case .modifiers(let modifiers):
            heldModifiers = modifiers
            return false
        case .key(Self.clear):
            commit(nil)
            return true
        case .key(Self.cancel):
            stop()
            return false
        case .key(Self.save), .end:
            return commitPending()
        case .key(let combo):
            guard Self.accepts(combo) else {
                if candidate == nil { refused = combo }
                return commitPending()
            }
            candidate = combo
            saveAt = now.addingTimeInterval(Self.saveDelay)
            return false
        case .tick:
            guard let candidate, let saveAt, now >= saveAt else { return false }
            commit(candidate)
            return true
        }
    }

    /// What the recorder shows: the pending keys, else the modifiers held so far, else the saved hotkey.
    public var shown: (modifiers: Modifiers, keyCode: UInt16?) {
        if let candidate { return (candidate.modifiers, candidate.keyCode) }
        if !heldModifiers.isEmpty { return (heldModifiers, nil) }
        return (saved?.modifiers ?? [], saved?.keyCode)
    }

    /// A key with no ⌘, ⌃ or ⌥ other than F1–F20 would fire while typing in every app, the panel's own shortcuts
    /// and the standard app keys would stop working, and an unnamed key cannot be stored and read back.
    private static func accepts(_ combo: KeyCombo) -> Bool {
        guard KeyCombo.keyNames[combo.keyCode] != nil, !reserved.contains(combo) else { return false }
        let hasModifier = !combo.modifiers.isDisjoint(with: [.cmd, .ctrl, .opt])
        return hasModifier || KeyCombo.functionKeyCodes.contains(combo.keyCode)
    }

    private static let reserved: Set<KeyCombo> = {
        let panel = ShortcutTable.bindings.filter { $0.shortcut != .toggleLauncher }.map(\.keys)
        let system = ["q", "w", "h", "m", "tab", "space", "c", "v", "x", "a", "z"].compactMap { KeyCombo("cmd+\($0)") }
        return Set(panel + system)
    }()

    private mutating func commitPending() -> Bool {
        guard let candidate else {
            stop()
            return false
        }
        commit(candidate)
        return true
    }

    private mutating func commit(_ combo: KeyCombo?) {
        saved = combo
        stop()
    }

    /// Recording ends here and the field gives up focus, so no key-up of a held modifier arrives later.
    private mutating func stop() {
        candidate = nil
        saveAt = nil
        heldModifiers = []
    }
}
