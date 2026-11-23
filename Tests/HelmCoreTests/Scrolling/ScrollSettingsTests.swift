import Foundation
import GRDB
import Testing
@testable import HelmCore

@MainActor
struct ScrollSettingsTests {
    @Test func aNewDataFolderHasMouseScrollingOffWithSmoothingReadyAndNoReverse() throws {
        let database = try DatabaseQueue()
        try Migrations.migrator.migrate(database)
        let settings = try SettingsStore(database).value(.mouseScrolling)
        #expect(!settings.isEnabled)
        #expect(settings.profile.smooth == .both)
        #expect(settings.profile.reverse == .none)
        #expect(settings.keys == ScrollKeys(speedUp: .opt, noSmoothing: .cmd, horizontal: .shift))
    }

    @Test func settingsRoundTripThroughANewStore() throws {
        let database = try DatabaseQueue()
        try Migrations.migrator.migrate(database)
        let saved = ScrollSettings(
            isEnabled: true,
            profile: ScrollProfile(reverse: AxisFlags(vertical: true, horizontal: false)),
            keys: ScrollKeys(speedUp: .ctrl, noSmoothing: nil, horizontal: .shift),
            apps: [AppScrollRule(bundleID: "com.example.game", profile: ScrollProfile(smooth: .none))]
        )
        try SettingsStore(database).set(saved, for: .mouseScrolling)
        #expect(try SettingsStore(database).value(.mouseScrolling) == saved)
    }

    @Test func aStoredTuningOutsideItsRangesIsClamped() throws {
        let json = #"{"duration":9,"speed":0,"step":500}"#
        let tuning = try JSONDecoder().decode(ScrollTuning.self, from: Data(json.utf8))
        #expect(tuning == ScrollTuning(step: 100, speed: 1, duration: 1))
    }

    @Test func toggleSmoothTurnsBothAxesOffThenOnAndTurnsScrollingOn() {
        let off = ScrollToggle.smooth.toggled(ScrollSettings(isEnabled: true))
        #expect(off.profile.smooth == .none)
        #expect(ScrollToggle.smooth.message(off) == "Smooth Scrolling Off")
        let unsmoothed = ScrollSettings(isEnabled: false, profile: ScrollProfile(smooth: .none))
        let turnedOn = ScrollToggle.smooth.toggled(unsmoothed)
        #expect(turnedOn.isEnabled)
        #expect(turnedOn.profile.smooth == .both)
        #expect(ScrollToggle.smooth.message(turnedOn) == "Smooth Scrolling On")
    }

    @Test func toggleReverseWhileScrollingIsOffTurnsItOn() {
        let turnedOn = ScrollToggle.reverse.toggled(ScrollSettings(isEnabled: false))
        #expect(turnedOn.isEnabled)
        #expect(turnedOn.profile.reverse == .both)
        #expect(ScrollToggle.reverse.message(turnedOn) == "Reverse Scrolling On")
    }

    @Test func eachToggleCommandResolvesToItself() {
        for toggle in ScrollToggle.allCases { #expect(ScrollToggle(toggle.id) == toggle) }
        #expect(ScrollToggle.table.map(\.title) == ["Toggle Smooth Scrolling", "Toggle Reverse Scrolling"])
    }
}
