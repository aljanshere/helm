import Foundation
import GRDB
import Testing
@testable import HelmCore

struct ClipboardRepositoryTests {
    private let database: DatabaseQueue
    private let images: URL
    private let repository: ClipboardRepository

    init() throws {
        database = try DatabaseQueue()
        try Migrations.migrator.migrate(database)
        images = FileManager.default.temporaryDirectory.appending(path: "helm-clipboard-tests-\(UUID().uuidString)")
        repository = ClipboardRepository(database, imagesDirectory: images)
    }

    private func candidate(_ text: String) throws -> ClipboardCandidate {
        let copy = ClipboardCopy(
            representations: [ClipboardRepresentation(uti: ClipboardType.plainText, data: Data(text.utf8))],
            sourceBundleID: "com.apple.TextEdit"
        )
        return try ClipboardClassifier.classify(copy).get()
    }

    private func save(_ text: String, at seconds: TimeInterval) throws -> ClipboardEntry {
        try repository.save(candidate(text), at: Date(timeIntervalSince1970: seconds))
    }

    @Test func aDuplicateMovesToTheTopAndCountsTheCopy() throws {
        let alpha = try save("alpha", at: 1)
        _ = try save("beta", at: 2)
        let again = try save("alpha", at: 3)
        #expect(again.id == alpha.id)
        #expect(again.copyCount == 2)
        #expect(again.firstCopiedAt == Date(timeIntervalSince1970: 1))
        #expect(try repository.entries().map(\.title) == ["alpha", "beta"])
    }

    @Test func pinnedEntriesComeFirstWithTheLatestPinOnTop() throws {
        let alpha = try save("alpha", at: 1)
        let beta = try save("beta", at: 2)
        _ = try save("gamma", at: 3)
        #expect(try repository.togglePin(alpha.id))
        #expect(try repository.togglePin(beta.id))
        #expect(try repository.entries().map(\.title) == ["beta", "alpha", "gamma"])
        #expect(try repository.togglePin(beta.id) == false)
        #expect(try repository.entries().map(\.title) == ["alpha", "gamma", "beta"])
    }

    @Test func searchMatchesWordPrefixesInAnyOrderAndTheKindFilter() throws {
        _ = try save("the quick brown fox", at: 1)
        _ = try save("https://example.com", at: 2)
        _ = try save("\"quoted\" * NEAR(x)", at: 3)
        #expect(try repository.entries(matching: "fox qui").map(\.title) == ["the quick brown fox"])
        #expect(try repository.entries(matching: "example").map(\.title) == ["https://example.com"])
        #expect(try repository.entries(matching: "\"quoted").count == 1)
        #expect(try repository.entries(matching: "NEAR(").count == 1)
        #expect(try repository.entries(kind: .link).map(\.title) == ["https://example.com"])
        #expect(try repository.entries(matching: "fox", kind: .link).isEmpty)
    }

    @Test func aWordFromTheEndOfALargeCopyIsFound() throws {
        let large = String(repeating: "lorem ipsum ", count: 180_000) + "zebracorn"
        let entry = try save(large, at: 1)
        #expect(try repository.entries(matching: "zebra").map(\.id) == [entry.id])
        let detail = try #require(try repository.detail(of: entry.id))
        #expect(detail.preview?.count == ClipboardRepository.previewLength)
        #expect(detail.wordCount == 360_001)
    }

    @Test func deleteCascadesRepresentationsAndRemovesTheImageFile() throws {
        let png = ClipboardCopy(
            representations: [ClipboardRepresentation(uti: ClipboardType.png, data: Data([0x89, 0x50]))],
            sourceBundleID: nil
        )
        let image = try repository.save(ClipboardClassifier.classify(png).get())
        let file = try #require(try repository.detail(of: image.id)?.imageFile)
        #expect(FileManager.default.fileExists(atPath: file.path))
        #expect(try repository.representations(of: image.id).map(\.data) == [Data([0x89, 0x50])])
        try repository.delete(image.id)
        #expect(!FileManager.default.fileExists(atPath: file.path))
        let left = try database.read { db in
            try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM clipboard_representations")
        }
        #expect(left == 0)
    }

    @Test func aCopiedImageFileShowsAsItsPicture() throws {
        func shown(_ representation: ClipboardRepresentation) throws -> URL? {
            let copy = ClipboardCopy(representations: [representation], sourceBundleID: nil)
            let entry = try repository.save(ClipboardClassifier.classify(copy).get())
            return try repository.detail(of: entry.id)?.shownImage
        }
        func file(_ path: String) -> ClipboardRepresentation {
            let url = URL(fileURLWithPath: path).absoluteString
            return ClipboardRepresentation(uti: ClipboardType.fileURL, data: Data(url.utf8))
        }
        #expect(try shown(file("/tmp/Shot 4.10.27.png")) == URL(fileURLWithPath: "/tmp/Shot 4.10.27.png"))
        #expect(try shown(file("/tmp/notes.txt")) == nil)
        #expect(try shown(ClipboardRepresentation(uti: ClipboardType.plainText, data: Data("/tmp/a.png".utf8))) == nil)
        let png = try #require(try shown(ClipboardRepresentation(uti: ClipboardType.png, data: Data([0x89, 0x50]))))
        #expect(png.path.hasPrefix(images.path))
    }

