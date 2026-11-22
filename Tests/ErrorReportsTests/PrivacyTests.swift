@testable import ErrorReports
import Foundation
import Testing

struct ScrubberTests {
    @Test(arguments: [
        ("open /Users/aljan/Documents/Taxes 2026.pdf\nnext", "open ~/…\nnext"),
        ("read ~/Notes/diary.md: denied", "read ~/…: denied"),
        ("fetch https://example.com/search?q=my+secret failed", "fetch <url> failed"),
        ("file:///Users/aljan/x.txt", "<url>"),
        ("The file “diary.md” couldn’t be opened.", "The file “…” couldn’t be opened."),
        (#"no such column "my private words""#, #"no such column "…""#),
        ("mail aljan@example.com bounced", "mail <email> bounced"),
        ("connect 192.168.1.20 refused", "connect <ip> refused"),
        ("connect fe80::1:2:3:4 refused", "connect <ip> refused"),
        ("temp /var/folders/ab/cd/T/x gone", "temp <temp> gone"),
        ("disk /Volumes/Backup/aljan/x gone", "disk /Volumes/… gone")
    ])
    func scrubsEachPrivateClass(input: String, expected: String) {
        #expect(Scrubber.scrub(input, names: []) == expected)
    }

    @Test func scrubsTheUserAndDeviceNamesAsWholeWords() {
        let names = ["Aljan's MacBook Pro", "aljan"]
        let scrubbed = Scrubber.scrub("Aljan's MacBook Pro failed, aljanshere stays", names: names)
        #expect(scrubbed == "<name> failed, aljanshere stays")
    }

    @Test func capsTheLength() {
        #expect(Scrubber.scrub(String(repeating: "a", count: 5000), names: []).count == Scrubber.maxLength + 1)
    }
}

struct ReportMessageTests {
    private enum SnippetError: Error {
        case notFound(String)
    }

    private struct Unreadable: Error {}

    @Test func reportedKeepsLiteralsNumbersAndErrorTypesAndDropsEveryString() {
        let chat = "my secret prompt"
        let error = SnippetError.notFound("typed by the user")
        let message: ReportMessage = """
            ai.failed text=\(chat, privacy: .public) other=\(chat) pid=\(Int32(42)) took=\(1.5) \
            \(error, privacy: .public)
            """
        #expect(message.reported.contains("ai.failed text=<redacted> other=<redacted> pid=42 took=1.5"))
        #expect(!message.reported.contains("secret"))
        #expect(!message.reported.contains("typed"))
        #expect(message.errors == [ReportedError(type: "ErrorReportsTests.ReportMessageTests.SnippetError",
                                                 value: "notFound")])
    }

    private enum Parser: String, CaseIterable {
        case claudeCode = "claude-code"
    }

    @Test func aCodeIsSentAndAStringThatLooksLikeOneIsNot() {
        let message: ReportMessage = "parser=\(code: Parser.claudeCode) text=\("claude-code", privacy: .public)"
        #expect(message.reported == "parser=claude-code text=<redacted>")
        #expect(message.logged == "parser=claude-code text=claude-code")
    }

    @Test func loggedHidesPrivateValuesAndShownKeepsThem() {
        let text = "hello"
        let message: ReportMessage = "a=\(text, privacy: .public) b=\(text) e=\(Unreadable())"
        #expect(message.logged == "a=hello b=<private> e=<private>")
        #expect(message.shown == "a=hello b=hello e=Unreadable()")
    }

    @Test func anNSErrorKeepsDomainAndCodeAndLosesItsPath() {
        let error = CocoaError(.fileReadNoSuchFile, userInfo: [NSFilePathErrorKey: "/Users/aljan/secret.md"])
        let reported = ReportedError(error)
        #expect(reported.type == "NSCocoaErrorDomain 260")
        #expect(!reported.value.contains("secret"))
        #expect(!reported.value.contains("aljan"))
    }

    @Test(arguments: [
        ("Canary7731 /Users/admin/Canary Dir", "<redacted>"),
        ("notes.txt", "<redacted>"),
        ("aljan@example.com", "<redacted>"),
        (NSCocoaErrorDomain, NSCocoaErrorDomain),
        (NSOSStatusErrorDomain, NSOSStatusErrorDomain),
        ("kCFErrorDomainCFNetwork", "kCFErrorDomainCFNetwork"),
        ("GRDB.DatabaseError", "GRDB.DatabaseError"),
        ("com.apple.coreaudio.avfaudio", "com.apple.coreaudio.avfaudio")
    ])
    func anErrorDomainIsSentOnlyWhenItHasAConstantShape(domain: String, sent: String) {
        let underlying = NSError(domain: domain, code: 2)
        let reported = ReportedError(NSError(domain: domain, code: 1, userInfo: [NSUnderlyingErrorKey: underlying]))
        #expect(reported.type == "\(sent) 1")
        #expect(reported.value == "underlying \(sent) 2")
    }

    private struct HotkeyFailure: ReportableError {
        let call: String
        let status: Int32
        var reportedCause: ReportMessage { "\(call) OSStatus \(status)" }
    }

    @Test func aReportableErrorSendsItsCauseAndNoString() {
        let reported = ReportedError(HotkeyFailure(call: "Canary7731", status: -9878))
        #expect(reported.type == "ErrorReportsTests.ReportMessageTests.HotkeyFailure")
        #expect(reported.value == "<redacted> OSStatus -9878")
    }

    @Test func aDecodingErrorNamesItsKeysButNoValues() throws {
        struct Line: Decodable { let type: String }
        let error = try #require(throws: DecodingError.self) {
            try JSONDecoder().decode(Line.self, from: Data(#"{"text":"private words"}"#.utf8))
        }
        #expect(ReportedError(error).value == "keyNotFound type")
    }
}

