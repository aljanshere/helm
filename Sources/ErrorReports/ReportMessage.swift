import Foundation

/// Mirrors `OSLogPrivacy` for the local log line. Error reports hold no interpolated string, whatever its privacy,
/// because a string may hold text the user typed.
public enum LogPrivacy: Sendable {
    case `public`, `private`
}

/// A log line or toast text with three renderings: `shown` with every value (the toast on screen), `logged` with
/// private values as `<private>` (the local log), and `reported` (the error report). `reported` holds only the
/// literal text written at the call site, numbers, `code:` values, and error types; every other value becomes
/// `<redacted>`. The literal parts are `StaticString`s, so no runtime string can become one.
public struct ReportMessage: ExpressibleByStringInterpolation, Sendable, Equatable {
    public private(set) var shown = ""
    public private(set) var logged = ""
    public private(set) var reported = ""
    public private(set) var errors: [ReportedError] = []

    public init(stringLiteral value: StaticString) {
        var interpolation = StringInterpolation(literalCapacity: 0, interpolationCount: 0)
        interpolation.appendLiteral(value)
        self = interpolation.message
    }

    public init(stringInterpolation: StringInterpolation) {
        self = stringInterpolation.message
    }

    public struct StringInterpolation: StringInterpolationProtocol {
        var message = ReportMessage()

        public init(literalCapacity: Int, interpolationCount: Int) {}

        public mutating func appendLiteral(_ literal: StaticString) {
            let text = literal.description
            append(text, privacy: .public, reported: text)
        }

        public mutating func appendInterpolation(_ error: any Error, privacy: LogPrivacy = .private) {
            let reported = ReportedError(error)
            message.errors.append(reported)
            append(String(describing: error), privacy: privacy, reported: "<\(reported.type)>")
        }

        /// A value from a fixed set of string cases, such as a failure cause, which the report keeps.
        public mutating func appendInterpolation<Code: RawRepresentable & CaseIterable>(code: Code)
            where Code.RawValue == String {
            append(code.rawValue, privacy: .public, reported: code.rawValue)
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
            append(String(describing: value), privacy: privacy, reported: "<redacted>")
        }

        private mutating func append(_ text: String, privacy: LogPrivacy, reported: String) {
            message.shown += text
            message.logged += privacy == .private ? "<private>" : text
            message.reported += reported
        }
    }

    private init() {}
}

/// An error that states its cause in a form a report keeps: literals, numbers, and `code:` values, such as a reason
/// and an OSStatus. Its description may hold user text, so the report sends this in its place.
public protocol ReportableError: Error {
    var reportedCause: ReportMessage { get }
}

/// An error as a report holds it: its type and a stable code in `value`, never its description, which may hold user
/// text such as a file name or a filled-in link. A `ReportableError`'s value is its cause; a Swift enum's value is its
/// case name; an `NSError`'s type is its domain and code, and its value its underlying error's domain and code; any
/// other error's value is `<redacted>`.
///
/// No `NSError` domain is trusted to keep its description: even system domains (Cocoa, POSIX, URL) put file names,
/// paths, or URLs in it, and the domain and code already name the cause.
public struct ReportedError: Sendable, Equatable {
    public let type: String
    public let value: String

    public init(type: String, value: String) {
        self.type = type
        self.value = value
    }

    public init(_ error: any Error) {
        // CustomNSError: a type such as GRDB's DatabaseError names its domain and a code (the SQLite result code).
        let bridged = error is CocoaError || error is URLError || error is POSIXError || error is CustomNSError
        if Swift.type(of: error as Any) is NSError.Type || bridged {
            let error = error as NSError
            type = "\(Self.domain(error.domain)) \(error.code)"
            let underlying = error.userInfo[NSUnderlyingErrorKey] as? NSError
            value = underlying.map { "underlying \(Self.domain($0.domain)) \($0.code)" } ?? "<redacted>"
            return
        }
        // A private type's name holds "(unknown context at $…)", an address that would split one issue per build.
        type = String(reflecting: Swift.type(of: error)).replacing(/\(unknown context at \$[0-9a-f]+\)\./, with: "")
        if let reportable = error as? any ReportableError {
            value = reportable.reportedCause.reported
        } else if let decoding = error as? DecodingError {
            value = Self.describe(decoding)
        } else if Mirror(reflecting: error).displayStyle == .enum {
            value = Self.caseName(error)
        } else {
            value = "<redacted>"
        }
    }

    /// A domain is code's constant, but any code can build one at run time from user text, so only the shapes of a
    /// constant pass: `NS…ErrorDomain` and `kCFErrorDomain…`, reverse DNS (`com.apple.x`), and a Swift type
    /// (`GRDB.DatabaseError`).
    private static func domain(_ domain: String) -> String {
        let constant = /[A-Za-z]+ErrorDomain|kCFErrorDomain[A-Za-z]+/
        let reverseDNS = /[a-z]{2,}(?:\.[A-Za-z][A-Za-z0-9-]*){2,}/
        let swiftType = /[A-Z][A-Za-z0-9_]*(?:\.[A-Z][A-Za-z0-9_]*)+/
        let shaped = [constant, reverseDNS, swiftType].contains { (try? $0.wholeMatch(in: domain)) != nil }
        return shaped && domain.count <= 100 ? domain : "<redacted>"
    }

    /// A case with a payload is the mirror's one child, labeled with the case name. A case without one prints its
    /// name from the type's metadata, unless the enum describes itself, which may print anything.
    private static func caseName(_ error: any Error) -> String {
        if let label = Mirror(reflecting: error).children.first?.label { return label }
        // The metatype, because `error is CustomStringConvertible` is always true through the NSError bridge.
        let type = Swift.type(of: error)
        guard !(type is CustomStringConvertible.Type || type is CustomDebugStringConvertible.Type) else {
            return "<redacted>"
        }
        return String(describing: error)
    }

    /// The kind, and the missing key when it is a `CodingKeys` case, a field of one of Helm's types. A key built at
    /// run time and the coding path are left out: they may hold a dictionary key, which can be user text.
    private static func describe(_ error: DecodingError) -> String {
        switch error {
        case .typeMismatch: "typeMismatch"
        case .valueNotFound: "valueNotFound"
        case .keyNotFound(let key, _):
            Mirror(reflecting: key).displayStyle == .enum && Mirror(reflecting: key).children.isEmpty
                ? "keyNotFound \(key.stringValue)" : "keyNotFound"
        case .dataCorrupted: "dataCorrupted"
        @unknown default: "unknown"
        }
    }
}
