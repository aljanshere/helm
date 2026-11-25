import AppKit
import os

enum Tokens {
    static let textPrimary = foreground(1)
    static let textSecondary = foreground(0.6)
    static let textTertiary = foreground(0.4)
    static let textPlaceholder = foreground(0.4)
    static let separator = foreground(0.1)
    static let border = foreground(0.2)
    static let surface = foreground(0.1)
    static let selection5 = foreground(0.05)
    static let selection10 = foreground(0.1)
    static let selection15 = foreground(0.15)
    /// A Settings pill while it is held, one step over its `border` hover.
    static let pillPressed = foreground(0.3)
    static let focusRing = foreground(0.3)
    /// The AI Chat window's chat pane over the panel surface: 17 over a black and 24 over a silver desktop in dark
    /// mode, as the target's chat pane; solid white in light mode.
    static let chatPaneFill = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 17 / 255, green: 17 / 255, blue: 17 / 255, alpha: 0.875) : .white
    }
    /// The AI Chat window's sidebar and Chat Settings, a step lighter than the chat: 27 over a dark desktop in dark
    /// mode, as the target's side panes [V, the target's shots from Aljan's Mac]; a light gray in light mode.
    static let chatSidePaneFill = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 28 / 255, green: 28 / 255, blue: 31 / 255, alpha: 0.9)
            : NSColor(srgbRed: 245 / 255, green: 245 / 255, blue: 245 / 255, alpha: 1)
    }
    static let green = appearanceColor(dark: 0x59D499, light: 0x006B4F)
    static let red = appearanceColor(dark: 0xFF6363, light: 0xB12424)
    /// The placeholders in a form field's hint [V helm-vm2, the target's Create Quicklink hint].
    static let link = appearanceColor(dark: 0x4FA3F8, light: 0x138AF2)
    // [U] The warning yellow is not measured live.
    static let yellow = appearanceColor(dark: 0xFFC531, light: 0x9A6700)
    /// Tile fills, the bottom of the tile's gradient; white glyphs stay readable on each in both appearances.
    static let tileGray = appearanceColor(dark: 0x3A3A3C, light: 0x8E8E93)
    static let tilePink = appearanceColor(dark: 0xE5384F, light: 0xE5384F)
    static let tileBlue = appearanceColor(dark: 0x0A84FF, light: 0x007AFF)
    static let tileOrange = appearanceColor(dark: 0xE07800, light: 0xD47500)
    static let tileCoral = appearanceColor(dark: 0xFF7A5C, light: 0xFF7A5C)
    static let tileGreen = appearanceColor(dark: 0x28A745, light: 0x28A745)
    static let tileIndigo = appearanceColor(dark: 0x5E5CE6, light: 0x5856D6)
    static let tilePurple = appearanceColor(dark: 0xAF52DE, light: 0xA347D1)

    static let windowRadius: CGFloat = 26
    static let headerHeight: CGFloat = 64
    static let headerPadding: CGFloat = 16
    static let headerGap: CGFloat = 12
    static let logoSize: CGFloat = 22

    static let listPadding: CGFloat = 8
    static let rowHeight: CGFloat = 38
    static let rowRadius: CGFloat = 10
    static let rowPadding: CGFloat = 8
    static let rowIconSize: CGFloat = 22
    /// An app icon's artwork fills about 80 % of its image, so 27 shows it at the 22 of a command tile.
    static let fileIconSize: CGFloat = 27
    /// A folder or document icon's artwork fills more of its image than an app's, so a file row draws it at 23.
    static let documentIconSize: CGFloat = 23
    static let rowIconGap: CGFloat = 12
    /// Inter centered in a row or the ⌘K field sits 0.5 below the target's text in root search, ⌘K, and the picker
    /// [V helm-vm2].
    static let rowTextRise: CGFloat = 0.5
    static let sectionGapAbove: CGFloat = 12
    static let sectionTitleHeight: CGFloat = 12
    static let sectionGapBelow: CGFloat = 8
    static let sectionHeaderHeight = sectionGapAbove + sectionTitleHeight + sectionGapBelow
    static let footerHeight: CGFloat = 44
    static let footerInset: CGFloat = 8
    static let pillHeight: CGFloat = 36
    static let pillPadding: CGFloat = 4
    static let buttonPadding: CGFloat = 6
    static let buttonTitlePadding: CGFloat = 4

    static let fieldHeight: CGFloat = 34
    /// A hotkey recorder or button on a Settings row, such as the Commands page hotkey cell.
    static let compactFieldHeight: CGFloat = 24
    static let fieldRadius: CGFloat = 8
    static let fieldPadding: CGFloat = 8
    /// An editable cell of the Commands table: bare text that fills under the pointer.
    static let cellRadius: CGFloat = 6
    static let cellPadding: CGFloat = 8
    static let focusRingWidth: CGFloat = 2
    /// A form's fields: white at 5 % in both appearances, radius 13, text 14 in from the edge [V helm-vm2]. The target
    /// fills only inside the edge, so its edge and ring read fg 20 % and 30 % over the panel; drawn over the fill, as a
    /// layer border is, that takes white 15.5 % and 26.5 % in dark mode.
    static let formFieldFill = NSColor.white.withAlphaComponent(0.05)
    static let formFieldBorder = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor.white.withAlphaComponent(0.155) : NSColor.black.withAlphaComponent(0.2)
    }
    static let formFocusRing = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor.white.withAlphaComponent(0.265) : NSColor.black.withAlphaComponent(0.3)
    }
    /// A form field's edge with an error, red at 40 %, and its focus ring at 60 % [V, the target's Create Snippet].
    static let formErrorEdge = appearanceColor(dark: 0xFF6363, light: 0xB12424, alpha: 0.4)
    static let formErrorRing = appearanceColor(dark: 0xFF6363, light: 0xB12424, alpha: 0.6)
    static let formFieldRadius: CGFloat = 13
    static let formFieldPadding: CGFloat = 14
    /// The target's two-column Create Snippet starts its text 1 point closer to the edge than its other forms [V].
    static let formColumnFieldPadding: CGFloat = 13
    /// Its one-line fields' text also sits half a point higher than centered [V].
    static let formColumnLineRaise: CGFloat = 0.5
    /// Its one-line fields space their text 0.1 point wider per character, in full primary color [V].
    static let formColumnTracking: CGFloat = 0.1

    @MainActor static let bodyText = textAttributes(size: 13, color: textPrimary)
    @MainActor static let secondaryText = textAttributes(size: 13, color: textSecondary)
    @MainActor static let placeholderText = textAttributes(size: 13, color: textPlaceholder)
    @MainActor static let sectionText = textAttributes(size: 11, color: textSecondary)
    @MainActor static let formLabelText = textAttributes(size: 11, color: textSecondary)
    @MainActor static let actionText = textAttributes(size: 12, color: textPrimary)
    @MainActor static let keycapText = textAttributes(size: 10, color: textSecondary)
    @MainActor static let errorText = textAttributes(size: 13, color: red)
    @MainActor static let formErrorText = textAttributes(size: 11, color: red)
    @MainActor static let colorHexText = textAttributes(size: 20, color: textPrimary)

    private static func textAttributes(size: CGFloat, color: NSColor) -> [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        return [.font: inter(size: size, weight: 400), .foregroundColor: color, .kern: 0.1, .paragraphStyle: paragraph]
    }

    @MainActor static func logAppearanceChanges(to log: Logger) -> NSKeyValueObservation {
        NSApp.observe(\.effectiveAppearance, options: [.initial]) { app, _ in
            MainActor.assumeIsolated {
                let isDark = app.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                log.notice("appearance=\(isDark ? "dark" : "light", privacy: .public)")
            }
        }
    }

    static func registerFonts() throws {
        for name in ["InterVariable", "JetBrainsMono-Regular"] {
            guard let url = Bundle.main.url(forResource: name, withExtension: "ttf") else {
                throw CocoaError(.fileNoSuchFile)
            }
            var error: Unmanaged<CFError>?
            guard CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error) else {
                throw error?.takeRetainedValue() ?? CocoaError(.fileReadUnknown)
            }
        }
    }

    static func mono(size: CGFloat) -> NSFont {
        guard let font = NSFont(name: "JetBrainsMono-Regular", size: size) else {
            preconditionFailure("JetBrainsMono-Regular is not registered")
        }
        return font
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

    static func appearanceColor(dark: Int, light: Int, alpha: CGFloat = 1) -> NSColor {
        NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(
                srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: alpha
            )
        }
    }
}
