import Foundation
import GRDB
import Testing
@testable import HelmCore

@MainActor
struct OnboardingFlagTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "helm-onboarding-\(UUID().uuidString)")

    init() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    @Test func aNewDataFolderShowsOnboardingUntilItIsDone() throws {
        #expect(try SettingsStore(HelmDatabase.open(in: folder)).value(.showOnboarding) == true)
        #expect(try SettingsStore(HelmDatabase.open(in: folder)).value(.showOnboarding) == true)

        try SettingsStore(HelmDatabase.open(in: folder)).set(false, for: .showOnboarding)
        #expect(try SettingsStore(HelmDatabase.open(in: folder)).value(.showOnboarding) == false)
    }

    @Test func aDataFolderFromBeforeOnboardingNeverShowsIt() throws {
        let old = try DatabasePool(path: folder.appending(path: "helm.sqlite").path)
        try Migrations.migrator.migrate(old)
        try old.close()

        #expect(try SettingsStore(HelmDatabase.open(in: folder)).value(.showOnboarding) == false)
    }
}
