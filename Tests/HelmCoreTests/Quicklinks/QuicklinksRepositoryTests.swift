import Foundation
import GRDB
import Testing
@testable import HelmCore

@MainActor
struct QuicklinksRepositoryTests {
    private let database: DatabaseQueue

    init() throws {
        database = try DatabaseQueue()
        try Migrations.migrator.migrate(database, upTo: "quicklinks_v1")
    }

    @Test func aFreshInstallSeedsSearchGoogleAsTheFirstFallbackOnce() throws {
        try Migrations.migrator.migrate(database)
        try Migrations.migrator.migrate(database)
        let seeded = try QuicklinksRepository(database).all
        #expect(seeded.map(\.name) == ["Search Google"])
        #expect(seeded.first?.link == "https://www.google.com/search?q={argument name=\"query\"}")
        let fallbacks = try PreferencesRepository(database).all.values.filter { $0.fallbackOrder != nil }
            .sorted { ($0.fallbackOrder ?? 0) < ($1.fallbackOrder ?? 0) }
        #expect(fallbacks.map(\.item) == seeded.map(\.itemID) + [ChatRepository.askAIItemID])
    }

    @Test func insertRoundTripsThroughANewRepository() throws {
        let saved = try QuicklinksRepository(database).insert(
            name: "Helm Target", link: "file:///tmp/helm-verify/target.txt", openWith: "com.apple.TextEdit"
        )
        #expect(try QuicklinksRepository(database).all == [saved])
        #expect(saved.id.raw.count == 26)
    }

    @Test func updateChangesTheRowInPlace() throws {
        let repository = try QuicklinksRepository(database)
        var quicklink = try repository.insert(name: "Helm Target", link: "https://a.example", openWith: nil)
        quicklink.name = "Helm Target Two"
        quicklink.openWith = "com.apple.Safari"
        try repository.update(quicklink)
        #expect(try QuicklinksRepository(database).all == [quicklink])
    }

    @Test func duplicateAddsACopyNamedAfterTheOriginal() throws {
        let repository = try QuicklinksRepository(database)
        let original = try repository.insert(name: "Docs", link: "https://a.example", openWith: "com.apple.Safari")
        let copy = try #require(try repository.duplicate(original.id))
        #expect(copy.id != original.id)
        #expect(copy.name == "Docs Copy")
        #expect(copy.link == original.link)
        #expect(copy.openWith == original.openWith)
        #expect(try QuicklinksRepository(database).all.map(\.name).sorted() == ["Docs", "Docs Copy"])
    }

    @Test func deleteRemovesOnlyThatRow() throws {
        let repository = try QuicklinksRepository(database)
        let kept = try repository.insert(name: "Kept", link: "https://a.example", openWith: nil)
        let gone = try repository.insert(name: "Gone", link: "https://b.example", openWith: nil)
        try repository.delete(gone.id)
        #expect(repository.all == [kept])
        #expect(try QuicklinksRepository(database).all == [kept])
    }

    @Test func aLinkIsAPathOrAURLWithAScheme() {
        func url(_ link: String) -> URL? {
            Quicklink.url(for: link)
        }
        #expect(url("/tmp/helm-verify/target.txt") == URL(fileURLWithPath: "/tmp/helm-verify/target.txt"))
        #expect(url("~/Documents")?.path == NSHomeDirectory() + "/Documents")
        #expect(url("file:///tmp/a.txt")?.isFileURL == true)
        #expect(url("slack://open")?.scheme == "slack")
        #expect(url("example.com") == nil)
        #expect(url("https://example.com/one\ntwo")?.absoluteString == "https://example.com/one" + "two")
        #expect(url("https://exam\r\nple.com/a")?.absoluteString == "https://example.com/a")
        #expect(url("/tmp/helm-\nverify/target.txt") == URL(fileURLWithPath: "/tmp/helm-verify/target.txt"))
    }
}
