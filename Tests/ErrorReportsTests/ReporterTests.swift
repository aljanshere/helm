@testable import ErrorReports
import Foundation
import Synchronization
import Testing

/// The fake `send` answers with a fixed status and never touches the network.
private final class FakeServer: Sendable {
    let status: Int?
    /// When set, the answer comes this late from another thread, as a real network answers.
    let delay: TimeInterval?
    let requests = Mutex<[URLRequest]>([])

    init(status: Int?, delay: TimeInterval? = nil) {
        self.status = status
        self.delay = delay
    }

    func send(_ request: URLRequest, _ done: @escaping @Sendable (Int?) -> Void) {
        requests.withLock { $0.append(request) }
        guard let delay else { return done(status) }
        let status = status
        DispatchQueue.global().asyncAfter(deadline: .now() + delay) { done(status) }
    }
}

struct ReporterTests {
    private let directory = FileManager.default.temporaryDirectory.appending(path: "error-reports-\(UUID())")
    private let app = AppInfo(version: "0.1.0", build: "1", commit: "abc1234", osVersion: "26.1.0",
                              environment: "verify", executable: "Helm")

    private func report(line: Int = 1) -> ErrorReport {
        ErrorReport(kind: .log, level: .fatal, message: "x", frames: [.init(fileID: "Helm/A.swift", function: "f",
                                                                             line: line)])
    }

    private func queued() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []).filter { $0.hasSuffix(".json") }
    }

    private func reporter(_ server: FakeServer) throws -> Reporter {
        Reporter(dsn: try #require(DSN("https://key@example.com/7")), directory: directory, app: app,
                 send: server.send)
    }

    @Test func aSentEventLeavesTheQueueWithItsAuthHeader() throws {
        let server = FakeServer(status: 200)
        let reporter = try reporter(server)
        reporter.record(report())
        reporter.drain()
        #expect(queued().isEmpty)
        let request = try #require(server.requests.withLock { $0.first })
        #expect(request.url?.absoluteString == "https://example.com/api/7/envelope/")
        #expect(request.value(forHTTPHeaderField: "X-Sentry-Auth")?.contains("sentry_key=key") == true)
    }

    @Test func anOfflineEventStaysQueuedAndTheQueueIsCapped() throws {
        let reporter = try reporter(FakeServer(status: nil))
        for line in 1...(Reporter.maxQueued + 5) {
            reporter.record(report(line: line))
        }
        #expect(queued().count == Reporter.maxQueued)
    }

    @Test func aRejectedEventIsDropped() throws {
        let reporter = try reporter(FakeServer(status: 413))
        reporter.record(report())
        reporter.drain()
        #expect(queued().isEmpty)
    }

    @Test func offlineEventsWaitForOneSharedRetry() throws {
        let server = FakeServer(status: nil)
        let reporter = try reporter(server)
        for line in 1...8 {
            reporter.record(report(line: line))
            reporter.drain()
        }
        #expect(server.requests.withLock { $0.count } == 1)
        #expect(queued().count == 8)
    }

    @Test func aCrashFileThatIsNotTextIsStillSentAndRemoved() throws {
        let server = FakeServer(status: 200)
        let reporter = try reporter(server)
        let file = directory.appending(path: CrashHandler.signalFile)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try (Data("release=helm@0.1.0+abc1234\nsignal=11\n".utf8) + [0xFF, 0xFE]).write(to: file)
        reporter.sendPendingCrash()
        reporter.drain()
        #expect(!FileManager.default.fileExists(atPath: file.path))
        #expect(server.requests.withLock { $0.count } == 1)
    }

    @Test func aCallSiteInALoopStopsAfterItsLimit() throws {
        let server = FakeServer(status: 200)
        let reporter = try reporter(server)
        for _ in 1...(Reporter.maxPerSite + 5) {
            reporter.record(report())
        }
        #expect(server.requests.withLock { $0.count } == Reporter.maxPerSite)
    }

    @Test func theWaitBeforeExitReturnsOnceEveryQueuedEventIsSent() throws {
        let server = FakeServer(status: 200, delay: 0.3)
        let reporter = try reporter(server)
        reporter.record(report(line: 1))
        reporter.record(report(line: 2))
        #expect(reporter.waitUntilSent(timeout: 2))
        #expect(queued().isEmpty)
        #expect(server.requests.withLock { $0.count } == 2)
    }

    @Test func theWaitBeforeExitGivesUpAtItsTimeout() throws {
        let reporter = try reporter(FakeServer(status: 200, delay: 30))
        reporter.record(report())
        let start = Date()
        #expect(!reporter.waitUntilSent(timeout: 0.2))
        #expect(Date().timeIntervalSince(start) < 1)
        #expect(queued().count == 1)
    }
}

struct DSNChoiceTests {
    private func bundle(_ identifier: String) throws -> Bundle {
        let url = FileManager.default.temporaryDirectory.appending(path: "dsn-\(UUID()).app")
        try FileManager.default.createDirectory(at: url.appending(path: "Contents"), withIntermediateDirectories: true)
        let info = ["CFBundleIdentifier": identifier, "HelmErrorReportsDSN": "https://built@example.com/4"]
        try (info as NSDictionary).write(to: url.appending(path: "Contents/Info.plist"))
        return try #require(Bundle(url: url))
    }

