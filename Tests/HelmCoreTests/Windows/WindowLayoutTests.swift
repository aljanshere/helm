import CoreGraphics
import Foundation
import GRDB
import Testing
@testable import HelmCore

@MainActor
struct WindowLayoutTests {
    private let builtIn = DisplayRef(uuid: "37D8832A-2D66-02CA-B9F7-8F30A301B230", name: "Built-in Retina Display")
    private let dell = DisplayRef(uuid: "9C1A1E3B-0000-0000-0000-DE11DE11DE11", name: "DELL U2720Q")

    private func entry(_ region: WindowCommand, on display: DisplayRef, app: String = "com.apple.TextEdit")
        -> WindowLayout.Entry {
        WindowLayout.Entry(bundleID: app, appName: "TextEdit", region: region, display: display)
    }

    @Test func anEntryFindsItsDisplayByUUIDAfterTheDisplaysAreReordered() {
        let left = entry(.leftHalf, on: dell)
        let before = [
            Display(ref: builtIn, visibleFrame: CGRect(x: 0, y: 0, width: 1512, height: 944)),
            Display(ref: dell, visibleFrame: CGRect(x: 1512, y: 0, width: 2560, height: 1415))
        ]
        #expect(left.frame(among: before) == CGRect(x: 1512, y: 0, width: 1280, height: 1415))
        let rearranged = [
            Display(ref: dell, visibleFrame: CGRect(x: 0, y: 0, width: 2560, height: 1415)),
            Display(ref: builtIn, visibleFrame: CGRect(x: -1512, y: 0, width: 1512, height: 944))
        ]
        #expect(left.frame(among: rearranged) == CGRect(x: 0, y: 0, width: 1280, height: 1415))
    }

    @Test func anEntryOnADisplayThatIsNotConnectedHasNoFrame() {
        let only = [Display(ref: builtIn, visibleFrame: CGRect(x: 0, y: 0, width: 1512, height: 944))]
        #expect(entry(.maximize, on: dell).frame(among: only) == nil)
    }

    @Test func anEntryLandsOnTheFrameItsCommandGivesOnThatDisplay() {
        let below = CGRect(x: -400, y: -1080, width: 1920, height: 1055)
        let displays = [
            Display(ref: builtIn, visibleFrame: CGRect(x: 0, y: 0, width: 1512, height: 944)),
            Display(ref: dell, visibleFrame: below)
        ]
        for region in WindowLayout.regions {
            let window = CGRect(x: 0, y: -900, width: 600, height: 400)
            #expect(entry(region, on: dell).frame(among: displays) == region.frame(window: window, screens: [below]))
        }
    }

    @Test func regionsAreTheTilingCommandsAndMaximize() {
        #expect(WindowLayout.regions.contains(.bottomRightSixth))
        #expect(WindowLayout.regions.contains(.maximize))
        #expect(!WindowLayout.regions.contains(.restore))
        #expect(!WindowLayout.regions.contains(.nextDisplay))
        #expect(!WindowLayout.regions.contains(.center))
    }

    @Test func anEntryRoundTripsThroughJSONAndRefusesARegionThatIsNoTile() throws {
        let saved = entry(.topLeftQuarter, on: builtIn)
        #expect(try JSONDecoder().decode(WindowLayout.Entry.self, from: JSONEncoder().encode(saved)) == saved)
        var restore = saved
        restore.region = .restore
        let json = try JSONEncoder().encode(restore)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(WindowLayout.Entry.self, from: json) }
    }

    @Test func layoutsPersistThroughANewRepository() throws {
        let database = try DatabaseQueue()
        try Migrations.migrator.migrate(database)
        let repository = try WindowLayoutsRepository(database)
        let notes = entry(.rightHalf, on: dell, app: "com.apple.Notes")
        var coding = try repository.insert(
            name: "Coding", entries: [entry(.leftHalf, on: builtIn), notes], at: Date(timeIntervalSince1970: 1)
        )
        let reading = try repository.insert(
            name: "Reading", entries: [entry(.maximize, on: builtIn)], at: Date(timeIntervalSince1970: 2)
        )
        #expect(try WindowLayoutsRepository(database).all == [coding, reading])
        coding.name = "Code"
        coding.entries.removeLast()
        try repository.update(coding)
        try repository.delete(reading.id)
        #expect(try WindowLayoutsRepository(database).all == [coding])
    }

    @Test func aRowThatNoLongerDecodesIsLeftOutInsteadOfFailingTheLaunch() throws {
        let database = try DatabaseQueue()
        try Migrations.migrator.migrate(database)
        let kept = try WindowLayoutsRepository(database).insert(
            name: "Kept", entries: [entry(.leftHalf, on: builtIn)], at: Date(timeIntervalSince1970: 1)
        )
        try database.write { db in
            try db.execute(
                sql: "INSERT INTO window_layouts VALUES ('bad', 'Bad', CAST('[{\"region\":\"gone\"}]' AS BLOB), ?, ?)",
                arguments: [Date(), Date()]
            )
        }
        #expect(try WindowLayoutsRepository(database).all == [kept])
    }

    @Test func theSummaryNamesTheFirstProblemAndCountsTheRest() {
        #expect(LayoutProblem.summary([]) == "Layout Applied")
        #expect(LayoutProblem.summary([.appNotInstalled("Pages")]) == "Pages Is Not Installed")
        #expect(
            LayoutProblem.summary([.displayNotConnected("DELL U2720Q"), .noWindow("Notes"), .noWindow("Mail")])
                == "DELL U2720Q Is Not Connected (+2 More)"
        )
    }

    @Test func saveCurrentLayoutTakesEachAppsFrontWindowAndTheNearestRegionOnItsDisplay() {
        let displays = [
            Display(ref: builtIn, visibleFrame: CGRect(x: 0, y: 0, width: 1512, height: 944)),
            Display(ref: dell, visibleFrame: CGRect(x: 1512, y: 0, width: 2560, height: 1415))
        ]
        let shown = { (app: String, frame: CGRect) in
            WindowLayout.ShownWindow(bundleID: app, appName: app, frame: frame)
        }
        let entries = WindowLayout.entries(capturing: [
            shown("com.apple.TextEdit", CGRect(x: 2, y: 0, width: 750, height: 940)),
            shown("com.apple.Safari", CGRect(x: 1512, y: 0, width: 2560, height: 1415)),
            shown("com.apple.TextEdit", CGRect(x: 800, y: 0, width: 700, height: 944)),
            shown("com.apple.Notes", CGRect(x: 1600, y: 20, width: 300, height: 200))
        ], displays: displays)
        #expect(entries.map(\.bundleID) == ["com.apple.TextEdit", "com.apple.Safari", "com.apple.Notes"])
        #expect(entries.map(\.region) == [.leftHalf, .maximize, .bottomLeftSixth])
        #expect(entries.map(\.display) == [builtIn, dell, dell])
    }

    @Test func saveCurrentLayoutKeepsAtMostTheEditorsRows() {
        let displays = [Display(ref: builtIn, visibleFrame: CGRect(x: 0, y: 0, width: 1512, height: 944))]
        let frame = CGRect(x: 0, y: 0, width: 9, height: 9)
        let windows = (0..<8).map { WindowLayout.ShownWindow(bundleID: "app\($0)", appName: "App", frame: frame) }
        #expect(WindowLayout.entries(capturing: windows, displays: displays).count == WindowLayout.maxEntries)
    }
}
