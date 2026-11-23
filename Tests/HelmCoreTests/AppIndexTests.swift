import Foundation
import Testing
@testable import HelmCore

struct AppIndexTests {
    private let folder = FileManager.default.temporaryDirectory
        .appending(path: "helm-tests-\(UUID().uuidString)", directoryHint: .isDirectory)

    private func installApp(_ name: String, bundleID: String) throws {
        let contents = folder.appending(path: "\(name).app/Contents", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let info: NSDictionary = ["CFBundleIdentifier": bundleID, "CFBundleName": name]
        try info.write(to: contents.appending(path: "Info.plist"))
    }

    @Test func refreshPicksUpAddedAndRemovedApps() async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try installApp("Existing", bundleID: "test.existing")
        let index = AppIndex(folders: [folder])
        #expect(await index.refreshIfChanged()?.map(\.bundleID) == ["test.existing"])

        try installApp("Added", bundleID: "test.added")
        let afterAdd = await index.refreshIfChanged()?.compactMap(\.bundleID).sorted()
        #expect(afterAdd == ["test.added", "test.existing"])

        try FileManager.default.removeItem(at: folder.appending(path: "Added.app"))
        #expect(await index.refreshIfChanged()?.map(\.bundleID) == ["test.existing"])
    }

    @Test func listsAnAppGivenByItsOwnPath() async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try installApp("Solo", bundleID: "test.solo")
        try installApp("Neighbor", bundleID: "test.neighbor")
        let index = AppIndex(folders: [folder.appending(path: "Solo.app", directoryHint: .isDirectory)])
        #expect(await index.refreshIfChanged()?.map(\.bundleID) == ["test.solo"])
    }
}
