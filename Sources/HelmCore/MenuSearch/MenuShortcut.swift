import ApplicationServices
import Carbon.HIToolbox

/// Decodes a menu item's `AXMenuItemCmdChar`, `AXMenuItemCmdModifiers`, and `AXMenuItemCmdGlyph` into a `KeyCombo`.
public enum MenuShortcut {
    private static let modifierMap: [(ax: AXMenuItemModifiers, modifier: Modifiers)] = [
        (.control, .ctrl), (.option, .opt), (.shift, .shift)
    ]

    private static let glyphKeys: [Int: String] = {
        let named = [
            (kMenuDeleteLeftGlyph, "delete"), (kMenuReturnGlyph, "return"), (kMenuTabRightGlyph, "tab"),
            (kMenuEscapeGlyph, "esc"), (kMenuSpaceGlyph, "space"), (kMenuLeftArrowGlyph, "left"),
            (kMenuRightArrowGlyph, "right"), (kMenuUpArrowGlyph, "up"), (kMenuDownArrowGlyph, "down")
        ]
        let functionGlyphs = Array(kMenuF1Glyph...kMenuF12Glyph) + Array(kMenuF13Glyph...kMenuF15Glyph)
        let functionKeys = functionGlyphs.enumerated().map { ($1, "f\($0 + 1)") }
        return Dictionary(uniqueKeysWithValues: named + functionKeys)
    }()

    /// A known glyph wins over the character, since keys such as Delete report a control character.
    /// shortcut: keys that `KeyCombo` has no name for (`+`, `?`, Forward Delete, Page Up) give nil, so the row shows no
    /// keycaps; add them to `KeyCombo` when a menu needs them.
    public static func combo(char: String?, modifiers: AXMenuItemModifiers, glyph: Int?) -> KeyCombo? {
        guard let name = glyph.flatMap({ glyphKeys[$0] }) ?? char?.lowercased(),
              let keyCode = KeyCombo.keyCodes[name] else { return nil }
        var result: Modifiers = modifiers.contains(.noCommand) ? [] : .cmd
        for entry in modifierMap where modifiers.contains(entry.ax) {
            result.insert(entry.modifier)
        }
        return KeyCombo(keyCode: keyCode, modifiers: result)
    }
}
