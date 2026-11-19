import ApplicationServices
import Carbon.HIToolbox

/// A menu item's shortcut, decoded from `AXMenuItemCmdChar`, `AXMenuItemCmdModifiers`, and `AXMenuItemCmdGlyph`.
public struct MenuShortcut: Equatable, Sendable {
    /// The modifier glyphs in menu order, then the key as macOS menus label it, such as `["⇧", "⌘", "?"]`.
    public let keycaps: [String]
    /// The same shortcut as a `KeyCombo`, or nil for keys `KeyCombo` has no name for, such as `?` or Page Up.
    public let combo: KeyCombo?

    private static let modifierMap: [(ax: AXMenuItemModifiers, modifier: Modifiers)] = [
        (.control, .ctrl), (.option, .opt), (.shift, .shift)
    ]

    /// The Fn bit, which `AXMenuItemModifiers` does not name, as on Window › Center.
    static let function = AXMenuItemModifiers(rawValue: 1 << 4)

    private static let modifierGlyphs: [(modifier: Modifiers, glyph: String)] = [
        (.ctrl, "⌃"), (.opt, "⌥"), (.shift, "⇧"), (.cmd, "⌘")
    ]

    private static let functionGlyphs = Array(kMenuF1Glyph...kMenuF12Glyph) + Array(kMenuF13Glyph...kMenuF15Glyph)
        + Array(kMenuF16Glyph...kMenuF19Glyph)

    private static let glyphLabels: [Int: String] = {
        let named = [
            (kMenuTabRightGlyph, "⇥"), (kMenuTabLeftGlyph, "⇤"), (kMenuEnterGlyph, "⌤"), (kMenuSpaceGlyph, "Space"),
            (kMenuDeleteRightGlyph, "⌦"), (kMenuReturnGlyph, "↩"), (kMenuReturnR2LGlyph, "↪"),
            (kMenuDeleteLeftGlyph, "⌫"), (kMenuEscapeGlyph, "⎋"), (kMenuClearGlyph, "⌧"), (kMenuPageUpGlyph, "⇞"),
            (kMenuCapsLockGlyph, "⇪"), (kMenuLeftArrowGlyph, "←"), (kMenuRightArrowGlyph, "→"),
            (kMenuNorthwestArrowGlyph, "↖"), (kMenuHelpGlyph, "Help"), (kMenuUpArrowGlyph, "↑"),
            (kMenuSoutheastArrowGlyph, "↘"), (kMenuDownArrowGlyph, "↓"), (kMenuPageDownGlyph, "⇟"),
            (kMenuPowerGlyph, "⌽"), (kMenuEjectGlyph, "⏏"), (kMenuEisuGlyph, "英数"), (kMenuKanaGlyph, "かな")
        ]
        let functionKeys = functionGlyphs.enumerated().map { ($1, "F\($0 + 1)") }
        return Dictionary(uniqueKeysWithValues: named + functionKeys)
    }()

    private static let glyphKeys: [Int: String] = {
        let named = [
            (kMenuDeleteLeftGlyph, "delete"), (kMenuReturnGlyph, "return"), (kMenuTabRightGlyph, "tab"),
            (kMenuEscapeGlyph, "esc"), (kMenuSpaceGlyph, "space"), (kMenuLeftArrowGlyph, "left"),
            (kMenuRightArrowGlyph, "right"), (kMenuUpArrowGlyph, "up"), (kMenuDownArrowGlyph, "down")
        ]
        let functionKeys = functionGlyphs.enumerated().map { ($1, "f\($0 + 1)") }
        return Dictionary(uniqueKeysWithValues: named + functionKeys)
    }()

    /// Control characters and AppKit's private-use function-key characters that a menu may report with no glyph.
    private static let charGlyphs: [Character: Int] = {
        let named: [(Character, Int)] = [
            ("\t", kMenuTabRightGlyph), ("\u{3}", kMenuEnterGlyph), ("\r", kMenuReturnGlyph), (" ", kMenuSpaceGlyph),
            ("\u{8}", kMenuDeleteLeftGlyph), ("\u{7F}", kMenuDeleteLeftGlyph), ("\u{1B}", kMenuEscapeGlyph),
            ("\u{F700}", kMenuUpArrowGlyph), ("\u{F701}", kMenuDownArrowGlyph), ("\u{F702}", kMenuLeftArrowGlyph),
            ("\u{F703}", kMenuRightArrowGlyph), ("\u{F728}", kMenuDeleteRightGlyph),
            ("\u{F729}", kMenuNorthwestArrowGlyph), ("\u{F72B}", kMenuSoutheastArrowGlyph),
            ("\u{F72C}", kMenuPageUpGlyph), ("\u{F72D}", kMenuPageDownGlyph)
        ]
        let functionChars = (UInt32(0xF704)...0xF716).compactMap { Unicode.Scalar($0).map(Character.init) }
        let functionKeys = Array(zip(functionChars, functionGlyphs))
        return Dictionary(uniqueKeysWithValues: named + functionKeys)
    }()

    /// A known glyph wins over the character, since keys such as Delete report a control character.
    public init?(char: String?, modifiers: AXMenuItemModifiers, glyph: Int?) {
        let resolvedGlyph = glyph.flatMap { Self.glyphLabels[$0] == nil ? nil : $0 }
            ?? char?.first.flatMap { Self.charGlyphs[$0] }
        guard let key = resolvedGlyph.flatMap({ Self.glyphLabels[$0] }) ?? Self.printableLabel(char) else {
            return nil
        }
        var modifierSet: Modifiers = modifiers.contains(.noCommand) ? [] : .cmd
        for entry in Self.modifierMap where modifiers.contains(entry.ax) {
            modifierSet.insert(entry.modifier)
        }
        let hasFunction = modifiers.contains(Self.function)
        keycaps = (hasFunction ? ["fn"] : []) + Self.modifierGlyphs.filter { modifierSet.contains($0.modifier) }
            .map(\.glyph) + [key]
        // `KeyCombo` has no Fn modifier.
        let comboName = hasFunction ? nil : resolvedGlyph.map { Self.glyphKeys[$0] } ?? char?.lowercased()
        combo = comboName.flatMap { KeyCombo.keyCodes[$0] }.map { KeyCombo(keyCode: $0, modifiers: modifierSet) }
    }

    private static func printableLabel(_ char: String?) -> String? {
        guard let char, let scalar = char.unicodeScalars.first,
              ![.control, .privateUse].contains(scalar.properties.generalCategory) else { return nil }
        return char.uppercased()
    }
}