    @Test func deletedTextLeavesTheSearchIndex() throws {
        let alpha = try save("alpha", at: 1)
        try repository.delete(alpha.id)
        #expect(try repository.entries(matching: "alpha").isEmpty)
        _ = try save("alpha", at: 2)
        #expect(try repository.entries(matching: "alpha").count == 1)
    }

    @Test func deletedTextLeavesNoBytesInTheDataFolder() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "helm-clipboard-disk-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let pool = try HelmDatabase.open(in: folder)
        let onDisk = ClipboardRepository(pool, imagesDirectory: folder.appending(path: "clipboard"))
        let small = try onDisk.save(candidate("zebracornsmall"))
        _ = try onDisk.save(candidate(String(repeating: "lorem ", count: 20_000) + "zebracornlarge"))
        _ = try onDisk.save(candidate("zebracornpurged"), at: Date(timeIntervalSince1970: 1))
        // Enough later copies that FTS5 merges, and frees, the segments that hold the marker terms.
        for index in 0..<40 { _ = try onDisk.save(candidate("filler \(index)")) }
        try onDisk.delete(small.id)
        try onDisk.deleteUnpinned(lastCopiedBefore: Date(timeIntervalSince1970: 2))
        try onDisk.deleteAllUnpinned()
        for suffix in ["", "-wal", "-shm"] {
            let url = folder.appending(path: "helm.sqlite\(suffix)")
            let bytes = (try? Data(contentsOf: url)) ?? Data()
            #expect(bytes.range(of: Data("zebracorn".utf8)) == nil, "zebracorn in helm.sqlite\(suffix)")
        }
    }

    @Test func aReaderHoldingTheDatabaseDoesNotFailDeleteAll() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "helm-clipboard-busy-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let pool = try HelmDatabase.open(in: folder)
        let onDisk = ClipboardRepository(pool, imagesDirectory: folder.appending(path: "clipboard"))
        let png = ClipboardCopy(
            representations: [ClipboardRepresentation(uti: ClipboardType.png, data: Data([0x89, 0x50]))],
            sourceBundleID: nil
        )
        let image = try onDisk.save(ClipboardClassifier.classify(png).get())
        let file = try #require(try onDisk.detail(of: image.id)?.imageFile)
        let reader = try DatabaseQueue(path: folder.appending(path: "helm.sqlite").path)
        try reader.inDatabase { db in
            try db.inTransaction(.deferred) {
                _ = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM clipboard_entries")
                #expect(try onDisk.deleteAllUnpinned() == 1)
                return .commit
            }
        }
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test func leftoversRemoveImagesNoEntryNamesAndKeepTheRest() throws {
        let images = try ["kept", "orphan"].map { name in
            let png = ClipboardCopy(
                representations: [ClipboardRepresentation(uti: ClipboardType.png, data: Data(name.utf8))],
                sourceBundleID: nil
            )
            let entry = try repository.save(ClipboardClassifier.classify(png).get())
            return (id: entry.id, file: try #require(try repository.detail(of: entry.id)?.imageFile))
        }
        // A quit or crash after the delete commits and before its file removal.
        try database.write { db in
            try db.execute(sql: "DELETE FROM clipboard_entries WHERE id = ?", arguments: [images[1].id])
        }
        #expect(try repository.removeLeftovers() == 1)
        #expect(FileManager.default.fileExists(atPath: images[0].file.path))
        #expect(!FileManager.default.fileExists(atPath: images[1].file.path))
        #expect(try repository.removeLeftovers() == 0)
    }

    @Test func leftoversWithNoImagesFolderRemoveNothing() throws {
        #expect(try repository.removeLeftovers() == 0)
    }

    @Test func leftoversEraseDeletedTextABusyReaderKeptInTheWAL() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "helm-clipboard-wal-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let pool = try HelmDatabase.open(in: folder)
        let onDisk = ClipboardRepository(pool, imagesDirectory: folder.appending(path: "clipboard"))
        _ = try onDisk.save(candidate("zebracornbusy"))
        let wal = folder.appending(path: "helm.sqlite-wal")
        let reader = try DatabaseQueue(path: folder.appending(path: "helm.sqlite").path)
        try reader.inDatabase { db in
            try db.inTransaction(.deferred) {
                _ = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM clipboard_entries")
                try onDisk.deleteAllUnpinned()
                return .commit
            }
        }
        #expect(try Data(contentsOf: wal).range(of: Data("zebracorn".utf8)) != nil)
        try onDisk.removeLeftovers()
        #expect(try Data(contentsOf: wal).isEmpty)
    }

    @Test func touchMovesAnEntryToTheTop() throws {
        let alpha = try save("alpha", at: 1)
        _ = try save("beta", at: 2)
        try repository.touch(alpha.id, at: Date(timeIntervalSince1970: 3))
        #expect(try repository.entries().map(\.title) == ["alpha", "beta"])
        #expect(try repository.entries().first?.copyCount == 1)
    }

    @Test func entriesGroupByTheDayTheyWereLastCopied() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let day: TimeInterval = 86400
        _ = try save("two days ago", at: 1)
        _ = try save("yesterday", at: day + 10)
        _ = try save("yesterday late", at: day + 20)
        _ = try save("today", at: 2 * day + 5)
        let days = ClipboardDays.group(try repository.entries(), calendar: calendar)
        #expect(days.map(\.day) == [2 * day, day, 0].map(Date.init(timeIntervalSince1970:)))
        #expect(days.map { $0.entries.map(\.title) } == [["today"], ["yesterday late", "yesterday"], ["two days ago"]])
    }

    @Test func aFileEntryCarriesItsFirstPathAndAnImageItsFile() throws {
        let file = try repository.save(ClipboardClassifier.classify(ClipboardCopy(
            representations: [ClipboardRepresentation(
                uti: ClipboardType.fileURL, data: Data("file:///tmp/a.txt\nfile:///tmp/b.txt".utf8)
            )],
            sourceBundleID: nil
        )).get())
        #expect(file.filePath == "/tmp/a.txt")
        #expect(repository.imageFile(of: file) == nil)
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 13]) + Data("IHDR".utf8)
            + Data([0, 0, 0, 64, 0, 0, 0, 32])
        let image = try repository.save(ClipboardClassifier.classify(ClipboardCopy(
            representations: [ClipboardRepresentation(uti: ClipboardType.png, data: png)], sourceBundleID: nil
        )).get())
        #expect(image.title == "Image (64x32)")
        #expect(repository.imageFile(of: image) == images.appending(path: "\(image.contentHash).png"))
        #expect(FileManager.default.fileExists(atPath: images.appending(path: "\(image.contentHash).png").path))
    }
}

