import ErrorReports
import Foundation
import HelmCore
import os

/// Runs one invocation off the main actor and yields its parsed events as each chunk arrives, with the uptime the
/// chunk arrived at.
enum ProviderClient {
    private static let log = Logger(subsystem: "com.aljan.helm", category: "ai")

    struct Batch: Sendable {
        let events: [ChatEvent]
        let arrived: TimeInterval
    }

    /// The request failed before the reply started, so it can be retried.
    struct RequestFailure: Error {
        /// The HTTP status, or nil when the connection itself failed.
        let status: Int?
        let reason: String
        /// The error behind a failed connection, for the error report.
        var cause: (any Error)?

        static func unreachable(_ error: any Error) -> RequestFailure {
            RequestFailure(status: nil, reason: error.localizedDescription, cause: error)
        }
    }

    static func stream(_ invocation: ChatInvocation, parser: any StreamParser) -> AsyncThrowingStream<Batch, Error> {
        switch invocation {
        case .http(let request): http(request, parser: parser)
        case let .process(executable, arguments, directory, input):
            process(executable, arguments: arguments, directory: directory, input: input, parser: parser)
        }
    }

    private static func http(_ request: URLRequest, parser: any StreamParser) -> AsyncThrowingStream<Batch, Error> {
        AsyncThrowingStream { continuation in
            let task = Task.detached {
                var parser = parser
                let bytes: URLSession.AsyncBytes
                let response: URLResponse
                do {
                    (bytes, response) = try await URLSession.shared.bytes(for: request)
                } catch {
                    continuation.finish(throwing: RequestFailure.unreachable(error))
                    return
                }
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                guard (200..<300).contains(status) else {
                    continuation.finish(throwing: RequestFailure(status: status, reason: "HTTP \(status)"))
                    return
                }
                var line = Data()
                do {
                    for try await byte in bytes {
                        line.append(byte)
                        guard byte == UInt8(ascii: "\n") else { continue }
                        yield(parser.parse(line), to: continuation)
                        line.removeAll(keepingCapacity: true)
                    }
                } catch {
                    let lost = ReplyFailure(.connectionLost, error.localizedDescription, error: error)
                    let events = parser.parse(line) + parser.finish() + [.failed(lost)]
                    yield(events, to: continuation)
                    continuation.finish()
                    return
                }
                yield(parser.parse(line) + parser.finish(), to: continuation)
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// stdout is read on its own thread until the CLI closes it, and stderr on another, so neither pipe fills up.
    private static func process(
        _ executable: URL, arguments: [String], directory: URL, input: Data, parser: any StreamParser
    ) -> AsyncThrowingStream<Batch, Error> {
        AsyncThrowingStream { continuation in
            let process = Process()
            let stdin = Pipe()
            let stdout = Pipe()
            let stderr = Pipe()
            process.executableURL = executable
            process.arguments = arguments
            process.currentDirectoryURL = directory
            process.standardInput = stdin
            process.standardOutput = stdout
            process.standardError = stderr
            var environment = ProcessInfo.processInfo.environment
            // A GUI app's PATH holds only system folders; the CLI and the tools it runs live in the user's folders.
            let home = FileManager.default.homeDirectoryForCurrentUser.path
            environment["PATH"] = ["\(home)/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", environment["PATH"]]
                .compactMap { $0 }.joined(separator: ":")
            process.environment = environment
            do {
                try process.run()
            } catch {
                continuation.finish(throwing: RequestFailure.unreachable(error))
                return
            }
            let errors = ErrorText()
            let stderrDone = DispatchSemaphore(value: 0)
            DispatchQueue.global().async {
                let data = stderr.fileHandleForReading.readDataToEndOfFile()
                errors.text = String(bytes: data, encoding: .utf8) ?? ""
                stderrDone.signal()
            }
            let stdinDone = write(input, to: stdin.fileHandleForWriting, errors: errors)
            Thread.detachNewThread {
                var parser = parser
                while true {
                    let chunk = stdout.fileHandleForReading.availableData
                    guard !chunk.isEmpty else { break }
                    yield(parser.parse(chunk), to: continuation)
                }
                process.waitUntilExit()
                reportFailedExit(process)
                stderrDone.wait()
                stdinDone.wait()
                let exit = ClaudeCodeStreamParser.exited(status: process.terminationStatus, stderr: errors.text)
                    ?? errors.writeFailure.map(ChatEvent.failed)
                yield(parser.finish() + [exit].compactMap { $0 }, to: continuation)
                continuation.finish()
            }
            continuation.onTermination = { _ in
                if process.isRunning { process.terminate() }
            }
        }
    }

    /// The CLI's stderr may echo the prompt, so the report holds only the status. SIGTERM is Helm stopping the reply.
    private static func reportFailedExit(_ process: Process) {
        let stopped = process.terminationReason == .uncaughtSignal && process.terminationStatus == SIGTERM
        guard process.terminationStatus != 0, !stopped else { return }
        log.reportError("""
            ai.process.exited status=\(process.terminationStatus) reason=\(process.terminationReason.rawValue)
            """)
    }

    /// Writes on its own queue, so a CLI that reads slowly never blocks the caller; signals once the pipe is closed.
    private static func write(_ input: Data, to writer: FileHandle, errors: ErrorText) -> DispatchSemaphore {
        let done = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            // A CLI that exits before it reads its prompt must fail the write with EPIPE, not kill Helm.
            _ = fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1)
            do {
                try writer.write(contentsOf: input)
            } catch {
                errors.writeFailure = ReplyFailure(
                    .promptNotSent, "Failed to Send the Prompt: \(error.localizedDescription)", error: error
                )
            }
            try? writer.close()
            done.signal()
        }
        return done
    }

    private static func yield(_ events: [ChatEvent], to continuation: AsyncThrowingStream<Batch, Error>.Continuation) {
        guard !events.isEmpty else { return }
        continuation.yield(Batch(events: events, arrived: ProcessInfo.processInfo.systemUptime))
    }
}

/// Each field is written once by its stdin or stderr thread before it signals, and read only after both waits.
private final class ErrorText: @unchecked Sendable {
    var text = ""
    var writeFailure: ReplyFailure?
}
