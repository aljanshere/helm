import Foundation

public enum Placeholder: Equatable, Sendable {
    /// An index into `LinkTemplate.arguments`.
    case argument(Int)
    case clipboard, date, time, datetime, day, uuid

    /// The placeholders without attributes, by the name written between the braces.
    static let named: [String: Placeholder] = [
        "clipboard": .clipboard, "date": .date, "time": .time, "datetime": .datetime, "day": .day, "uuid": .uuid
    ]
}

public enum TemplatePart: Equatable, Sendable {
    case text(String)
    case placeholder(Placeholder)
}

/// A quicklink's link with its placeholders parsed. Text in braces that is no placeholder stays literal text.
public struct LinkTemplate: Equatable, Sendable {
    public struct Argument: Equatable, Sendable {
        public let name: String?
        public let defaultValue: String?

        public init(name: String?, defaultValue: String? = nil) {
            self.name = name
            self.defaultValue = defaultValue
        }

        public var isRequired: Bool { defaultValue == nil }
    }

    public enum ParseError: Error, Equatable {
        case unclosedBrace
        case tooManyArguments
    }

    public static let argumentLimit = 3

    public let raw: String
    public let parts: [TemplatePart]
    /// Each unnamed `{argument}` is its own argument; a name used twice is one argument.
    public let arguments: [Argument]

    public init(_ raw: String) throws {
        var parts: [TemplatePart] = []
        var arguments: [Argument] = []
        var rest = raw[...]
        func append(_ text: Substring) {
            guard !text.isEmpty else { return }
            if case .text(let last) = parts.last {
                parts[parts.count - 1] = .text(last + text)
            } else {
                parts.append(.text(String(text)))
            }
        }
        while let open = rest.firstIndex(of: "{") {
            guard let close = rest[open...].firstIndex(of: "}") else { throw ParseError.unclosedBrace }
            append(rest[..<open])
            if let placeholder = Self.placeholder(rest[rest.index(after: open)..<close], arguments: &arguments) {
                parts.append(.placeholder(placeholder))
            } else {
                append(rest[open...close])
            }
            rest = rest[rest.index(after: close)...]
        }
        append(rest)
        guard arguments.count <= Self.argumentLimit else { throw ParseError.tooManyArguments }
        self.raw = raw
        self.parts = parts
        self.arguments = arguments
    }

    /// A link that does not parse, such as one saved before placeholders with an unclosed brace or 4 arguments,
    /// stays literal text, so it still opens as it did.
    public init(lenient raw: String) {
        guard let template = try? LinkTemplate(raw) else {
            self.raw = raw
            parts = [.text(raw)]
            arguments = []
            return
        }
        self = template
    }

    public var usesClipboard: Bool {
        parts.contains(.placeholder(.clipboard))
    }

    /// A link that starts with "/" or "~" is a file or folder path; anything else is a URL.
    public var isPath: Bool {
        let text = raw.drop { $0 == " " }
        return text.hasPrefix("/") || text.hasPrefix("~")
    }

    private static func placeholder(_ body: Substring, arguments: inout [Argument]) -> Placeholder? {
        let body = body.trimmingCharacters(in: .whitespaces)
        if let simple = Placeholder.named[body] { return simple }
        guard body == "argument" || body.hasPrefix("argument ") else { return nil }
        let attributes = Dictionary(
            body.matches(of: #/(\w+)\s*=\s*"([^"]*)"/#).map { (String($0.output.1), String($0.output.2)) }
        ) { first, _ in first }
        let name = attributes["name"]
        if let name, let index = arguments.firstIndex(where: { $0.name == name }) { return .argument(index) }
        arguments.append(Argument(name: name, defaultValue: attributes["default"]))
        return .argument(arguments.count - 1)
    }
}
