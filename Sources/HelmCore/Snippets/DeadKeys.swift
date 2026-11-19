import Carbon.HIToolbox
import Foundation

/// Follows the keyboard layout's dead keys, so a key typed after one reads as the text it puts on screen: ⌥E then E
/// is "é", not "e". A key-down event carries only its own key's letter.
public struct DeadKeys: Sendable {
    /// The layout's `UCKeyboardLayout` bytes.
    private let layout: Data
    private let keyboardType: UInt32
    private var state: UInt32 = 0
    private var isComposing = false
    /// Helm's registered hotkeys. macOS hands their key-down to Helm instead of the text field, so it changes
    /// nothing there: no letter, no accent.
    public var hotkeys: Set<KeyCombo> = []

    /// Nil for an input source with no Unicode key layout. Call it on the main thread, as Text Input Sources asks.
    public init?(_ source: TISInputSource) {
        guard let data = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        layout = Unmanaged<CFData>.fromOpaque(data).takeUnretainedValue() as Data
        keyboardType = UInt32(LMGetKbdType())
    }

    /// Reads a key-down. `characters` is the event's own text, used unless a dead key is pending, so an event posted
    /// with a Unicode string reads as that string.
    ///
    /// shortcut: only Helm's own hotkeys are skipped. Another app's ⌥-only hotkey on a dead key still starts an accent
    /// here that the text field never got, because macOS has no API that lists other apps' hotkeys. ⌘ and ⌃ combos
    /// already end the accent. Upgrade if a ⌥ hotkey from another app is common in practice.
    public mutating func event(
        keyCode: Int, modifiers: Modifiers, capsLock: Bool, characters: String
    ) -> KeywordEvent? {
        guard hotkeys.isEmpty || !hotkeys.contains(KeyCombo(keyCode: UInt16(keyCode), modifiers: modifiers)) else {
            return nil
        }
        let composing = isComposing
        var next = state
        let translated = translate(keyCode: keyCode, modifiers: modifiers, capsLock: capsLock, state: &next)
        state = next
        // A dead key puts nothing in the text yet. `state` alone does not tell, because it stays set after "é". A
        // dead key pressed while one is pending types the first accent and waits again: ⌥E ⌥E E is "´é".
        isComposing = state != 0 && (translated.isEmpty || composing && isDeadKey(keyCode, modifiers, capsLock))
        if composing, keyCode == kVK_Delete, modifiers.isEmpty {
            // ⌫ removes the pending accent, not a letter before it.
            reset()
            return nil
        }
        let shown = composing ? translated : isComposing ? "" : characters
        let event = KeywordEvent(keyCode: keyCode, modifiers: modifiers, characters: shown)
        if case .typed = event {} else if event != nil { reset() }
        return event
    }

    /// A click or an app switch ends the pending accent in the app's text.
    public mutating func reset() {
        state = 0
        isComposing = false
    }

    private func isDeadKey(_ keyCode: Int, _ modifiers: Modifiers, _ capsLock: Bool) -> Bool {
        var fresh: UInt32 = 0
        let text = translate(keyCode: keyCode, modifiers: modifiers, capsLock: capsLock, state: &fresh)
        return text.isEmpty && fresh != 0
    }

    private func translate(keyCode: Int, modifiers: Modifiers, capsLock: Bool, state: inout UInt32) -> String {
        // The tap calls this on every key, so plain bit math keeps it free of allocations.
        var carbon = capsLock ? alphaLock : 0
        if modifiers.contains(.cmd) { carbon |= cmdKey }
        if modifiers.contains(.shift) { carbon |= shiftKey }
        if modifiers.contains(.opt) { carbon |= optionKey }
        if modifiers.contains(.ctrl) { carbon |= controlKey }
        return withUnsafeTemporaryAllocation(of: UniChar.self, capacity: 4) { characters in
            var length = 0
            let status = layout.withUnsafeBytes { bytes in
                UCKeyTranslate(
                    bytes.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self), UInt16(keyCode),
                    UInt16(kUCKeyActionDown), UInt32(carbon >> 8) & 0xFF, keyboardType, 0, &state, characters.count,
                    &length, characters.baseAddress
                )
            }
            guard status == noErr else {
                state = 0
                return ""
            }
            return String(decoding: characters.prefix(length), as: UTF16.self)
        }
    }
}
