import Foundation

/// Mirrors `OSLogPrivacy` for the local log line. Error reports hold no interpolated string marked `public` or
/// `private`, because a string may hold text the user typed.
public enum LogPrivacy: Sendable {
    case `public`, `private`
    /// Public, and also sent in reports when it is a code identifier such as a parser or command name.
    case reported
}

/// A log line or toast text with three renderings: `shown` with every value (the toast on screen), `logged` with
/// private values as `<private>` (the local log), and `reported` with only the literal text, numbers, and error
/// types (the error report). Interpolated strings and other values become `<redacted>` in `reported`.
public struct ReportMessage: ExpressibleByStringInterpolation, Sendable, Equatable {
    public private(set) var shown = ""
    public private(set) var logged = ""
    public private(set) var reported = ""
    public private(set) var errors: [ReportedError] = []

    public init(stringLiteral value: String) {
        shown = value
        logged = value
        reported = value
    }

    public init(stringInterpolation: StringInterpolation) {
        self = stringInterpolation.message
    }

    public struct StringInterpolation: StringInterpolationProtocol {
        var message = ReportMessage(stringLiteral: "")

        public init(literalCapacity: Int, interpolationCount: Int) {}

        public mutating func appendLiteral(_ literal: String) {
            append(literal, privacy: .public, reported: literal)
        }

        public mutating func appendInterpolation(_ error: any Error, privacy: LogPrivacy = .private) {
            let reported = ReportedError(error)
            message.errors.append(reported)
            append(String(describing: error), privacy: privacy, reported: "<\(reported.type)>")
        }

        public mutating func appendInterpolation(_ value: some BinaryInteger, privacy: LogPrivacy = .public) {
            append(String(value), privacy: privacy, reported: String(value))
        }

        public mutating func appendInterpolation(_ value: Double, privacy: LogPrivacy = .public) {
            append(String(value), privacy: privacy, reported: String(value))
        }

        public mutating func appendInterpolation(_ value: Bool, privacy: LogPrivacy = .public) {
            append(String(value), privacy: privacy, reported: String(value))
        }

        public mutating func appendInterpolation(_ value: some Any, privacy: LogPrivacy = .private) {
            let text = String(describing: value)
            append(text, privacy: privacy, reported: privacy == .reported ? ErrorReport.safeTag(text) : "<redacted>")
        }

        private mutating func append(_ text: String, privacy: LogPrivacy, reported: String) {
            message.shown += text
            message.logged += privacy == .private ? "<private>" : text
            message.reported += reported
        }
    }
}

/// An error as a report holds it: its type and a description that cannot hold user text. A Swift enum keeps only its
/// case name, because its payload may be user text; an `NSError` keeps its domain, code, and scrubbed description.
public struct ReportedError: Sendable, Equatable {
    public let type: String
    public let value: String

    public init(type: String, value: String) {
        self.type = type
        self.value = value
    }

    public init(_ error: any Error) {
        let bridged = error is CocoaError || error is URLError || error is POSIXError
        if Swift.type(of: error as Any) is NSError.Type || bridged {
            let error = error as NSError
            type = "\(error.domain) \(error.code)"
            let underlying = (error.userInfo[NSUnderlyingErrorKey] as? NSError).map { " (\($0.domain) \($0.code))" }
            value = Scrubber.scrub(error.localizedDescription + (underlying ?? ""))
            return
        }
        // A private type's name holds "(unknown context at $…)", an address that would split one issue per build.
        type = String(reflecting: Swift.type(of: error)).replacing(/\(unknown context at \$[0-9a-f]+\)\./, with: "")
        if let decoding = error as? DecodingError {
            value = Self.describe(decoding)
        } else if Mirror(reflecting: error).displayStyle == .enum {
            value = String(String(describing: error).prefix { $0 != "(" })
        } else {
            value = Scrubber.scrub(String(describing: error))
        }
    }

    /// A decoding error names the keys it walked, which are field names in Helm's own types, never values.
    private static func describe(_ error: DecodingError) -> String {
        let (kind, context): (String, DecodingError.Context?) = switch error {
        case .typeMismatch(_, let context): ("typeMismatch", context)
        case .valueNotFound(_, let context): ("valueNotFound", context)
        case .keyNotFound(let key, let context): ("keyNotFound \(key.stringValue)", context)
        case .dataCorrupted(let context): ("dataCorrupted", context)
        @unknown default: ("unknown", nil)
        }
        let path = context?.codingPath.map(\.stringValue).joined(separator: ".") ?? ""
        return Scrubber.scrub(path.isEmpty ? kind : "\(kind) at \(path)")
    }
}
