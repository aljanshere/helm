import AppKit
import ErrorReports
import HelmCore

extension AppDelegate {
    /// Starts error reports in the data folder as soon as it is known, so a failed database migration is reported.
    func resolveDataDirectory(environment: [String: String], bundleIdentifier: String) throws -> URL {
        let directory = try DataDirectory.resolve(environment: environment, bundleIdentifier: bundleIdentifier)
        guard let dsn = ErrorReports.dsn(environment: environment) else { return directory }
        ErrorReports.start(dsn: dsn, directory: directory.appending(path: "error-reports"))
        triggerReport(environment["HELM_ERROR_REPORTS_TRIGGER"])
        return directory
    }

    /// A failure that repeats on every launch would otherwise never send while it lasts, so the report gets 2 s.
    func exitWithFault(_ message: ReportMessage, fileID: StaticString = #fileID, line: Int = #line) -> Never {
        appLog.reportFault(message, fileID: fileID, line: line)
        ErrorReports.waitUntilSent(timeout: 2)
        exit(1)
    }

    /// For live checks: forces one problem of the named kind after launch, so a build proves its reports arrive.
    private func triggerReport(_ kind: String?) {
        guard let kind else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            switch kind {
            case "crash": fatalError("forced crash for an error report check")
            // Longer than the watchdog's 2 s threshold plus one ping interval.
            case "hang": Thread.sleep(forTimeInterval: 5)
            case "exception":
                NSException(name: .genericException, reason: "forced exception for an error report check").raise()
            default: break
            }
        }
    }
}

/// Reports an exception AppKit catches on the main thread, which it would otherwise only log.
final class HelmApplication: NSApplication {
    override func reportException(_ exception: NSException) {
        ErrorReports.record(exception: exception)
        super.reportException(exception)
    }
}
