import Foundation
import Testing
@testable import HelmCore

struct DataDirectoryTests {
    private let scratch = FileManager.default.temporaryDirectory
        .appending(path: "helm-tests-\(UUID().uuidString)", directoryHint: .isDirectory)

    @Test func environmentOverrideWins() throws {
        let override = scratch.appending(path: "data", directoryHint: .isDirectory)
        let url = try DataDirectory.resolve(
            environment: ["HELM_DATA_DIR": override.path, "HOME": scratch.path],
            bundleIdentifier: "com.aljan.helm"
        )
        #expect(url.standardizedFileURL.path == override.standardizedFileURL.path)
    }

    @Test func defaultPathIsApplicationSupportUnderBundleIdentifier() throws {
        let url = try DataDirectory.resolve(
            environment: ["HOME": scratch.path],
            bundleIdentifier: "com.aljan.helm.verify"
        )
        #expect(url.standardizedFileURL.path == scratch.path + "/Library/Application Support/com.aljan.helm.verify")
    }

    @Test func createsTheFolder() throws {
        let override = scratch.appending(path: "nested/data", directoryHint: .isDirectory)
        #expect(!FileManager.default.fileExists(atPath: override.path))
        let url = try DataDirectory.resolve(
            environment: ["HELM_DATA_DIR": override.path],
            bundleIdentifier: "com.aljan.helm"
        )
        var isDirectory: ObjCBool = false
        #expect(FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory))
        #expect(isDirectory.boolValue)
    }
}
