import Foundation
import os

/// Queues events as files and sends them oldest first. All state lives on `queue`, so the caller's thread only pays
/// for the hop, except a fatal report, which is written before `record` returns.
final class Reporter: @unchecked Sendable {
    /// The HTTP status, or nil when the request never got an answer.
    typealias Send = @Sendable (URLRequest, @escaping @Sendable (Int?) -> Void) -> Void

    static let maxQueued = 50
    /// A call site that fails in a loop sends this many reports per launch, then stops.
    static let maxPerSite = 10
    static let firstRetry: TimeInterval = 30
    static let lastRetry: TimeInterval = 3600

    private let dsn: DSN
    private let directory: URL
    private let app: AppInfo
    private let send: Send
    private let queue = DispatchQueue(label: "com.aljan.helm.error-reports", qos: .utility)
    private let log = Logger(subsystem: "com.aljan.helm", category: "error-reports")
    private var sentPerSite: [String: Int] = [:]
    private var sending = false
    private var failures = 0

    init(dsn: DSN, directory: URL, app: AppInfo, send: @escaping Send) {
        self.dsn = dsn
        self.directory = directory
        self.app = app
        self.send = send
        queue.async { self.flush() }
    }

    func record(_ report: ErrorReport) {
        let date = Date()
        guard report.level == .fatal else {
            queue.async { self.store(report, date: date) }
            return
        }
        queue.sync { self.store(report, date: date) }
    }

    /// Waits for the work queued so far, for tests.
    func drain() {
        queue.sync {}
    }

    /// Turns the crash a signal handler left on disk into a report.
    func sendPendingCrash() {
        queue.async {
            for name in [CrashHandler.exceptionFile, CrashHandler.signalFile] {
                let url = self.directory.appending(path: name)
                guard let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
                try? FileManager.default.removeItem(at: url)
                self.store(CrashLog.report(from: text), date: Date())
                // An uncaught exception ends in SIGABRT, so its signal file repeats it.
                if name == CrashHandler.exceptionFile {
                    try? FileManager.default.removeItem(at: self.directory.appending(path: CrashHandler.signalFile))
                }
            }
        }
    }

    private func store(_ report: ErrorReport, date: Date) {
        let site = report.frames.first.map { "\($0.file ?? $0.image):\($0.line ?? 0)" } ?? report.kind.rawValue
        let count = sentPerSite[site, default: 0]
        guard report.kind == .crash || count < Self.maxPerSite else { return }
        sentPerSite[site] = count + 1
        let id = UUID()
        let event = EventBuilder.event(report, app: app, id: id, date: date)
        let name = String(format: "%013.0f-", date.timeIntervalSince1970 * 1000) + id.uuidString + ".json"
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try event.write(to: directory.appending(path: name), options: .atomic)
        } catch {
            // Not reported: a report about failing to store reports would loop.
            log.error("error_reports.store failed: \(error, privacy: .public)")
            return
        }
        trim()
        flush()
    }

    private func queued() -> [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    private func trim() {
        for url in queued().dropLast(Self.maxQueued) {
            try? FileManager.default.removeItem(at: url)
        }
    }

    private func flush() {
        guard !sending, let next = queued().first else { return }
        guard let event = try? Data(contentsOf: next), let id = UUID(uuidString: String(next.deletingPathExtension()
            .lastPathComponent.drop { $0 != "-" }.dropFirst())) else {
            try? FileManager.default.removeItem(at: next)
            return flush()
        }
        sending = true
        var request = URLRequest(url: dsn.envelopeURL)
        request.httpMethod = "POST"
        request.httpBody = EventBuilder.envelope(event: event, id: id, dsn: dsn, sentAt: Date())
        request.setValue("application/x-sentry-envelope", forHTTPHeaderField: "Content-Type")
        request.setValue(
            "Sentry sentry_version=7, sentry_client=helm.error-reports/1.0.0, sentry_key=\(dsn.key)",
            forHTTPHeaderField: "X-Sentry-Auth"
        )
        send(request) { status in
            self.queue.async { self.finish(next, status: status) }
        }
    }

    private func finish(_ file: URL, status: Int?) {
        sending = false
        switch status {
        case .some(200..<300):
            failures = 0
            try? FileManager.default.removeItem(at: file)
            flush()
        case .some(429), .some(500...), nil:
            failures += 1
            let delay = min(Self.firstRetry * pow(2, Double(failures - 1)), Self.lastRetry)
            log.warning("error_reports.send failed status=\(status ?? 0) retry_in=\(delay)s")
            queue.asyncAfter(deadline: .now() + delay) { self.flush() }
        case .some(let status):
            // The server will never take this event, such as one over its size limit; keep the rest moving.
            log.error("error_reports.send rejected status=\(status)")
            try? FileManager.default.removeItem(at: file)
            flush()
        }
    }

    private static let session = URLSession(configuration: .ephemeral)

    static let urlSessionSend: Send = { request, done in
        session.dataTask(with: request) { _, response, _ in
            done((response as? HTTPURLResponse)?.statusCode)
        }.resume()
    }
}
