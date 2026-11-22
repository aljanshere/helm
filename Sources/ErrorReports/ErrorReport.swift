import Foundation

/// One problem to report. Every text in it is already safe to send: `message` is a `ReportMessage.reported`
/// rendering or a fixed string, `errors` are `ReportedError`s, and `tags` hold identifiers checked by `safeTag`.
/// `EventBuilder` still scrubs the message and codes, as a second line.
public struct ErrorReport: Sendable, Equatable {
    public enum Kind: String, Sendable {
        /// A `.error` or `.fault` log line.
        case log
        /// A failure toast the user saw.
        case toast
        /// A signal or an uncaught exception, read back on the next launch.
        case crash
        /// The main thread stopped answering.
        case hang
    }

    public enum Level: String, Sendable {
        case warning, error, fatal
    }

    public struct Frame: Sendable, Equatable {
        public let function: String
        public let image: String
        public let address: UInt?
        public let file: String?
        public let line: Int?

        public init(function: String, image: String, address: UInt? = nil, file: String? = nil, line: Int? = nil) {
            self.function = function
            self.image = image
            self.address = address
            self.file = file
            self.line = line
        }
    }

    public let kind: Kind
    public let level: Level
    public let message: String
    public let errors: [ReportedError]
    /// Innermost first.
    public let frames: [Frame]
    public let tags: [String: String]
    /// The release that crashed, when it is not the one sending.
    public let release: String?

    /// Internal, so code outside this module reports only through a `ReportMessage` or an exception, never a
    /// runtime string.
    init(
        kind: Kind, level: Level, message: String, errors: [ReportedError] = [], frames: [Frame],
        tags: [String: String] = [:], release: String? = nil
    ) {
        self.kind = kind
        self.level = level
        self.message = message
        self.errors = errors
        self.frames = frames
        self.tags = tags.mapValues(Self.safeTag)
        self.release = release
    }

    /// A tag value is a code identifier or a comma list of them, such as a screen name or JSON field names, never
    /// free text.
    public static func safeTag(_ value: String) -> String {
        value.wholeMatch(of: /[A-Za-z0-9_.:,\-]{1,200}/) == nil ? "<redacted>" : value
    }
}
