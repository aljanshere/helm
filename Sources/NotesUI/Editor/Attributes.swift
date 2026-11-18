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
    static let rnBlock = Self("rnBlock")
    static let rnBold = Self("rnBold")
    static let rnItalic = Self("rnItalic")
    static let rnStrike = Self("rnStrike")
    static let rnUnderline = Self("rnUnderline")
    static let rnCode = Self("rnCode")
    static let rnLink = Self("rnLink")
}
