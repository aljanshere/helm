import Foundation
import HelmCore
import Testing

@MainActor
struct PathListingCacheTests {
    private static func folder(_ name: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(name)-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: url.appending(path: "file").path, contents: nil)
        return url
    }

    private static func landed(_ folder: URL, in cache: PathListingCache) async throws {
        for _ in 0..<500 where !cache.isListed(folder) {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(cache.isListed(folder), "the read of \(folder.lastPathComponent) landed")
    }

    @Test func aTabQueuedOnAFolderIsDroppedOnceTheQueryLeavesIt() async throws {
        let big = try Self.folder("big")
        let other = try Self.folder("other")
        defer { try? FileManager.default.removeItem(at: big); try? FileManager.default.removeItem(at: other) }
        let cache = PathListingCache { _ in }
        var ran = false

        _ = cache.listing(for: big)
        cache.whenListed(big) { ran = true }
        _ = cache.listing(for: other)
        try await Self.landed(other, in: cache)
        _ = cache.listing(for: big)
        try await Self.landed(big, in: cache)

        #expect(!ran, "a Tab on a folder typed past never completes when the query comes back to it")
    }

    @Test func aTabQueuedOnAFolderRunsOnceItsListingLands() async throws {
        let big = try Self.folder("big")
        defer { try? FileManager.default.removeItem(at: big) }
        let cache = PathListingCache { _ in }
        var ran = false

        _ = cache.listing(for: big)
        cache.whenListed(big) { ran = true }
        try await Self.landed(big, in: cache)

        #expect(ran)
    }

    @Test func aTabQueuedOnAFolderIsDroppedWhenTheFieldChanges() async throws {
        let big = try Self.folder("big")
        defer { try? FileManager.default.removeItem(at: big) }
        let cache = PathListingCache { _ in }
        var ran = false

        _ = cache.listing(for: big)
        cache.whenListed(big) { ran = true }
        cache.dropWaiter()
        try await Self.landed(big, in: cache)

        #expect(!ran)
    }
}
