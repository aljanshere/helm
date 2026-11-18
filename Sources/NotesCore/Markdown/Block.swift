// One paragraph per block/item, matching the TextKit-first editor model.
public enum Block: Equatable, Sendable {
    case paragraph([Inline])
    case heading(level: Int, [Inline])
    /// One quote paragraph; consecutive quotes form one blockquote.
    case quote([Inline])
    case list(kind: ListKind, items: [ListItem])
    case code(language: String?, String)
    case rule
}

public enum ListKind: Equatable, Sendable {
    case bullet
    case ordered
}

/// Flat list item; nesting is `indent` levels. `checked` is non-nil for task items.
public struct ListItem: Equatable, Sendable {
    public var indent: Int
    public var checked: Bool?
    public var content: [Inline]

    public init(indent: Int = 0, checked: Bool? = nil, _ content: [Inline]) {
        self.indent = indent
        self.checked = checked
        self.content = content
    }
}

public indirect enum Inline: Equatable, Sendable {
    case text(String)
    case bold([Inline])
    case italic([Inline])
    case strike([Inline])
    case underline([Inline])
    case code(String)
    case link(href: String, [Inline])
    case softBreak
    case hardBreak
}
