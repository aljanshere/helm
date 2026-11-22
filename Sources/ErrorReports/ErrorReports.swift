import Foundation
import os
import Synchronization

/// The process-wide entry point. Until `start` runs (always, in `swift test`), recording does nothing, so no test
/// and no unconfigured build reaches the network.
public enum ErrorReports {
    private static let reporter = Mutex<Reporter?>(nil)

    /// Starts reporting to `dsn`, queueing events under `directory`. Call once, on the main thread, early in launch.
    public static func start(dsn: DSN, directory: URL, app: AppInfo = .current()) {
        let started = Reporter(dsn: dsn, directory: directory, app: app, send: Reporter.urlSessionSend)
        reporter.withLock { $0 = started }
        CrashHandler.install(directory: directory, release: app.release)
        HangWatchdog.start()
        started.sendPendingCrash()
    }

    /// The DSN to report to: `HELM_ERROR_REPORTS_DSN` from the environment when set (an empty value turns reports
    /// off), else the build's `HelmErrorReportsDSN`, which test builds (`com.aljan.helm.verify*`) never use.
    public static func dsn(environment: [String: String], bundle: Bundle = .main) -> DSN? {
        if let override = environment["HELM_ERROR_REPORTS_DSN"] { return DSN(override) }
        guard bundle.bundleIdentifier?.hasPrefix("com.aljan.helm.verify") == false else { return nil }
        return (bundle.object(forInfoDictionaryKey: "HelmErrorReportsDSN") as? String).flatMap(DSN.init)
    }

    /// `site` is the code that found the problem. A fatal report is written to disk before this returns, because
    /// the process may exit right after.
    public static func record(_ kind: ErrorReport.Kind, _ level: ErrorReport.Level, _ message: ReportMessage,
                              site: ErrorReport.Frame, tags: [ErrorReport.Tag] = []) {
        record(ErrorReport(kind: kind, level: level, message: message.reported, errors: message.errors,
                           frames: [site], tags: Dictionary(tags.map { ($0.name, $0.value) }) { $1 }))
    }

    /// An exception something caught, so Helm runs on.
    public static func record(exception: NSException) {
        record(CrashLog.report(exception: exception, fatal: false))
    }

    public static func record(_ report: ErrorReport) {
        reporter.withLock { $0 }?.record(report)
    }

    /// Before `exit`: blocks up to `timeout` while the queued reports send. What is left sends on the next launch.
    public static func waitUntilSent(timeout: TimeInterval) {
        _ = reporter.withLock { $0 }?.waitUntilSent(timeout: timeout)
    }
}

extension Logger {
    /// Logs at `.error` and reports it. Use it in place of `error(_:)`.
    public func reportError(_ message: ReportMessage, tags: [ErrorReport.Tag] = [], fileID: StaticString = #fileID,
                            function: StaticString = #function, line: Int = #line) {
        error("\(message.logged, privacy: .public)")
        let site = ErrorReport.Frame(fileID: fileID, function: function, line: line)
        ErrorReports.record(.log, .error, message, site: site, tags: tags)
    }

    /// Logs at `.fault` and reports it. Use it in place of `fault(_:)`.
    public func reportFault(_ message: ReportMessage, fileID: StaticString = #fileID,
                            function: StaticString = #function, line: Int = #line) {
        fault("\(message.logged, privacy: .public)")
        ErrorReports.record(.log, .fatal, message, site: .init(fileID: fileID, function: function, line: line))
    }
}

extension ErrorReport.Frame {
    /// `StaticString`, so a site is `#fileID` and `#function` or a literal, never a runtime string.
    public init(fileID: StaticString, function: StaticString, line: Int) {
        let file = fileID.description
        self.init(function: function.description, image: String(file.prefix { $0 != "/" }), file: file, line: line)
    }
}