/// Edit and the email migration.
extension ClipboardRepositoryTests {
    @Test func editReplacesTheTextInPlaceAndKeepsSourceTimesAndPin() throws {
        let alpha = try save("alpha words", at: 1)
        _ = try save("beta", at: 2)
        #expect(try repository.togglePin(alpha.id))
        let edited = try #require(try repository.update(alpha.id, text: "https://example.com/edited\nmore"))
        #expect(edited.id == alpha.id)
        #expect(edited.kind == .text)
        #expect(edited.title == "https://example.com/edited")
        #expect(edited.sourceBundleID == alpha.sourceBundleID)
        #expect(edited.lastCopiedAt == alpha.lastCopiedAt && edited.firstCopiedAt == alpha.firstCopiedAt)
        #expect(edited.isPinned)
        #expect(try repository.entries(matching: "alpha").isEmpty)
        #expect(try repository.entries(matching: "edited").map(\.id) == [alpha.id])
        #expect(try repository.plainText(of: alpha.id) == "https://example.com/edited\nmore")
        #expect(try repository.representations(of: alpha.id).map(\.uti) == [ClipboardType.plainText])
        #expect(try repository.update(alpha.id, text: "survey@example.com")?.kind == .email)
    }

    @Test func editToAnotherEntrysTextMergesIntoTheEditedEntry() throws {
        let alpha = try save("alpha", at: 1)
        _ = try save("beta", at: 2)
        _ = try repository.update(alpha.id, text: "beta")
        #expect(try repository.entries().map(\.id) == [alpha.id])
        #expect(try repository.entries(matching: "beta").map(\.id) == [alpha.id])
    }

    @Test func editToAPinnedEntrysTextKeepsThePinAndEveryCopy() throws {
        let pinned = try save("beta", at: 1)
        _ = try save("beta", at: 3)
        let edited = try save("alpha", at: 2)
        _ = try save("gamma", at: 4)
        #expect(try repository.togglePin(pinned.id))
        let merged = try #require(try repository.update(edited.id, text: "beta"))
        #expect(merged.id == edited.id)
        #expect(merged.isPinned)
        #expect(merged.copyCount == 3)
        #expect(merged.firstCopiedAt == Date(timeIntervalSince1970: 1))
        #expect(merged.lastCopiedAt == Date(timeIntervalSince1970: 3))
        #expect(try repository.entries().map(\.title) == ["beta", "gamma"])
    }

