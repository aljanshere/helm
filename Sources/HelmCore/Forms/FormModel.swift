/// A form's fields, values, and errors. Errors show only after the first submit; from then on each edit checks its
/// own field again, so an error clears as soon as the field is filled.
public struct FormModel: Equatable, Sendable {
    public struct Option: Equatable, Sendable {
        public let title: String
        public let value: String
        public let icon: IconRef?
        /// The picker draws a line between groups.
        public let group: Int

        public init(title: String, value: String, icon: IconRef? = nil, group: Int = 0) {
            self.title = title
            self.value = value
            self.icon = icon
            self.group = group
        }
    }

    public enum Kind: Equatable, Sendable {
        case text(placeholder: String)
        /// One value that wraps over several lines, such as a long link; ↵ never starts a new line.
        case longText(placeholder: String)
        /// Several lines; ↵ starts a new line.
        case textArea
        case dropdown([Option])
    }

    public struct Field: Equatable, Sendable {
        public let id: String
        public let title: String
        public let kind: Kind
        public let isRequired: Bool
        /// A line of help under the field, such as which placeholders a link takes.
        public let hint: String?
        /// Sits right of the field before it, in that field's row, and the two share the row's width. Its title is
        /// for accessibility only.
        public let sharesRow: Bool
        public fileprivate(set) var value: String

        public init(
            id: String, title: String, kind: Kind, isRequired: Bool = false, hint: String? = nil,
            sharesRow: Bool = false, value: String = ""
        ) {
            self.id = id
            self.title = title
            self.kind = kind
            self.isRequired = isRequired
            self.hint = hint
            self.sharesRow = sharesRow
            self.value = value
        }
    }

    public private(set) var fields: [Field]
    public private(set) var errors: [String: String] = [:]
    private var hasSubmitted = false

    public init(fields: [Field]) {
        self.fields = fields
    }

    public subscript(id: String) -> String {
        fields.first { $0.id == id }?.value ?? ""
    }

    public mutating func set(_ value: String, for id: String) {
        guard let index = fields.firstIndex(where: { $0.id == id }) else { return }
        fields[index].value = value
        if hasSubmitted { errors[id] = Self.error(in: fields[index]) }
    }

    public mutating func submit() -> Bool {
        hasSubmitted = true
        errors = Dictionary(uniqueKeysWithValues: fields.compactMap { field in
            Self.error(in: field).map { (field.id, $0) }
        })
        return errors.isEmpty
    }

    /// An error only the caller can find, such as a keyword another snippet holds. It shows until the field changes.
    public mutating func setError(_ error: String, for id: String) {
        hasSubmitted = true
        errors[id] = error
    }

    private static func error(in field: Field) -> String? {
        guard field.isRequired, field.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return "\(field.title) is required"
    }
}
