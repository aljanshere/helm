import Foundation

/// Paragraph-level semantic attribute; one value per paragraph (normalised from its first character).
enum BlockAttr: Hashable {
    case paragraph
    case heading(Int)
    case bullet(indent: Int)
    case ordered(indent: Int)
    case task(indent: Int, checked: Bool)
    case quote
    /// Consecutive code paragraphs with the same `group` form one code block.
    case code(language: String?, group: Int)
    case rule
}

// Semantic attributes are the truth; fonts/colours/paragraph styles are derived by `Styler`.
extension NSAttributedString.Key {
    static let noteBlock = Self("noteBlock")
    static let noteBold = Self("noteBold")
    static let noteItalic = Self("noteItalic")
    static let noteStrike = Self("noteStrike")
    static let noteUnderline = Self("noteUnderline")
    static let noteCode = Self("noteCode")
    static let noteLink = Self("noteLink")
}
