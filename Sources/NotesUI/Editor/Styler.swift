import AppKit
import SwiftUI

/// Derives presentation attributes from semantic ones; never the other way round.
enum Styler {
    /// Leading gutter per list indent level, at zoom 1.
    static let gutter: CGFloat = 22
    /// Quote text inset from its bar's leading edge, at zoom 1.
    static let quoteInset: CGFloat = 14
    /// Code text inset from its background's sides, at zoom 1.
    static let codeInset: CGFloat = 12
    /// Code background's padding above its first line and below its last, at zoom 1.
    static let codePadding: CGFloat = 10

    /// Normalises each paragraph touching `range`, and its neighbours (a code block's first and last paragraphs
    /// carry its padding), to its first character's `.noteBlock`, then restyles it.
    static func restyle(_ text: NSMutableAttributedString, in range: NSRange, zoom: Double) {
        let string = text.string as NSString
        let edited = string.paragraphRange(for: range)
        let start = max(edited.location - 1, 0)
        let end = min(NSMaxRange(edited) + 1, string.length)
        let blockAt = { (location: Int) in
            location >= 0 && location < text.length
                ? text.attribute(.noteBlock, at: location, effectiveRange: nil) as? BlockAttr : nil
        }
        string.enumerateSubstrings(
            in: string.paragraphRange(for: NSRange(location: start, length: end - start)),
            options: [.byParagraphs, .substringNotRequired]
        ) { _, _, paragraph, _ in
            let block = blockAt(paragraph.location) ?? .paragraph
            text.addAttribute(.noteBlock, value: block, range: paragraph)
            text.enumerateAttributes(in: paragraph) { attributes, run, _ in
                text.addAttributes(Styler.attributes(block: block, inline: attributes, zoom: zoom), range: run)
            }
            guard case .code = block else { return }
            // Same neighbour test as `NotesTextView`'s fragment joins. ponytail: TextKit 2 drops spacing-before on the
            // document's first paragraph, so a code block opening the note has no top padding; inset the fragment if
            // that shows.
            let style = paragraphStyle(block, scale: CGFloat(zoom))
            if blockAt(paragraph.location - 1) != block { style.paragraphSpacingBefore = codePadding * CGFloat(zoom) }
            if blockAt(NSMaxRange(paragraph)) != block { style.paragraphSpacing = (codePadding + 8) * CGFloat(zoom) }
            text.addAttribute(.paragraphStyle, value: style, range: paragraph)
        }
    }

    /// Font, colour, paragraph style, underline and strikethrough for a run with these semantic attributes.
    static func attributes(
        block: BlockAttr, inline: [NSAttributedString.Key: Any], zoom: Double
    ) -> [NSAttributedString.Key: Any] {
        let scale = CGFloat(zoom)
        var font: NSFont = switch block {
        case .heading(1): .systemFont(ofSize: Theme.h1Size * scale, weight: .semibold)
        case .heading(2): .systemFont(ofSize: Theme.h2Size * scale, weight: .semibold)
        case .heading(3): .systemFont(ofSize: Theme.h3Size * scale, weight: .semibold)
        case .heading: .systemFont(ofSize: Theme.bodySize * scale, weight: .semibold)
        case .code: .monospacedSystemFont(ofSize: Theme.codeSize * scale, weight: .regular)
        default: .systemFont(ofSize: Theme.bodySize * scale)
        }
        if inline[.noteCode] as? Bool == true, !font.isFixedPitch {
            font = .monospacedSystemFont(ofSize: font.pointSize * Theme.codeSize / Theme.bodySize, weight: .regular)
        }
        var traits: NSFontDescriptor.SymbolicTraits = []
        if inline[.noteBold] as? Bool == true { traits.insert(.bold) }
        if inline[.noteItalic] as? Bool == true { traits.insert(.italic) }
        if !traits.isEmpty {
            let descriptor = font.fontDescriptor
            let traited = descriptor.withSymbolicTraits(descriptor.symbolicTraits.union(traits))
            font = NSFont(descriptor: traited, size: 0) ?? font
        }
        let color = inline[.noteLink] != nil ? Theme.accent : Theme.foreground
        return [
            .font: font,
            .foregroundColor: NSColor(color),
            .paragraphStyle: paragraphStyle(block, scale: scale),
            .underlineStyle: inline[.noteUnderline] as? Bool == true ? NSUnderlineStyle.single.rawValue : 0,
            .strikethroughStyle: inline[.noteStrike] as? Bool == true ? NSUnderlineStyle.single.rawValue : 0
        ]
    }

    private static func paragraphStyle(_ block: BlockAttr, scale: CGFloat) -> NSMutableParagraphStyle {
        let style = NSMutableParagraphStyle()
        let indent: CGFloat = switch block {
        case let .bullet(indent), let .ordered(indent), let .task(indent, _): gutter * CGFloat(indent + 1)
        case .quote: quoteInset
        case .code: codeInset
        default: 0
        }
        style.firstLineHeadIndent = indent * scale
        style.headIndent = style.firstLineHeadIndent
        if case .code = block { style.tailIndent = -codeInset * scale }
        style.paragraphSpacing = switch block {
        case .code: 0
        case .bullet, .ordered, .task: 4 * scale
        default: 8 * scale
        }
        setLineHeight(style, block, scale: scale)
        return style
    }

    /// Body text keeps one line height; a heading keeps its font's and gets space above it.
    private static func setLineHeight(_ style: NSMutableParagraphStyle, _ block: BlockAttr, scale: CGFloat) {
        switch block {
        case .heading(3...):
            style.paragraphSpacingBefore = 11 * scale
            style.paragraphSpacing = 6 * scale
        case .heading: style.paragraphSpacingBefore = 12 * scale
        case .code: break
        default:
            style.minimumLineHeight = Theme.bodyLineHeight * scale
            style.maximumLineHeight = Theme.bodyLineHeight * scale
        }
    }
}
