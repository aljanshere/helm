import Foundation
import HelmCore
import Testing

struct DesktopTestBuildTests {
    private let app = ItemKind.application(AppRecord(
        bundleID: "com.apple.TextEdit", url: URL(filePath: "/System/Applications/TextEdit.app"),
        name: "TextEdit", displayName: "TextEdit"
    ))

    private func command(_ raw: String) -> ItemKind { .command(CommandID(raw)) }

    @Test func refusesEveryActionThatReachesPastHelm() {
        for system in SystemCommand.allCases {
            #expect(!DesktopTestBuild.allows("open", on: .command(system.id)), "\(system)")
        }
        for raw in ["helm.quick-ai", "helm.ai-chat", "helm.settings", "helm.pick-color",
                    "helm.switch-windows", "helm.window.left-half", "helm.search-files", "helm.clipboard-history",
                    "helm.search-emoji", "helm.search-menu-items", "helm.toggle-notes", "helm.unknown"] {
            #expect(!DesktopTestBuild.allows("open", on: command(raw)), "\(raw)")
        }
        for action in ["open", "showInFinder", "copyPath", "quit", "forceQuit", "setHotkey", "newWindow", "openRecent",
                       "showPackageContents", "copyName", "copyBundleID", "hide", "restart"] {
            #expect(!DesktopTestBuild.allows(action, on: app), "\(action)")
        }
        #expect(!DesktopTestBuild.allows("open", on: .quicklink(QuicklinkID("google"))))
        #expect(!DesktopTestBuild.allows("copyAnswer", on: .calculator(.number(2))))
        #expect(!DesktopTestBuild.allows("open", on: .color(ColorValue(red: 255, green: 0, blue: 0))))
        let file = FileResult(url: URL(filePath: "/tmp/a.txt"), lastUsed: nil, home: URL(filePath: "/Users/x"))
        #expect(!DesktopTestBuild.allows("open", on: .file(file)))
        #expect(!DesktopTestBuild.allows("paste", on: .snippet("s1")))
    }

    @Test func allowsHelmsOwnScreensAndData() {
        #expect(DesktopTestBuild.allows("open", on: command("helm.search-quicklinks")))
        #expect(DesktopTestBuild.allows("open", on: command("helm.create-snippet")))
        #expect(DesktopTestBuild.allows("toggleFavorite", on: app))
        #expect(DesktopTestBuild.allows("setAlias", on: command("helm.sleep")))
        #expect(DesktopTestBuild.allows("edit", on: .quicklink(QuicklinkID("google"))))
    }
}
