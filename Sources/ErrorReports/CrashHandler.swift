import Darwin
import Foundation

/// Writes a crash to disk from inside the signal handler, for `Reporter` to send on the next launch. The handler may
/// only make async-signal-safe calls, so every buffer it touches is allocated by `install`.
enum CrashHandler {
    static let signalFile = "crash.log"
    private static let signals: [Int32] = [SIGSEGV, SIGBUS, SIGILL, SIGTRAP, SIGABRT, SIGFPE]
    private static let maxFrames: Int32 = 128
    private static let contextCapacity = 512

    nonisolated(unsafe) private static var path: UnsafeMutablePointer<CChar>?
    nonisolated(unsafe) private static var header: UnsafeMutableBufferPointer<UInt8>?
    nonisolated(unsafe) private static var context = UnsafeMutableBufferPointer<UInt8>.allocate(capacity: 512)
    nonisolated(unsafe) private static var contextLength = 0
    nonisolated(unsafe) private static var signalLine: UnsafeMutableBufferPointer<UInt8> = {
        let line = Array("signal=00\n".utf8)
        let buffer = UnsafeMutableBufferPointer<UInt8>.allocate(capacity: line.count)
        _ = buffer.initialize(from: line)
        return buffer
    }()
    nonisolated(unsafe) private static var frames = UnsafeMutablePointer<UnsafeMutableRawPointer?>.allocate(
        capacity: 128
    )
    nonisolated(unsafe) private static var previous = UnsafeMutablePointer<sigaction>.allocate(capacity: 64)
    /// Set by the exception handler, whose report already holds the crash that `abort` raises next.
    nonisolated(unsafe) static var exceptionRecorded = false

    static func install(directory: URL, release: String) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        path = strdup(directory.appending(path: signalFile).path)
        let line = Array("release=\(release)\n".utf8)
        let buffer = UnsafeMutableBufferPointer<UInt8>.allocate(capacity: line.count)
        _ = buffer.initialize(from: line)
        header = buffer
        // Lazy statics initialize on first use, and the handler must not be that first use.
        _ = (context, contextLength, signalLine, frames, previous, exceptionRecorded)
        var stack = stack_t(ss_sp: malloc(Int(SIGSTKSZ) * 4), ss_size: Int(SIGSTKSZ) * 4, ss_flags: 0)
        sigaltstack(&stack, nil)
        for signal in signals {
            var action = sigaction()
            action.__sigaction_u.__sa_sigaction = handle
            action.sa_flags = SA_SIGINFO | SA_ONSTACK
            sigemptyset(&action.sa_mask)
            sigaction(signal, &action, previous + Int(signal))
        }
        NSSetUncaughtExceptionHandler { exception in
            CrashHandler.exceptionRecorded = true
            ErrorReports.record(CrashLog.report(exception: exception, fatal: true))
        }
    }

    /// Copies the context into the buffer the handler writes. A crash during the copy may write a torn context.
    static func setContext(_ values: [String: String]) {
        let text = values.sorted { $0.key < $1.key }.map { "\($0.key)=\(ErrorReport.safeTag($0.value))\n" }.joined()
        let bytes = Array(text.utf8.prefix(contextCapacity))
        contextLength = 0
        _ = context.initialize(from: bytes)
        contextLength = bytes.count
    }

    private static let handle: @convention(c) (Int32, UnsafeMutablePointer<__siginfo>?, UnsafeMutableRawPointer?)
        -> Void = { signal, _, _ in
            if !CrashHandler.exceptionRecorded, let path = CrashHandler.path {
                CrashHandler.write(signal, to: path)
            }
            sigaction(signal, CrashHandler.previous + Int(signal), nil)
            raise(signal)
        }

    private static func write(_ signal: Int32, to path: UnsafeMutablePointer<CChar>) {
        // O_EXCL: when two threads crash at once, the first writes the file and the second skips it, so the lines
        // never interleave.
        let file = open(path, O_WRONLY | O_CREAT | O_EXCL, 0o600)
        guard file >= 0 else { return }
        if let header { Darwin.write(file, header.baseAddress, header.count) }
        Darwin.write(file, context.baseAddress, contextLength)
        // The two digits of "signal=NN\n", without an allocating formatter.
        signalLine[7] = 48 + UInt8(signal / 10)
        signalLine[8] = 48 + UInt8(signal % 10)
        Darwin.write(file, signalLine.baseAddress, signalLine.count)
        let count = backtrace(frames, maxFrames)
        backtrace_symbols_fd(frames, count, file)
        close(file)
    }
}
