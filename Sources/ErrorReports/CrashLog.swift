import Foundation

/// Reads what `CrashHandler` wrote, and the symbol lines of `backtrace_symbols` and `callStackSymbols`.
enum CrashLog {
    static let signalNames: [Int32: String] = [
        SIGSEGV: "SIGSEGV", SIGBUS: "SIGBUS", SIGILL: "SIGILL", SIGTRAP: "SIGTRAP", SIGABRT: "SIGABRT",
        SIGFPE: "SIGFPE"
    ]

    /// `text` is `key=value` lines (release, signal), then one symbol line per frame.
    static func report(from text: String) -> ErrorReport {
        var fields: [String: String] = [:]
        var symbols: [String] = []
        for line in text.split(separator: "\n").map(String.init) {
            if symbols.isEmpty, let equals = line.firstIndex(of: "="), !line.hasPrefix(" "),
               line[..<equals].allSatisfy({ $0.isLetter || $0 == "_" }) {
                fields[String(line[..<equals])] = String(line[line.index(after: equals)...])
            } else {
                symbols.append(line)
            }
        }
        let number = Int32(fields["signal"] ?? "") ?? 0
        let name = signalNames[number] ?? "signal \(number)"
        // The first frames are the handler itself.
        let frames = frames(from: symbols).drop { $0.function.contains("CrashHandler") || $0.function == "_sigtramp" }
        return ErrorReport(
            kind: .crash, level: .fatal, message: "Helm crashed with \(name)",
            errors: [ReportedError(type: name, value: "Helm crashed with \(name)")], frames: Array(frames),
            release: fields["release"]
        )
    }

    /// The reason is never sent: it is free text that may describe an object holding user data. The name, from a
    /// fixed set, and the stack say where it came from.
    static func report(exception: NSException, fatal: Bool) -> ErrorReport {
        let name = (ExceptionName(rawValue: exception.name.rawValue) ?? .other).rawValue
        return ErrorReport(
            kind: .crash, level: fatal ? .fatal : .error, message: name,
            errors: [ReportedError(type: name, value: "<redacted>")], frames: frames(from: exception.callStackSymbols)
        )
    }

    /// Foundation's and AppKit's exception names. Any other name is code outside Helm's control, so it is not sent.
    enum ExceptionName: String {
        case generic = "NSGenericException", range = "NSRangeException"
        case invalidArgument = "NSInvalidArgumentException"
        case internalInconsistency = "NSInternalInconsistencyException"
        case malloc = "NSMallocException", objectInaccessible = "NSObjectInaccessibleException"
        case objectNotAvailable = "NSObjectNotAvailableException", destinationInvalid = "NSDestinationInvalidException"
        case portTimeout = "NSPortTimeoutException", portSend = "NSPortSendException"
        case portReceive = "NSPortReceiveException", invalidSendPort = "NSInvalidSendPortException"
        case invalidReceivePort = "NSInvalidReceivePortException", oldStyle = "NSOldStyleException"
        case characterConversion = "NSCharacterConversionException"
        case fileHandleOperation = "NSFileHandleOperationException"
        case inconsistentArchive = "NSInconsistentArchiveException"
        case invalidArchiveOperation = "NSInvalidArchiveOperationException"
        case invalidUnarchiveOperation = "NSInvalidUnarchiveOperationException"
        case undefinedKey = "NSUndefinedKeyException", parseError = "NSParseErrorException"
        case accessibility = "NSAccessibilityException", imageCache = "NSImageCacheException"
        case other = "OtherException"
    }

    /// Parses lines like `3   Helm   0x0000000102a3b4c8 $s4Helm3fooyyF + 40`.
    static func frames(from lines: [String]) -> [ErrorReport.Frame] {
        lines.compactMap { line in
            let parts = line.split(separator: " ", maxSplits: 3, omittingEmptySubsequences: true)
            guard parts.count == 4, parts[2].hasPrefix("0x"), let address = UInt(parts[2].dropFirst(2), radix: 16)
            else { return nil }
            let symbol = parts[3].components(separatedBy: " + ").first ?? String(parts[3])
            return ErrorReport.Frame(function: Symbols.demangle(symbol), image: String(parts[1]), address: address)
        }
    }
}
