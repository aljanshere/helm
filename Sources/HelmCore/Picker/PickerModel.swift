import Foundation

/// One choice of a picker. Options of different groups draw apart, with a gap between them.
public struct PickerOption<Value: Hashable & Sendable>: Hashable, Sendable {
    public let value: Value
    public let title: String
    public let icon: IconRef?
    public let group: Int

    public init(value: Value, title: String, icon: IconRef? = nil, group: Int = 0) {
        self.value = value
        self.title = title
        self.icon = icon
        self.group = group
    }
}

/// What an open picker shows: the options the query keeps, and the one ↵ picks. It opens on the current value.
public struct PickerModel<Value: Hashable & Sendable>: Sendable {
    public let options: [PickerOption<Value>]
    public private(set) var query = ""
    public private(set) var shown: [PickerOption<Value>]
    /// An index into `shown`; nil only when nothing is shown.
    public private(set) var highlighted: Int?

    private let selected: Value?

    public init(options: [PickerOption<Value>], selected: Value?) {
        self.options = options
        self.selected = selected
        shown = options
        highlighted = options.firstIndex { $0.value == selected } ?? (options.isEmpty ? nil : 0)
    }

    public var highlightedValue: Value? {
        highlighted.map { shown[$0].value }
    }

    /// The highlight stays on its option while the query keeps it, else goes to the current value when shown, else
    /// to the first match.
    public mutating func setQuery(_ text: String) {
        let kept = highlightedValue
        query = text
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        shown = trimmed.isEmpty ? options : options.filter { $0.title.localizedStandardContains(trimmed) }
        highlighted = shown.firstIndex { $0.value == kept } ?? shown.firstIndex { $0.value == selected }
            ?? (shown.isEmpty ? nil : 0)
    }

    /// ↑ and ↓ stop at the ends.
    public mutating func move(by offset: Int) {
        guard let highlighted else { return }
        self.highlighted = min(max(highlighted + offset, 0), shown.count - 1)
    }

    public mutating func highlight(_ index: Int) {
        guard shown.indices.contains(index) else { return }
        highlighted = index
    }

    /// Esc clears the query first. Returns false when there was none, so the picker closes.
    public mutating func clearQuery() -> Bool {
        guard !query.isEmpty else { return false }
        setQuery("")
        return true
    }
}
