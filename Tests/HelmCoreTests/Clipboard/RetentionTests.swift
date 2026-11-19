import Foundation
import GRDB
import Testing
@testable import HelmCore

struct RetentionTests {
    private static let day: TimeInterval = 86_400
    private let now = Date(timeIntervalSince1970: 20_000 * 86_400)
    private let repository: ClipboardRepository

    init() throws {
        let database = try DatabaseQueue()
        try Migrations.migrator.migrate(database)
        repository = ClipboardRepository(
            database, imagesDirectory: FileManager.default.temporaryDirectory.appending(path: "helm-retention-tests")
        )
    }

    /// One entry per age in days, titled by its age.
    private func seed(ages: [Double]) throws {
        for age in ages {
            let copy = ClipboardCopy(
                representations: [ClipboardRepresentation(uti: ClipboardType.plainText, data: Data("\(age)".utf8))],
                sourceBundleID: nil
            )
            try repository.save(ClipboardClassifier.classify(copy).get(), at: now.addingTimeInterval(-age * Self.day))
        }
    }

    @Test(arguments: [(1, 1), (7, 2), (30, 3), (90, 4), (365, 5)])
    func eachChoiceKeepsWhatIsYoungerThanIt(_ days: Int, _ kept: Int) throws {
        try seed(ages: [0.5, 6, 29, 89, 364, 400])
        try ClipboardRetention.purge(repository, days: days, now: now)
        #expect(try repository.entries().count == kept)
    }

    @Test func unlimitedKeepsEverything() throws {
        try seed(ages: [0.5, 400, 4000])
        #expect(try ClipboardRetention.purge(repository, days: 0, now: now) == 0)
        #expect(try repository.entries().count == 3)
    }

    @Test func pinnedEntriesNeverExpire() throws {
        try seed(ages: [10, 20])
        let old = try #require(try repository.entries(matching: "20.0").first)
        try repository.togglePin(old.id)
        try ClipboardRetention.purge(repository, days: 1, now: now)
        #expect(try repository.entries().map(\.id) == [old.id])
    }

    @Test func deleteAllKeepsPinnedEntries() throws {
        try seed(ages: [1, 2, 3])
        let pinned = try #require(try repository.entries().last)
        try repository.togglePin(pinned.id)
        #expect(try repository.deleteAllUnpinned() == 2)
        #expect(try repository.entries().map(\.id) == [pinned.id])
    }

    @Test func theRetentionSettingRefusesOtherValues() {
        #expect(SettingKey<Int>.clipboardRetentionDays.parse("7") == 7)
        #expect(SettingKey<Int>.clipboardRetentionDays.parse("8") == nil)
        #expect(SettingKey<Int>.clipboardRetentionDays.defaultValue == 90)
    }

    @Test func ignoredAppsRoundTrip() {
        let key = SettingKey<[String]>.clipboardIgnoredApps
        #expect(key.parse(key.format(["a.b", "c.d"])) == ["a.b", "c.d"])
        #expect(key.defaultValue == ["com.apple.Passwords", "com.apple.keychainaccess"])
    }
}
