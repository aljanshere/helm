import Foundation

/// Fills a link template's placeholders. In a URL link every filled-in value is percent-encoded, so `a b&c` stays
/// one query value; a path gets the values as they are.
public struct PlaceholderResolver: Sendable {
    private static let unreserved = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"
    )

    let clipboard: String?
    let now: Date
    let locale: Locale
    let timeZone: TimeZone
    let uuid: UUID

    public init(
        clipboard: String?, now: Date = Date(), locale: Locale = .current, timeZone: TimeZone = .current,
        uuid: UUID = UUID()
    ) {
        self.clipboard = clipboard
        self.now = now
        self.locale = locale
        self.timeZone = timeZone
        self.uuid = uuid
    }

    /// `arguments` holds one value per template argument. An empty value takes the argument's default.
    public func resolve(_ template: LinkTemplate, arguments: [String]) -> String {
        template.parts.map { part in
            switch part {
            case .text(let text):
                return text
            case .placeholder(let placeholder):
                let value = value(of: placeholder, in: template, arguments: arguments)
                guard !template.isPath else { return value }
                return value.addingPercentEncoding(withAllowedCharacters: Self.unreserved) ?? value
            }
        }.joined()
    }

    private func value(of placeholder: Placeholder, in template: LinkTemplate, arguments: [String]) -> String {
        guard case .argument(let index) = placeholder else { return value(of: placeholder) }
        let typed = arguments.indices.contains(index) ? arguments[index] : ""
        return typed.isEmpty ? template.arguments[index].defaultValue ?? "" : typed
    }

    /// The value of a placeholder that needs no link, as snippets use them. An argument has no value outside a link.
    func value(of placeholder: Placeholder) -> String {
        switch placeholder {
        case .argument: return ""
        case .clipboard: return clipboard ?? ""
        case .date: return format(date: .medium, time: .none)
        case .time: return format(date: .none, time: .short)
        case .datetime: return format(date: .medium, time: .short)
        case .day:
            let formatter = formatter()
            formatter.setLocalizedDateFormatFromTemplate("EEEE")
            return formatter.string(from: now)
        case .uuid: return uuid.uuidString
        }
    }

    private func format(date: DateFormatter.Style, time: DateFormatter.Style) -> String {
        let formatter = formatter()
        formatter.dateStyle = date
        formatter.timeStyle = time
        return formatter.string(from: now)
    }

    private func formatter() -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        return formatter
    }
}
