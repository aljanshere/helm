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
}
