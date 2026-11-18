import Foundation
import HelmCore
import NotesCore
import Testing

struct NotesDataPathTests {
    @Test func notesDatabaseLivesInHelmDataDirectory() throws {
        let override = FileManager.default.temporaryDirectory
            .appending(path: "helm-tests-\(UUID().uuidString)/data", directoryHint: .isDirectory)
        let dataDirectory = try DataDirectory.resolve(
            environment: ["HELM_DATA_DIR": override.path],
            bundleIdentifier: "com.aljan.helm"
        )
        let url = NotesCore.Database.defaultURL(in: dataDirectory)
        _ = try NotesCore.Database.open(at: url)

        #expect(url.standardizedFileURL.path == override.appending(path: "notes.sqlite").standardizedFileURL.path)
        #expect(FileManager.default.fileExists(atPath: override.appending(path: "notes.sqlite").path))
    }
}
