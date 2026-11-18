import Foundation

public struct SystemCommandError: LocalizedError {
    public let errorDescription: String?

    public init(_ text: String) {
        errorDescription = text
    }
}

public enum ChildProcess {
    /// Waits for the child off the main thread, so a slow Apple Event (Finder emptying a full Trash) never blocks
    /// it, and throws the child's stderr when it exits with a nonzero status.
    public static func run(_ executable: URL, _ arguments: [String]) async throws {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        let errors = Pipe()
        process.standardError = errors
        try process.run()
        let (stderr, status) = await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                // Draining stderr while the child runs keeps a full pipe (64 KB) from blocking the child's writes.
                let stderr = errors.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                continuation.resume(returning: (stderr, process.terminationStatus))
            }
        }
        guard status != 0 else { return }
        let text = String(bytes: stderr, encoding: .utf8) ?? ""
        // osascript prefixes the error with the script range, as in "0:34: execution error: ".
        let prefix = text.range(of: "execution error: ")
        let reason = String(prefix.map { text[$0.upperBound...] } ?? Substring(text))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = "\(executable.lastPathComponent) Stopped with Status \(status)"
        throw SystemCommandError(reason.isEmpty ? fallback : reason)
    }
}
