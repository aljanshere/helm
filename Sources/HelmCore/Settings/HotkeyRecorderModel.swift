import Foundation

/// The hotkey recorder shows keys live and saves 1.5 s after the last key, or at once on ↵. Backspace clears the
/// hotkey, and Esc drops the pending keys. Modifiers alone show but never save, and only F1–F20 save without one.
public struct HotkeyRecorderModel: Equatable, Sendable {
    public enum Event: Equatable, Sendable {
        case modifiers(Modifiers), key(KeyCombo), tick
    }

    public static let saveDelay: TimeInterval = 1.5
    private static let save = KeyCombo(keyCode: KeyCombo.keyCodes["return"] ?? 0, modifiers: [])
    private static let clear = KeyCombo(keyCode: KeyCombo.keyCodes["delete"] ?? 0, modifiers: [])
    private static let cancel = KeyCombo(keyCode: KeyCombo.keyCodes["esc"] ?? 0, modifiers: [])

    public private(set) var saved: KeyCombo?
    public private(set) var candidate: KeyCombo?
    public private(set) var heldModifiers: Modifiers = []
    public private(set) var saveAt: Date?

    public init(saved: KeyCombo?) {
        self.saved = saved
    }

    /// Returns true when the event wrote `saved`.
    public mutating func receive(_ event: Event, at now: Date) -> Bool {
        switch event {
        case .modifiers(let modifiers):
            heldModifiers = modifiers
            return false
        case .key(Self.clear):
            commit(nil)
            return true
        case .key(Self.cancel):
            candidate = nil
            saveAt = nil
            return false
        case .key(Self.save):
            guard let candidate else { return false }
            commit(candidate)
            return true
        case .key(let combo):
            // A bare key other than F1–F20 would fire while typing in every app, and an unnamed key cannot be
            // stored and read back.
            guard !combo.modifiers.isEmpty || KeyCombo.functionKeyCodes.contains(combo.keyCode),
                  KeyCombo.keyNames[combo.keyCode] != nil else { return false }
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

    private mutating func commit(_ combo: KeyCombo?) {
        saved = combo
        candidate = nil
        saveAt = nil
    }
}
