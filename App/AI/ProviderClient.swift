import Foundation
import HelmCore

/// Runs one invocation off the main actor and yields its parsed events as each chunk arrives, with the uptime the
/// chunk arrived at.
enum ProviderClient {
    struct Batch: Sendable {
        let events: [ChatEvent]
        let arrived: TimeInterval
    }

    /// The request failed before the reply started, so it can be retried.
    struct RequestFailure: Error {
        /// The HTTP status, or nil when the connection itself failed.
        let status: Int?
        let reason: String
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
                    continuation.finish(throwing: RequestFailure(status: nil, reason: error.localizedDescription))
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
                    let events = parser.parse(line) + parser.finish() + [.failed(error.localizedDescription)]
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
                continuation.finish(throwing: RequestFailure(status: nil, reason: error.localizedDescription))
                return
            }
            stdin.fileHandleForWriting.write(input)
            try? stdin.fileHandleForWriting.close()
            let errors = ErrorText()
            let stderrDone = DispatchSemaphore(value: 0)
            DispatchQueue.global().async {
                let data = stderr.fileHandleForReading.readDataToEndOfFile()
                errors.text = String(bytes: data, encoding: .utf8) ?? ""
                stderrDone.signal()
            }
            Thread.detachNewThread {
                var parser = parser
                while true {
                    let chunk = stdout.fileHandleForReading.availableData
                    guard !chunk.isEmpty else { break }
                    yield(parser.parse(chunk), to: continuation)
                }
                process.waitUntilExit()
                stderrDone.wait()
                let exit = ClaudeCodeStreamParser.exited(status: process.terminationStatus, stderr: errors.text)
                yield(parser.finish() + [exit].compactMap { $0 }, to: continuation)
                continuation.finish()
            }
            continuation.onTermination = { _ in
                if process.isRunning { process.terminate() }
            }
        }
    }

    private static func yield(_ events: [ChatEvent], to continuation: AsyncThrowingStream<Batch, Error>.Continuation) {
        guard !events.isEmpty else { return }
        continuation.yield(Batch(events: events, arrived: ProcessInfo.processInfo.systemUptime))
    }
}

/// Written once by the stderr reader before it signals, and read only after the wait.
private final class ErrorText: @unchecked Sendable {
    var text = ""
}
