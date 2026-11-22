@testable import ErrorReports
import Foundation
import Testing

/// Feeds user text through every way a report is built and checks the serialized event. The probes are the ones the
/// PR 72 verifier used, each holding the canary.
struct CanaryTests {
    static let canary = "Canary7731"
    static let probes = [
        "Canary7731",
        "Canary7731 secret prompt",
        "Canary7731%20secret%20prompt",
        #"execution error: Finder got an error: Can’t get folder \"Canary7731 secret prompt\" of disk. (-1728)"#,
        "open /tmp/Canary7731 secret.txt failed",
        "file Canary7731_notes.txt missing",
        "Çanary 🚀 Canary7731 ünïcode ✓ 名前",
        "/private/tmp/Canary7731/x",
        "/Applications/Secret Canary7731.app",
        "NSError userInfo={NSFilePath=/Users/aljan/Desktop/Canary7731.txt, NSUnderlyingError=0x1}",
        "host Canary7731-mac.local refused",
        "fe80::1%en0 and 192.168.1.2 Canary7731"
    ]

    private struct DescribedStruct: Error, CustomStringConvertible {
        let description: String
    }

    private struct Localized: LocalizedError {
        let errorDescription: String?
    }

    private struct Custom: CustomNSError {
        let text: String
        static let errorDomain = "Test.Custom"
        var errorCode: Int { 1 }
        var errorUserInfo: [String: Any] { [NSLocalizedDescriptionKey: text] }
    }

    private enum WithPayload: Error {
        case failed(String)
    }

    private enum Described: Error, CustomStringConvertible {
        case failed
        var description: String { CanaryTests.probes[1] }
    }

    private let app = AppInfo(version: "0.1.0", build: "1", commit: "abc1234", osVersion: "26.1.0",
                              environment: "verify", executable: "Helm")

    private func event(_ report: ErrorReport) -> String {
        String(bytes: EventBuilder.event(report, app: app, id: UUID(), date: Date()), encoding: .utf8) ?? ""
    }

    private func event(_ message: ReportMessage) -> String {
        event(ErrorReport(kind: .log, level: .error, message: message.reported, errors: message.errors,
                          frames: [.init(fileID: "Helm/A.swift", function: "f()", line: 1)]))
    }

    private func errors(_ probe: String) throws -> [any Error] {
        let decoding = try #require(throws: DecodingError.self) {
            try JSONDecoder().decode([String: Int].self, from: Data(#"{"\#(Self.canary)": "x"}"#.utf8))
        }
        return [
            DescribedStruct(description: probe),
            Localized(errorDescription: probe),
            Custom(text: probe),
            WithPayload.failed(probe),
            Described.failed,
            NSError(domain: "Test", code: 7, userInfo: [
                NSLocalizedDescriptionKey: probe, NSFilePathErrorKey: "/Users/aljan/\(probe)",
                NSUnderlyingErrorKey: NSError(domain: "Inner", code: 2, userInfo: [NSLocalizedDescriptionKey: probe])
            ]),
            CocoaError(.fileReadNoSuchFile, userInfo: [NSFilePathErrorKey: "/tmp/\(probe)"]),
            URLError(.timedOut, userInfo: [NSURLErrorFailingURLStringErrorKey: "https://x.test/?q=\(probe)"]),
            decoding
        ]
    }

    private func expectClean(_ text: String, _ path: String, _ probe: String) {
        for secret in [Self.canary, "/Users/", "192.168", NSUserName()] {
            #expect(!text.contains(secret), "\(path) leaked \(secret) from \(probe)")
        }
    }

    @Test(arguments: probes)
    func noReportPathSendsTheCanary(probe: String) throws {
        expectClean(event("a=\(probe) b=\(probe, privacy: .public) c=\(probe, privacy: .private)"), "string", probe)
        for error in try errors(probe) {
            expectClean(event("x.failed: \(error, privacy: .public)"), "\(type(of: error))", probe)
            expectClean(event("x.failed: \(error)"), "\(type(of: error)) private", probe)
        }
        let exception = NSException(name: .invalidArgumentException, reason: "-[NSTextStorage replace]: \(probe)",
                                    userInfo: ["path": "/Users/aljan/\(probe)"])
        expectClean(event(CrashLog.report(exception: exception, fatal: false)), "exception", probe)
        // A tag or a `reported` value keeps a code identifier, such as a screen or parser name, so only free text
        // must go.
        guard probe != Self.canary else { return }
        expectClean(event("parser=\(probe, privacy: .reported)"), "reported", probe)
        let crash = "release=helm@0.1.0+abc1234\nscreen=\(probe)\nsignal=11\n"
        expectClean(event(CrashLog.report(from: crash)), "crash file", probe)
        let tagged = ErrorReport(kind: .hang, level: .error, message: "hang", frames: [], tags: ["screen": probe])
        expectClean(event(tagged), "tag", probe)
    }
}

struct ReportedCodeTests {
    private enum Cause: String, CaseIterable {
        case processExit = "process_exit"
    }

    private struct Unreadable: Error {}

    @Test func aCodeFromAFixedSetIsSent() {
        let message: ReportMessage = "cause=\(code: Cause.processExit) text=\("hi you", privacy: .public)"
        #expect(message.reported == "cause=process_exit text=<redacted>")
        #expect(message.logged == "cause=process_exit text=hi you")
    }

    @Test func aStructErrorKeepsOnlyItsType() {
        #expect(ReportedError(Unreadable()) == ReportedError(type: "ErrorReportsTests.ReportedCodeTests.Unreadable",
                                                            value: "<redacted>"))
    }

    @Test func anNSErrorKeepsItsUnderlyingDomainAndCode() {
        let underlying = NSError(domain: NSPOSIXErrorDomain, code: 2)
        let error = CocoaError(.fileReadNoSuchFile, userInfo: [NSUnderlyingErrorKey: underlying])
        #expect(ReportedError(error) == ReportedError(type: "NSCocoaErrorDomain 260",
                                                      value: "underlying NSPOSIXErrorDomain 2"))
    }

    private struct Custom: CustomNSError {
        static let errorDomain = "GRDB.DatabaseError"
        var errorCode: Int { 1 }
    }

    @Test func aCustomNSErrorKeepsItsDomainAndCode() {
        #expect(ReportedError(Custom()).type == "GRDB.DatabaseError 1")
    }
}