    @Test func aReleaseBuildUsesItsBuiltDSN() throws {
        #expect(ErrorReports.dsn(environment: [:], bundle: try bundle("com.aljan.helm"))?.key == "built")
    }

    @Test func aTestBuildReportsNothingUnlessTheEnvironmentNamesADSN() throws {
        let verify = try bundle("com.aljan.helm.verify-noperm")
        #expect(ErrorReports.dsn(environment: [:], bundle: verify) == nil)
        let named = ["HELM_ERROR_REPORTS_DSN": "https://given@example.com/4"]
        #expect(ErrorReports.dsn(environment: named, bundle: verify)?.key == "given")
        #expect(ErrorReports.dsn(environment: ["HELM_ERROR_REPORTS_DSN": ""], bundle: try bundle("com.aljan.helm"))
            == nil)
    }
}

struct CrashLogTests {
    @Test func aSignalFileBecomesACrashWithItsReleaseContextAndFrames() {
        let text = """
            release=helm@0.1.0+abc1234
            screen=clipboard-history
            signal=05
            0   Helm                                0x0000000102a3b4c8 $s12ErrorReports12CrashHandlerO6handleyyFZ + 40
            1   libsystem_platform.dylib            0x000000018a1b2c3d _sigtramp + 56
            2   Helm                                0x0000000102a3b500 $s4Helm3fooyyF + 12
            3   AppKit                              0x000000018b000000 -[NSApplication run] + 400
            """
        let report = CrashLog.report(from: text)
        #expect(report.kind == .crash)
        #expect(report.release == "helm@0.1.0+abc1234")
        #expect(report.errors.first?.type == "SIGTRAP")
        #expect(report.tags.isEmpty)
        #expect(report.frames.map(\.function) == ["Helm.foo() -> ()", "-[NSApplication run]"])
        #expect(report.frames.first?.address == 0x0000000102a3b500)
    }
}

/// Serialized, because each main-thread test blocks the main thread while the other pings it.
@Suite(.serialized) struct HangWatchdogTests {
    /// Blocks the main thread with `body` and pings it once while `body` runs.
    private func pingWhileMainRuns(_ body: @escaping @Sendable () -> Void) -> Bool {
        let started = DispatchSemaphore(value: 0)
        let done = DispatchSemaphore(value: 0)
        DispatchQueue.main.async {
            started.signal()
            body()
            done.signal()
        }
        started.wait()
        defer { done.wait() }
        return HangWatchdog.missedPing(threshold: 0.3)
    }

    @Test func aBlockedMainThreadMissesThePing() {
        #expect(pingWhileMainRuns { Thread.sleep(forTimeInterval: 1) })
    }

    @Test func theWaitForReportsBeforeExitIsNotAHang() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "error-reports-\(UUID())")
        let reporter = Reporter(dsn: try #require(DSN("https://key@example.com/7")), directory: directory,
                                app: .current(), send: FakeServer(status: 200, delay: 1).send)
        reporter.record(ErrorReport(kind: .log, level: .fatal, message: "x",
                                    frames: [.init(fileID: "Helm/A.swift", function: "f", line: 1)]))
        // The fake server answers after 1 s, so the wait blocks the main thread past the 0.3 s ping.
        let sent = Mutex(false)
        let missed = pingWhileMainRuns { sent.withLock { $0 = reporter.waitUntilSent(timeout: 2) } }
        let wasSent = sent.withLock { $0 }
        #expect(wasSent)
        #expect(!missed)
    }

    /// Two rounds in one test, because a wait that never closes leaves the count odd after one of any two waits in a
    /// row, whatever ran before.
    @Test func aHangRightAfterTheWaitForReportsIsCaught() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "error-reports-\(UUID())")
        let reporter = Reporter(dsn: try #require(DSN("https://key@example.com/7")), directory: directory,
                                app: .current(), send: FakeServer(status: 200).send)
        for line in 1...2 {
            reporter.record(ErrorReport(kind: .log, level: .fatal, message: "x",
                                        frames: [.init(fileID: "Helm/A.swift", function: "f", line: line)]))
            let sent = Mutex(false)
            let waited = DispatchSemaphore(value: 0)
            let judged = DispatchSemaphore(value: 0)
            // The main thread stays blocked until the ping is judged, so a slow machine cannot answer it in time.
            DispatchQueue.main.async {
                sent.withLock { $0 = reporter.waitUntilSent(timeout: 30) }
                waited.signal()
                judged.wait()
            }
            waited.wait()
            let missed = HangWatchdog.missedPing(threshold: 0.3)
            judged.signal()
            let wasSent = sent.withLock { $0 }
            #expect(wasSent, "round \(line)")
            #expect(missed, "round \(line)")
        }
    }

    @Test func aBlockedThreadsStackShowsWhereItWaits() {
        let blocked = DispatchSemaphore(value: 0)
        let port = Mutex<thread_t>(0)
        let started = DispatchSemaphore(value: 0)
        let thread = Thread {
            port.withLock { $0 = pthread_mach_thread_np(pthread_self()) }
            started.signal()
            blocked.wait()
        }
        thread.start()
        started.wait()
        usleep(50_000)
        let frames = MainThreadStack.capture(port.withLock { $0 }).map(Symbols.frame)
        blocked.signal()
        #expect(frames.contains { $0.function.contains("semaphore") || $0.function.contains("wait") })
    }
}
