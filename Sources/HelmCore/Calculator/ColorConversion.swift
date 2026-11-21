import Foundation

/// The written forms a color converts to.
public enum ColorFormat: Sendable {
    case hex, rgb, hsl

    private static let names: [String: ColorFormat] = [
        "hex": .hex, "rgb": .rgb, "rgba": .rgb, "hsl": .hsl, "hsla": .hsl
    ]

    /// `#ff6363 in rgb`, `rgb(255, 99, 99) to hex`, `hsl(0, 100%, 69%) as hex`.
    static func conversion(_ query: String) -> CalcResult? {
        guard let first = query.utf8.first(where: { $0 != UInt8(ascii: " ") }),
              first == UInt8(ascii: "#") || first | 0x20 == UInt8(ascii: "r") || first | 0x20 == UInt8(ascii: "h")
        else { return nil }
        let words = query.split(separator: " ")
        guard words.count >= 3, ["in", "to", "as"].contains(words[words.count - 2].lowercased()),
              let format = names[words[words.count - 1].lowercased()],
              let color = ColorValue(words.dropLast(2).joined(separator: " "))
        else { return nil }
        return .color(color, format)
    }

    func text(of color: ColorValue) -> String {
        switch self {
        case .hex: color.hex
        case .rgb: color.rgb
        case .hsl: color.hsl
        }
    }
}
