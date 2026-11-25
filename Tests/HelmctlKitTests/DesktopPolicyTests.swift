import Foundation
import HelmctlKit
import Testing

struct DesktopPolicyTests {
    @Test func acceptsOnlyHelmVerifyBundleIDs() {
        #expect(DesktopPolicy.isVerifyBundleID("com.aljan.helm.verify"))
        #expect(DesktopPolicy.isVerifyBundleID("com.aljan.helm.verify-noperm"))
        #expect(!DesktopPolicy.isVerifyBundleID("com.aljan.helm"))
        #expect(!DesktopPolicy.isVerifyBundleID("com.aljan.helm.verifyx"))
        #expect(!DesktopPolicy.isVerifyBundleID("com.apple.TextEdit"))
        #expect(!DesktopPolicy.isVerifyBundleID("com.aljan.helm.verify\ncom.aljan.helm"))
    }

    @Test func keepsPathsInsideTheLaneFolder() {
        let lane = "/Users/a b/helm-verify/lanes/one"
        #expect(DesktopPolicy.isInside("\(lane)/app/Helm.app", lane))
        #expect(!DesktopPolicy.isInside(lane, lane))
        #expect(!DesktopPolicy.isInside("\(lane)/../two/Helm.app", lane))
        #expect(!DesktopPolicy.isInside("\(lane)-evil/Helm.app", lane))
        #expect(!DesktopPolicy.isInside("/Applications/Helm.app", lane))
    }

    @Test func refusesASymlinkThatLeadsOutOfTheLaneFolder() throws {
        let files = FileManager.default
        let scratch = files.temporaryDirectory.appendingPathComponent(UUID().uuidString).path
        defer { try? files.removeItem(atPath: scratch) }
        let lane = "\(scratch)/lanes/one"
        try files.createDirectory(atPath: "\(lane)/real/Helm.app", withIntermediateDirectories: true)
        try files.createDirectory(atPath: "\(scratch)/outside/Helm.app", withIntermediateDirectories: true)
        try files.createSymbolicLink(atPath: "\(lane)/app", withDestinationPath: "\(scratch)/outside")

        #expect(!DesktopPolicy.isInside("\(lane)/app/Helm.app", lane))
        #expect(!DesktopPolicy.isInside("\(lane)/app/NotYet.app", lane))
        #expect(!DesktopPolicy.isInside("\(lane)/app/../lanes/one-evil", lane))
        #expect(!DesktopPolicy.isInside("\(lane)/missing/../app/Helm.app", lane))
        #expect(DesktopPolicy.isInside("\(lane)/real/Helm.app", lane))
        #expect(DesktopPolicy.isInside("\(lane)/data/not-made-yet", lane))
        // The temporary folder sits behind a /private symlink (/var or /tmp), and both sides resolve through it.
        #expect(DesktopPolicy.isInside("/private\(lane)/real/Helm.app", lane))
    }

    @Test func allowsOnlyHelmOnlyCommands() {
        for refused in ["activate", "ax app", "pb", "appearance", "open-docs", "seed clipboard", "windows",
                        "tap listen", "swatch", "scroll", "drag", "perf settings", "perf push", "perf argfocus",
                        "perf ai", "perf sampler", "perf window", "seed prefs", "seed quicklinks"] {
            #expect(!DesktopPolicy.commands.contains(refused), "\(refused)")
        }
        let needed: Set = ["launch", "hotkey", "type", "key", "ax panel", "shot", "teardown", "perf idle",
                           "perf keystroke", "perf hotkey", "perf cmdk"]
        #expect(DesktopPolicy.commands.isSuperset(of: needed))
    }

    @Test func takesOnlyPlainLaneNames() {
        #expect(DesktopPolicy.isLaneName("m1-desk_1.a"))
        for odd in ["", ".", "..", "../x", "a/b", "a b", "-rf"] {
            #expect(!DesktopPolicy.isLaneName(odd), "\(odd)")
        }
    }
}
