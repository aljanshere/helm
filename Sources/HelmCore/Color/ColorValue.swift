import Foundation

/// A color typed as `#RGB`, `#RRGGBB`, `#RRGGBBAA`, `rgb()`, `rgba()`, `hsl()`, or `hsla()`, stored as 8-bit channels.
public struct ColorValue: Hashable, Sendable {
    public let red: UInt8
    public let green: UInt8
    public let blue: UInt8
    public let alpha: UInt8

    public init(red: UInt8, green: UInt8, blue: UInt8, alpha: UInt8 = 255) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    /// A sampled color's channels from 0 to 1. A wide-gamut channel outside that range clamps to the nearest byte.
    /// A NaN or infinite channel is no color, because `UInt8(_:)` traps on it.
    public init?(unitRed red: Double, green: Double, blue: Double) {
        guard red.isFinite, green.isFinite, blue.isFinite else { return nil }
        let byte = { (unit: Double) in UInt8((min(max(unit, 0), 1) * 255).rounded()) }
        self.init(red: byte(red), green: byte(green), blue: byte(blue))
    }

    public init?(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespaces).lowercased()
        if text.hasPrefix("#") {
            self.init(hex: text.dropFirst())
        } else if let args = Self.arguments(of: "rgb", in: text, count: 3) {
            self.init(rgb: args, alpha: nil)
        } else if let args = Self.arguments(of: "rgba", in: text, count: 4) {
            self.init(rgb: Array(args.prefix(3)), alpha: args[3])
        } else if let args = Self.arguments(of: "hsl", in: text, count: 3) {
            self.init(hsl: args, alpha: nil)
        } else if let args = Self.arguments(of: "hsla", in: text, count: 4) {
            self.init(hsl: Array(args.prefix(3)), alpha: args[3])
        } else {
            return nil
        }
    }

    /// Uppercase `#RRGGBB`, or `#RRGGBBAA` when the color is not opaque.
    public var hex: String {
        let channels = alpha == 255 ? [red, green, blue] : [red, green, blue, alpha]
        return "#" + channels.map { String(format: "%02X", $0) }.joined()
    }

    /// `rgb(79, 163, 248)`, or `rgba(79, 163, 248, 0.5)` when the color is not opaque.
    public var rgb: String {
        alpha == 255 ? "rgb(\(red), \(green), \(blue))" : "rgba(\(red), \(green), \(blue), \(alphaText))"
    }

    /// `hsl(210, 92%, 64%)` with whole numbers, or `hsla(…, 0.5)` when the color is not opaque.
    public var hsl: String {
        let (redPart, greenPart, bluePart) = (Double(red) / 255, Double(green) / 255, Double(blue) / 255)
        let high = max(redPart, greenPart, bluePart)
        let low = min(redPart, greenPart, bluePart)
        let lightness = (high + low) / 2
        let delta = high - low
        var hue = 0
        var saturation = 0.0
        if delta > 0 {
            saturation = delta / (1 - abs(2 * lightness - 1))
            let sector = switch high {
            case redPart: ((greenPart - bluePart) / delta).truncatingRemainder(dividingBy: 6)
            case greenPart: (bluePart - redPart) / delta + 2
            default: (redPart - greenPart) / delta + 4
            }
            hue = Int((sector * 60 + 360).rounded()) % 360
        }
        let body = "\(hue), \(Int((saturation * 100).rounded()))%, \(Int((lightness * 100).rounded()))%"
        return alpha == 255 ? "hsl(\(body))" : "hsla(\(body), \(alphaText))"
    }

    /// Two decimals when they read back as the same byte, else three, which always do.
    private var alphaText: String {
        let short = String(format: "%.2f", Double(alpha) / 255)
        let text = Self.unitAlpha(short) == alpha ? short : String(format: "%.3f", Double(alpha) / 255)
        return text.replacingOccurrences(of: #"\.?0+$"#, with: "", options: .regularExpression)
    }

    private init?(hex digits: Substring) {
        guard [3, 6, 8].contains(digits.count), digits.allSatisfy(\.isHexDigit) else { return nil }
        let expanded = digits.count == 3 ? String(digits.flatMap { [$0, $0] }) : String(digits)
        guard let value = UInt32(expanded, radix: 16) else { return nil }
        let full = expanded.count == 6 ? value << 8 | 0xFF : value
        self.init(red: UInt8(full >> 24), green: UInt8(full >> 16 & 0xFF), blue: UInt8(full >> 8 & 0xFF),
                  alpha: UInt8(full & 0xFF))
    }

    private init?(rgb channels: [String], alpha: String?) {
        let values = channels.compactMap { text in
            text.allSatisfy(\.isASCIIDigit) ? UInt8(text) : nil
        }
        guard values.count == 3, let alpha = Self.unitAlpha(alpha) else { return nil }
        self.init(red: values[0], green: values[1], blue: values[2], alpha: alpha)
    }

    private init?(hsl args: [String], alpha: String?) {
        guard let hue = Self.number(args[0]), (0...360).contains(hue),
              args[1].hasSuffix("%"), let saturation = Self.number(args[1].dropLast()), (0...100).contains(saturation),
              args[2].hasSuffix("%"), let lightness = Self.number(args[2].dropLast()), (0...100).contains(lightness),
              let alpha = Self.unitAlpha(alpha)
        else { return nil }
        let chroma = (1 - abs(lightness / 50 - 1)) * saturation / 100
        let sector = hue.truncatingRemainder(dividingBy: 360) / 60
        let second = chroma * (1 - abs(sector.truncatingRemainder(dividingBy: 2) - 1))
        let channels: [Double] = switch Int(sector) {
        case 0: [chroma, second, 0]
        case 1: [second, chroma, 0]
        case 2: [0, chroma, second]
        case 3: [0, second, chroma]
        case 4: [second, 0, chroma]
        default: [chroma, 0, second]
        }
        let bytes = channels.map { UInt8((($0 + lightness / 100 - chroma / 2) * 255).rounded()) }
        self.init(red: bytes[0], green: bytes[1], blue: bytes[2], alpha: alpha)
    }

    private static func arguments(of name: String, in text: String, count: Int) -> [String]? {
        guard text.hasPrefix(name + "("), text.hasSuffix(")") else { return nil }
        let args = text.dropFirst(name.count + 1).dropLast()
            .split(separator: ",", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        return args.count == count ? args : nil
    }

    private static func unitAlpha(_ text: String?) -> UInt8? {
        guard let text else { return 255 }
        guard let value = number(text), (0...1).contains(value) else { return nil }
        return UInt8((value * 255).rounded())
    }

    /// A plain decimal such as `50` or `0.5`, without the sign, exponent, or `nan` that `Double(_:)` also reads.
    private static func number<S: StringProtocol>(_ text: S) -> Double? {
        guard !text.isEmpty, text.allSatisfy({ $0.isASCIIDigit || $0 == "." }) else { return nil }
        return Double(text)
    }
}

private extension Character {
    var isASCIIDigit: Bool { isASCII && isNumber }
}