    @Test func editSkipsImagesAndMissingEntries() throws {
        let png = Data([0x89, 0x50, 0x4E, 0x47])
        let image = try repository.save(ClipboardClassifier.classify(ClipboardCopy(
            representations: [ClipboardRepresentation(uti: ClipboardType.png, data: png)], sourceBundleID: nil
        )).get())
        #expect(try repository.update(image.id, text: "text") == nil)
        #expect(try repository.update("missing", text: "text") == nil)
    }

    @Test func emailsMigrationKeepsEntriesSearchAndRepresentations() throws {
        let old = try DatabaseQueue()
        try Migrations.migrator.migrate(old, upTo: "ai_v4")
        let before = ClipboardRepository(old, imagesDirectory: images)
        let alpha = try before.save(candidate("alpha words"), at: Date(timeIntervalSince1970: 1))
        try Migrations.migrator.migrate(old)
        let after = ClipboardRepository(old, imagesDirectory: images)
        #expect(try after.entries(matching: "alpha").map(\.id) == [alpha.id])
        #expect(try after.representations(of: alpha.id).count == 1)
        let email = try after.save(candidate("survey@example.com"), at: Date(timeIntervalSince1970: 2))
        #expect(try after.entries(kind: .email).map(\.id) == [email.id])
        try after.delete(alpha.id)
        #expect(try after.entries(matching: "alpha").isEmpty)
        #expect(try after.representations(of: alpha.id).isEmpty)
    }

    @Test func emailsMigrationMakesEmailTextAnEmailAndKeepsItsRow() throws {
        let old = try DatabaseQueue()
        try Migrations.migrator.migrate(old, upTo: "ai_v4")
        let rowid = { (id: String) in
            try old.read {
                try Int64.fetchOne($0, sql: "SELECT rowid FROM clipboard_entries WHERE id = ?", arguments: [id])
            }
        }
        // Before clipboard_v2 the classifier had no email kind, so such text was stored as text.
        let address = "survey@example.com"
        let stored = ClipboardCandidate(
            kind: .text, title: address, text: address, sourceBundleID: nil,
            contentHash: ClipboardClassifier.hash(kind: .text, Data(address.utf8)),
            representations: [ClipboardRepresentation(uti: ClipboardType.plainText, data: Data(address.utf8))]
        )
        let before = ClipboardRepository(old, imagesDirectory: images)
        let email = try before.save(stored, at: Date(timeIntervalSince1970: 1))
        let words = try before.save(candidate("write to survey@example.com"), at: Date(timeIntervalSince1970: 2))
        let emailRow = try rowid(email.id)
        try Migrations.migrator.migrate(old)
        let after = ClipboardRepository(old, imagesDirectory: images)
        #expect(try after.entries(kind: .email).map(\.id) == [email.id])
        #expect(try after.entries(kind: .text).map(\.id) == [words.id])
        #expect(try rowid(email.id) == emailRow)
        #expect(try after.entries(matching: "survey").count == 2)
        let again = try after.save(candidate(address), at: Date(timeIntervalSince1970: 3))
        #expect(again.id == email.id && again.copyCount == 2)
    }

    @Test func emailsMigrationMergesOneAddressStoredUnderTwoHashes() throws {
        let old = try DatabaseQueue()
        try Migrations.migrator.migrate(old, upTo: "ai_v4")
        // The old capture hashed the raw bytes but stored the decoded text, so a copy with a byte order mark and
        // one without became two rows with the same text.
        let address = "bom@example.com"
        let stored = { (bytes: Data) in
            ClipboardCandidate(
                kind: .text, title: address, text: address, sourceBundleID: nil,
                contentHash: ClipboardClassifier.hash(kind: .text, bytes),
                representations: [ClipboardRepresentation(uti: ClipboardType.plainText, data: bytes)]
            )
        }
        let before = ClipboardRepository(old, imagesDirectory: images)
        let marked = try before.save(stored(Data([0xEF, 0xBB, 0xBF]) + Data(address.utf8)),
                                     at: Date(timeIntervalSince1970: 1))
        _ = try before.togglePin(marked.id)
        _ = try before.save(stored(Data(address.utf8)), at: Date(timeIntervalSince1970: 2))
        try Migrations.migrator.migrate(old)
        let after = ClipboardRepository(old, imagesDirectory: images)
        let emails = try after.entries(kind: .email)
        #expect(emails.count == 1)
        #expect(emails.first?.copyCount == 2 && emails.first?.isPinned == true)
        #expect(emails.first?.firstCopiedAt == Date(timeIntervalSince1970: 1))
        #expect(emails.first?.lastCopiedAt == Date(timeIntervalSince1970: 2))
        #expect(try after.entries(matching: "bom").count == 1)
    }
}
