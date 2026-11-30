import Foundation
import Testing
@testable import NotesCore

@MainActor
struct SettingsTests {
    let repo: NotesRepository

    init() throws {
        repo = NotesRepository(db: try NotesCore.Database.inMemory())
    }

    @Test func defaultsThenRoundTripsThroughTheTable() throws {
        let settings = try Settings(repository: repo)
        #expect(settings.zoom == 1)
        #expect(settings.escapeBehavior == .closesWindow)
        #expect(try repo.settingsGet(key: "escapeBehavior") == nil)
        #expect(settings.windowOrigin == nil)

        settings.zoom = 1.1
        settings.escapeBehavior = .losesFocus
        settings.windowOrigin = CGPoint(x: 12, y: 800)
        #expect(try repo.settingsGet(key: "zoom") == "1.1")
        #expect(try repo.settingsGet(key: "escapeBehavior") == "losesFocus")
        #expect(try repo.settingsGet(key: "showMenuBarToggle") == nil)

        let reloaded = try Settings(repository: repo)
        #expect(reloaded.zoom == 1.1)
        #expect(reloaded.escapeBehavior == .losesFocus)
        #expect(try repo.settingsGet(key: "window.x") == "12.0")
        #expect(reloaded.windowOrigin == CGPoint(x: 12, y: 800))
    }

    @Test func remembersTheWindowSize() throws {
        #expect(try Settings(repository: repo).windowSize == nil)
        try Settings(repository: repo).windowSize = CGSize(width: 460, height: 580)
        #expect(try Settings(repository: repo).windowSize == CGSize(width: 460, height: 580))
    }

    @Test func clampsZoomAndIgnoresUnknownValues() throws {
        try repo.settingsSet(key: "zoom", value: "9")
        try repo.settingsSet(key: "escapeBehavior", value: "bogus")
        let settings = try Settings(repository: repo)
        #expect(settings.zoom == Zoom.maximum)
        #expect(settings.escapeBehavior == .closesWindow)
    }

    @Test func migratesWindowOriginFromUserDefaultsOnce() throws {
        // A path as the suite name keeps the plist in the temp folder, not in ~/Library/Preferences.
        let suite = FileManager.default.temporaryDirectory.appending(path: "SettingsTests.\(UUID().uuidString)").path
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(40.0, forKey: "window.x")
        defaults.set(600.0, forKey: "window.y")

        try Settings(repository: repo).migrateWindowOrigin(from: defaults)
        #expect(defaults.object(forKey: "window.x") == nil)
        #expect(try Settings(repository: repo).windowOrigin == CGPoint(x: 40, y: 600))

        // A position already in the table wins over a stale one in UserDefaults.
        defaults.set(1.0, forKey: "window.x")
        defaults.set(2.0, forKey: "window.y")
        try Settings(repository: repo).migrateWindowOrigin(from: defaults)
        #expect(try Settings(repository: repo).windowOrigin == CGPoint(x: 40, y: 600))
    }
}