struct EventBuilderTests {
    private let app = AppInfo(version: "0.1.0", build: "1", commit: "abc1234", osVersion: "26.1.0",
                              environment: "verify", executable: "Helm")

    private func json(_ report: ErrorReport) throws -> [String: Any] {
        let data = EventBuilder.event(report, app: app, id: UUID(), date: Date(timeIntervalSince1970: 1))
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test func aLogEventCarriesItsCauseLocationReleaseAndOS() throws {
        let message: ReportMessage = "clipboard.change failed: \(ReportedErrorStub(), privacy: .public)"
        let report = ErrorReport(
            kind: .log, level: .error, message: message.reported, errors: message.errors,
            frames: [.init(fileID: "Helm/ClipboardCommands.swift", function: "change()", line: 95)],
            tags: ["failure_code": "overloaded_error"]
        )
        let event = try json(report)
        #expect(event["release"] as? String == "helm@0.1.0+abc1234")
        #expect((event["sdk"] as? [String: Any])?["name"] as? String == "helm.error-reports")
        #expect(event["level"] as? String == "error")
        let tags = try #require(event["tags"] as? [String: String])
        #expect(tags == ["failure_code": "overloaded_error", "kind": "log", "commit": "abc1234"])
        #expect((event["contexts"] as? [String: [String: String]])?["os"]?["version"] == "26.1.0")
        let values = try #require((event["exception"] as? [String: Any])?["values"] as? [[String: Any]])
        let main = try #require(values.last)
        #expect(main["type"] as? String == "ErrorReportsTests.ReportedErrorStub")
        #expect(main["value"] as? String == "clipboard.change failed: <ErrorReportsTests.ReportedErrorStub>")
        let frame = try #require(((main["stacktrace"] as? [String: Any])?["frames"] as? [[String: Any]])?.first)
        #expect(frame["filename"] as? String == "Helm/ClipboardCommands.swift")
        #expect(frame["lineno"] as? Int == 95)
        #expect(event["fingerprint"] as? [String] == ["log", "Helm/ClipboardCommands.swift:95"])
    }

    @Test func noEventHoldsAUserIPOrDeviceField() throws {
        let event = try json(ErrorReport(kind: .hang, level: .error, message: "hang", frames: []))
        for key in ["user", "server_name", "request", "breadcrumbs"] {
            #expect(event[key] == nil)
        }
        let contexts = try #require(event["contexts"] as? [String: Any])
        #expect(contexts["device"] == nil)
    }

    @Test func anEventFromPrivateValuesHoldsNoneOfThem() throws {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let error = CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: "\(home)/Notes/diary.md"])
        let message: ReportMessage = """
            save failed chat=\("my secret prompt", privacy: .public) user=\(NSUserName()) \(error, privacy: .public)
            """
        let report = ErrorReport(kind: .log, level: .error, message: message.reported, errors: message.errors,
                                 frames: [.init(fileID: "Helm/A.swift", function: "f", line: 1)])
        let data = EventBuilder.event(report, app: app, id: UUID(), date: Date())
        let text = try #require(String(bytes: data, encoding: .utf8))
        for secret in ["my secret prompt", NSUserName(), home, "diary"] {
            #expect(!text.contains(secret))
        }
    }

    @Test func anEnvelopeIsAHeaderAnItemHeaderAndTheEvent() throws {
        let dsn = try #require(DSN("https://key@example.com/7"))
        #expect(dsn.envelopeURL.absoluteString == "https://example.com/api/7/envelope/")
        let event = Data(#"{"a":1}"#.utf8)
        let envelope = EventBuilder.envelope(event: event, id: UUID(), dsn: dsn, sentAt: Date())
        let lines = try #require(String(bytes: envelope, encoding: .utf8)).split(separator: "\n")
        #expect(lines.count == 3)
        #expect(lines[1].contains(#""length":7"#))
        #expect(lines[2] == #"{"a":1}"#)
    }
}

struct ReportedErrorStub: Error {}
