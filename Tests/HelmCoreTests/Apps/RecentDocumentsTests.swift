import Foundation
@testable import HelmCore
import Testing

struct RecentDocumentsTests {
    private static func archive(_ files: [URL]) throws -> Data {
        let items = try files.map { ["Bookmark": try $0.bookmarkData(), "uuid": UUID().uuidString] as NSDictionary }
        return try NSKeyedArchiver.archivedData(
            withRootObject: ["items": items, "properties": NSDictionary()] as NSDictionary, requiringSecureCoding: true
        )
    }

    @Test func listsTheAppsFilesInArchiveOrderAndSkipsGoneOnes() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let files = ["b.txt", "a.txt", "gone.txt"].map { folder.appendingPathComponent($0) }
        for file in files { try Data().write(to: file) }
        let data = try Self.archive(files)
        try FileManager.default.removeItem(at: files[2])
        try data.write(to: folder.appendingPathComponent("com.apple.textedit.sfl4"))

        let found = RecentDocuments.urls(for: "com.apple.TextEdit", in: folder)

        #expect(found.map(\.lastPathComponent) == ["b.txt", "a.txt"])
    }

    @Test func readsNothingFromAMissingOrBrokenList() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data("not an archive".utf8).write(to: folder.appendingPathComponent("com.example.broken.sfl3"))

        #expect(RecentDocuments.urls(for: "com.example.missing", in: folder).isEmpty)
        #expect(RecentDocuments.urls(for: "com.example.broken", in: folder).isEmpty)
    }
}
