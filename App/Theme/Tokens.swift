import AppKit

enum Tokens {
    static let textPrimary = foreground(1)
    static let textSecondary = foreground(0.6)
    static let textTertiary = foreground(0.4)
    static let textPlaceholder = foreground(0.4)
    static let separator = foreground(0.1)

    static let windowRadius: CGFloat = 26
    static let headerHeight: CGFloat = 64
    static let headerPadding: CGFloat = 16
    static let headerGap: CGFloat = 12
    static let logoSize: CGFloat = 22

    static func registerFonts() throws {
        guard let url = Bundle.main.url(forResource: "InterVariable", withExtension: "ttf") else {
            throw CocoaError(.fileNoSuchFile)
        }
        var error: Unmanaged<CFError>?
        guard CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error) else {
            throw error?.takeRetainedValue() ?? CocoaError(.fileReadUnknown)
        }
    }

    static func inter(size: CGFloat, weight: CGFloat) -> NSFont {
        let wghtAxis = 0x7767_6874
        let descriptor = NSFontDescriptor(fontAttributes: [
            .name: "InterVariable",
            .variation: [wghtAxis: weight]
        ])
        guard let font = NSFont(descriptor: descriptor, size: size) else {
            preconditionFailure("InterVariable is not registered")
        }
        return font
    }

    private static func foreground(_ alpha: CGFloat) -> NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return (isDark ? NSColor.white : NSColor.black).withAlphaComponent(alpha)
        }
    }
}
