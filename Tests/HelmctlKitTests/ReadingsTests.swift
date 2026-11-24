import CoreGraphics
import Foundation
import HelmctlKit
import Testing

struct ReadingsTests {
    @Test func readsAnNDJSONLogLine() throws {
        let line = Data("""
            {"traceID":4130,"eventMessage":"launcher.ready launcher_ready_ms=212 hotkey=ctrl+opt+cmd+f19",\
            "eventType":"logEvent","source":null,"formatString":"%{public}s","activityIdentifier":0,\
            "subsystem":"com.aljan.helm","category":"perf","threadID":801,"senderImageOffset":1,\
            "bootUUID":"","processImagePath":"/tmp/helm-verify/x/Helm.app/Contents/MacOS/Helm",\
            "timestamp":"2026-11-17 10:00:00.000000+0400","senderImagePath":"","machTimestamp":1,\
            "messageType":"Default","processImageUUID":"","processID":4242,"senderProgramCounter":1,\
            "parentActivityIdentifier":0,"timezoneName":""}
            """.utf8)
        let entry = try #require(LogEntry(ndjson: line))
        #expect(entry.message == "launcher.ready launcher_ready_ms=212 hotkey=ctrl+opt+cmd+f19")
        #expect(entry.processID == 4242)
    }

    @Test(arguments: ["Filtering the log data using \"subsystem == ...\"", "{\"processID\":1}", "[]", ""])
    func skipsLinesThatAreNotLogEvents(_ line: String) {
        #expect(LogEntry(ndjson: Data(line.utf8)) == nil)
    }

    @Test func readsAMetricFromALogMessage() {
        #expect(metric("keystroke_render_ms", in: "keystroke_render_ms=3.21 query_length=4") == 3.21)
        #expect(metric("launcher_ready_ms", in: "launcher.ready launcher_ready_ms=212 hotkey=opt+space") == 212)
        #expect(metric("keystroke_render_ms", in: "panel.shown previous=com.apple.TextEdit") == nil)
        #expect(metric("render_ms", in: "keystroke_render_ms=3.21") == nil)
    }

    @Test func readsOneFileRowTimePerTypedTextAtRoot() {
        let typed = (1...4).map { "keystroke_render_ms=2.00 query_length=\($0)" }
        let messages = typed + ["root_files_ms=140.50 files=20"]
            // A slow fourth key let the search for the first three letters land first.
            + typed.prefix(3) + ["root_files_ms=180.00 files=200"] + typed.suffix(1) + ["root_files_ms=130.00 files=9"]
            // The third text's search landed no rows in time.
            + typed
            + typed + ["root_files_ms=152.25 files=0"]
        #expect(fileRowTimes(in: messages, textLength: 4) == [140.5, 130, 152.25])
        #expect(fileRowTimes(in: typed, textLength: 4).isEmpty)
    }

    @Test func readsOnlyTheWholeTextsFileRowTimeOnSearchFiles() {
        let messages = [
            "keystroke_render_ms=2.00 query_length=1", "file_results_ms=9.00 rows=200 query_length=1",
            "keystroke_render_ms=2.00 query_length=2", "file_results_ms=31.00 rows=24 query_length=2",
            // Esc lists the recent files again.
            "file_results_ms=40.00 rows=50 query_length=0",
            "keystroke_render_ms=2.00 query_length=1", "file_results_ms=8.00 rows=200 query_length=1",
            "keystroke_render_ms=2.00 query_length=2"
        ]
        #expect(fileRowTimes(in: messages, textLength: 2) == [31])
    }

    @Test func readsAWindowListEntry() throws {
        let info: [String: Any] = [
            kCGWindowNumber as String: NSNumber(value: Int32(311)),
            kCGWindowOwnerPID as String: NSNumber(value: Int32(4242)),
            kCGWindowLayer as String: NSNumber(value: Int32(8)),
            kCGWindowIsOnscreen as String: kCFBooleanTrue as Any,
            kCGWindowAlpha as String: NSNumber(value: Float(1)),
            kCGWindowBounds as String: CGRect(x: 425, y: 142, width: 750, height: 475).dictionaryRepresentation
        ]
        let window = try #require(WindowRecord(info))
        #expect(window.number == 311)
        #expect(window.ownerPID == 4242)
        #expect(window.layer == 8)
        #expect(window.isOnScreen)
        #expect(window.alpha == 1)
        #expect(window.frame == CGRect(x: 425, y: 142, width: 750, height: 475))
    }

