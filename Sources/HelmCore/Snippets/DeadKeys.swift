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

    /// Nil for an input source with no Unicode key layout. Call it on the main thread, as Text Input Sources asks.
    public init?(_ source: TISInputSource) {
        guard let data = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        layout = Unmanaged<CFData>.fromOpaque(data).takeUnretainedValue() as Data
        keyboardType = UInt32(LMGetKbdType())
    }

    /// Reads a key-down. `characters` is the event's own text, used unless a dead key is pending, so an event posted
    /// with a Unicode string reads as that string.
    public mutating func event(
        keyCode: Int, modifiers: Modifiers, capsLock: Bool, characters: String
    ) -> KeywordEvent? {
        let composing = isComposing
        let translated = translate(keyCode: keyCode, modifiers: modifiers, capsLock: capsLock)
        // A dead key puts nothing in the text yet. `state` alone does not tell, because it stays set after "é".
        isComposing = translated.isEmpty && state != 0
        if composing, keyCode == kVK_Delete, modifiers.isEmpty {
            // ⌫ removes the pending accent, not a letter before it.
            reset()
            return nil
        }
        let shown = isComposing ? "" : composing ? translated : characters
        let event = KeywordEvent(keyCode: keyCode, modifiers: modifiers, characters: shown)
        if case .typed = event {} else if event != nil { reset() }
        return event
    }

    /// A click or an app switch ends the pending accent in the app's text.
    public mutating func reset() {
        state = 0
        isComposing = false
    }

    private mutating func translate(keyCode: Int, modifiers: Modifiers, capsLock: Bool) -> String {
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
