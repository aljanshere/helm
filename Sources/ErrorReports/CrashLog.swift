import Foundation

/// Reads what `CrashHandler` wrote, and the symbol lines of `backtrace_symbols` and `callStackSymbols`.
enum CrashLog {
    static let signalNames: [Int32: String] = [
        SIGSEGV: "SIGSEGV", SIGBUS: "SIGBUS", SIGILL: "SIGILL", SIGTRAP: "SIGTRAP", SIGABRT: "SIGABRT",
        SIGFPE: "SIGFPE"
    ]

    /// `text` is `key=value` lines (release, context, signal), then one symbol line per frame.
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
        let release = fields.removeValue(forKey: "release")
        fields.removeValue(forKey: "signal")
        // The first frames are the handler itself.
        let frames = frames(from: symbols).drop { $0.function.contains("CrashHandler") || $0.function == "_sigtramp" }
        return ErrorReport(
            kind: .crash, level: .fatal, message: "Helm crashed with \(name)",
            errors: [ReportedError(type: name, value: "Helm crashed with \(name)")], frames: Array(frames),
            tags: fields, release: release
        )
    }

    /// The reason is never sent: it is free text that may describe an object holding user data. The name and the
    /// stack say where it came from.
    static func report(exception: NSException, fatal: Bool) -> ErrorReport {
        let name = ErrorReport.safeTag(exception.name.rawValue)
        return ErrorReport(
            kind: .crash, level: fatal ? .fatal : .error, message: name,
            errors: [ReportedError(type: name, value: "<redacted>")], frames: frames(from: exception.callStackSymbols),
            tags: ErrorReports.currentContext()
        )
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