    @Test func anOffScreenWindowHasNoOnScreenKey() throws {
        let info: [String: Any] = [
            kCGWindowNumber as String: NSNumber(value: Int32(311)),
            kCGWindowOwnerPID as String: NSNumber(value: Int32(4242)),
            kCGWindowLayer as String: NSNumber(value: Int32(8)),
            kCGWindowBounds as String: CGRect(x: 0, y: 0, width: 750, height: 475).dictionaryRepresentation
        ]
        #expect(try #require(WindowRecord(info)).isOnScreen == false)
    }

    @Test func rejectsAnEntryWithoutBounds() {
        #expect(WindowRecord([kCGWindowNumber as String: NSNumber(value: Int32(1))]) == nil)
    }

    private func place(_ window: CGRect, on screens: [CGRect]) throws -> [Double] {
        let placement = try #require(Placement(window: window, screens: screens))
        return [Double(placement.screen), placement.topGap, placement.centerOffsetX]
    }

    @Test func placesAWindowOnTheVMScreen() throws {
        let screens = [CGRect(x: 0, y: 0, width: 1600, height: 1000)]
        #expect(try place(CGRect(x: 425, y: 142, width: 750, height: 475), on: screens) == [0, 142, 0])
        #expect(try place(CGRect(x: 420, y: 150, width: 750, height: 475), on: screens) == [0, 150, -5])
    }

    @Test func placesWindowsOnThreeScreens() throws {
        let screens = [
            CGRect(x: 0, y: 0, width: 1512, height: 982),
            CGRect(x: -1920, y: 0, width: 1920, height: 1080),
            CGRect(x: 0, y: 982, width: 1920, height: 1080)
        ]
        #expect(try place(CGRect(x: 381, y: 137, width: 750, height: 475), on: screens) == [0, 137, 0])
        #expect(try place(CGRect(x: -1335, y: 65, width: 750, height: 475), on: screens) == [1, 163, 0])
        #expect(try place(CGRect(x: 585, y: -917, width: 750, height: 475), on: screens) == [2, 163, 0])
    }

    @Test func aWindowOffEveryScreenHasNoPlacement() {
        #expect(Placement(window: CGRect(x: 5000, y: 5000, width: 10, height: 10), screens: [.zero]) == nil)
        #expect(Placement(window: .zero, screens: []) == nil)
    }

    @Test(arguments: [
        ("a", "a", false), ("A", "a", true), ("Z", "z", true), ("7", "7", false), ("&", "7", true),
        (" ", "space", false), ("/", "/", false), ("?", "/", true), ("\"", "'", true), ("|", "\\", true),
        ("~", "`", true), ("é", "é", false), ("É", "É", false)
    ])
    func typesUppercaseAndShiftedSymbolsWithShift(_ character: String, key: String, shift: Bool) throws {
        let typed = typedKey(try #require(character.first))
        #expect(typed.key == key)
        #expect(typed.shift == shift)
    }

    @Test(arguments: ["É", "👨‍👩‍👧‍👦", "əğışçöü ƏĞİŞÇÖÜ", "a\tb", ""])
    func readsUTF8Arguments(_ text: String) {
        let argument = strdup(text)
        defer { free(argument) }
        #expect(utf8Arguments([argument]) == [text])
    }

    /// The lone first byte of É that a half-escaped `$'\xC3\211'` leaves behind.
    @Test func refusesAnArgumentThatIsNotUTF8() {
        var bytes: [CChar] = [CChar(bitPattern: 0xC3), 0x5C, 0]
        bytes.withUnsafeMutableBufferPointer { #expect(utf8Arguments([$0.baseAddress]) == nil) }
    }

    @Test func nearestRankPercentiles() {
        let samples = (1...50).map(Double.init).shuffled()
        #expect(percentile(0.5, of: samples) == 25)
        #expect(percentile(0.95, of: samples) == 48)
        #expect(percentile(1, of: samples) == 50)
        #expect(percentile(0.95, of: [7]) == 7)
        #expect(percentile(0.5, of: []) == nil)
    }

    @Test func readsALoneModifierPressAndRelease() throws {
        let press = try #require(ModifierStep("cmd:down"))
        #expect(press.keyCode == 0x37)
        #expect(press.flags == .maskCommand)
        #expect(press.isDown)
        let release = try #require(ModifierStep("cmd:up"))
        #expect(release.keyCode == 0x37)
        #expect(!release.isDown)
        #expect(ModifierStep("opt:down")?.flags == .maskAlternate)
    }

    @Test(arguments: ["cmd", "cmd+k", "cmd:repeat", "k:down", "cmd:down:up", ""])
    func refusesAnythingButALoneModifierStep(_ text: String) {
        #expect(ModifierStep(text) == nil)
    }
}
