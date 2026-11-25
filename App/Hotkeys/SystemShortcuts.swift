import Carbon.HIToolbox
import ErrorReports
import HelmCore
import os

enum SystemShortcuts {
    private static let log = Logger(subsystem: "com.aljan.helm", category: "hotkeys")

    /// The macOS shortcuts that are on, such as Spotlight's ⌘Space. macOS takes their keys before Helm's hotkeys
    /// see them, and the user can change them in System Settings at any time, so each call reads them again.
    static func enabled() -> Set<KeyCombo> {
        var list: Unmanaged<CFArray>?
        let status = CopySymbolicHotKeys(&list)
        guard status == noErr, let entries = list?.takeRetainedValue() as? [[String: Any]] else {
            log.reportError("CopySymbolicHotKeys failed: \(status)")
            return []
        }
        return Set(entries.compactMap { entry in
            guard entry[kHISymbolicHotKeyEnabled as String] as? Bool == true,
                  let code = entry[kHISymbolicHotKeyCode as String] as? Int,
                  let modifiers = entry[kHISymbolicHotKeyModifiers as String] as? Int else { return nil }
            return KeyCombo(keyCode: UInt16(code), carbonModifiers: UInt32(modifiers))
        })
    }
}
