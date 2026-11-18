import Carbon.HIToolbox

public struct Modifiers: OptionSet, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let ctrl = Modifiers(rawValue: 1 << 0)
    public static let opt = Modifiers(rawValue: 1 << 1)
    public static let shift = Modifiers(rawValue: 1 << 2)
    public static let cmd = Modifiers(rawValue: 1 << 3)

    struct Name {
        let name: String
        let modifier: Modifiers
        let carbon: Int
    }

    static let names = [
        Name(name: "ctrl", modifier: .ctrl, carbon: controlKey),
        Name(name: "opt", modifier: .opt, carbon: optionKey),
        Name(name: "shift", modifier: .shift, carbon: shiftKey),
        Name(name: "cmd", modifier: .cmd, carbon: cmdKey)
    ]
}

/// A key and its modifiers in the canonical text form `ctrl+opt+shift+cmd+<key>`, such as `opt+space`.
public struct KeyCombo: Hashable, Sendable, CustomStringConvertible {
    public let keyCode: UInt16
    public let modifiers: Modifiers

    public init(keyCode: UInt16, modifiers: Modifiers) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    public init?(_ text: String) {
        var parts = text.split(separator: "+", omittingEmptySubsequences: false).map(String.init)
        guard let keyName = parts.popLast(), let keyCode = Self.keyCodes[keyName] else { return nil }
        var modifiers: Modifiers = []
        for part in parts {
            guard let entry = Modifiers.names.first(where: { $0.name == part }),
                  !modifiers.contains(entry.modifier) else { return nil }
            modifiers.insert(entry.modifier)
        }
        self.init(keyCode: keyCode, modifiers: modifiers)
    }

    public var description: String {
        let keyName = Self.keyNames[keyCode] ?? "key\(keyCode)"
        let names = Modifiers.names.filter { modifiers.contains($0.modifier) }.map(\.name)
        return (names + [keyName]).joined(separator: "+")
    }

    public var carbonModifiers: UInt32 {
        UInt32(Modifiers.names.filter { modifiers.contains($0.modifier) }.reduce(0) { $0 | $1.carbon })
    }

    static let keyCodes: [String: UInt16] = {
        let letters = zip("abcdefghijklmnopqrstuvwxyz".map(String.init), [
            kVK_ANSI_A, kVK_ANSI_B, kVK_ANSI_C, kVK_ANSI_D, kVK_ANSI_E, kVK_ANSI_F, kVK_ANSI_G, kVK_ANSI_H, kVK_ANSI_I,
            kVK_ANSI_J, kVK_ANSI_K, kVK_ANSI_L, kVK_ANSI_M, kVK_ANSI_N, kVK_ANSI_O, kVK_ANSI_P, kVK_ANSI_Q, kVK_ANSI_R,
            kVK_ANSI_S, kVK_ANSI_T, kVK_ANSI_U, kVK_ANSI_V, kVK_ANSI_W, kVK_ANSI_X, kVK_ANSI_Y, kVK_ANSI_Z
        ])
        let digits = zip("0123456789".map(String.init), [
            kVK_ANSI_0, kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4,
            kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9
        ])
        let functionKeys = zip((1...20).map { "f\($0)" }, [
            kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
            kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20
        ])
        let named = [
            ("space", kVK_Space), ("return", kVK_Return), ("tab", kVK_Tab), ("esc", kVK_Escape),
            ("delete", kVK_Delete), ("left", kVK_LeftArrow), ("right", kVK_RightArrow), ("up", kVK_UpArrow),
            ("down", kVK_DownArrow), ("-", kVK_ANSI_Minus), ("=", kVK_ANSI_Equal), ("[", kVK_ANSI_LeftBracket),
            ("]", kVK_ANSI_RightBracket), (";", kVK_ANSI_Semicolon), ("'", kVK_ANSI_Quote), (",", kVK_ANSI_Comma),
            (".", kVK_ANSI_Period), ("/", kVK_ANSI_Slash), ("\\", kVK_ANSI_Backslash), ("`", kVK_ANSI_Grave)
        ]
        let all = Array(letters) + Array(digits) + Array(functionKeys) + named
        return Dictionary(uniqueKeysWithValues: all.map { ($0.0, UInt16($0.1)) })
    }()

    static let keyNames = Dictionary(uniqueKeysWithValues: keyCodes.map { ($0.value, $0.key) })
    static let functionKeyCodes = Set((1...20).compactMap { keyCodes["f\($0)"] })
}
