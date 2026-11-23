import ErrorReports
import Foundation

/// `errorDescription` is the HUD text, which may hold a script's stderr; a report sends only `reason` and `status`.
public struct SystemCommandError: LocalizedError, ReportableError {
    public enum Reason: String, CaseIterable, Sendable {
        case noOutputDevice, readOutputDeviceFailed, noMuteControl, readMuteFailed, setMuteFailed
        case noVolumeControl, readVolumeFailed, setVolumeFailed
        case lockScreenUnavailable, lockScreenFailed, processFailed, openFailed, mediaKeyEventFailed
        case noFrontmostApp, appDidNotQuit, ejectFailed
    }

    public let errorDescription: String?
    public let reason: Reason
    /// The OSStatus or exit status, when the failing call returned one; for a partial eject, the first failure's.
    public let status: Int32?
    /// How many items failed of how many tried, such as disks in Eject All Disks, which a report sends in place of
    /// their names.
    public let count: (failed: Int, of: Int)?

    public init(_ text: String, reason: Reason, status: Int32? = nil, count: (failed: Int, of: Int)? = nil) {
        errorDescription = text
        self.reason = reason
        self.status = status
        self.count = count
    }

    public var reportedCause: ReportMessage {
        switch (status, count) {
        case let (status?, count?): "\(code: reason) status=\(status) failed=\(count.failed) of=\(count.of)"
        case let (nil, count?): "\(code: reason) failed=\(count.failed) of=\(count.of)"
        case let (status?, nil): "\(code: reason) status=\(status)"
        case (nil, nil): "\(code: reason)"
        }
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
        throw SystemCommandError(reason.isEmpty ? fallback : reason, reason: .processFailed, status: status)
    }
}
