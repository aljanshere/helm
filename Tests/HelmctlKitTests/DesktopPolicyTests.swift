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

    @Test func allowsOnlyHelmOnlyCommands() {
        for refused in ["activate", "ax app", "pb", "appearance", "open-docs", "seed clipboard", "perf idle", "windows",
                        "tap listen", "swatch", "scroll", "drag"] {
            #expect(!DesktopPolicy.commands.contains(refused), "\(refused)")
        }
        let needed: Set = ["launch", "hotkey", "type", "key", "ax panel", "shot", "teardown"]
        #expect(DesktopPolicy.commands.isSuperset(of: needed))
    }

    @Test func takesOnlyPlainLaneNames() {
        #expect(DesktopPolicy.isLaneName("m1-desk_1.a"))
        for odd in ["", ".", "..", "../x", "a/b", "a b", "-rf"] {
            #expect(!DesktopPolicy.isLaneName(odd), "\(odd)")
        }
    }
}
