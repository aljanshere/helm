import Foundation
import HelmCore
import Testing

struct PasteDestinationTests {
    @Test func aDestinationNamesThePaste() {
        let icon = IconRef.file(URL(filePath: "/System/Applications/TextEdit.app"))
        let textEdit = PasteDestination(name: "TextEdit", icon: icon)
        #expect(PasteDestination.pasteTitle(to: textEdit) == "Paste to TextEdit")
    }

    @Test func noDestinationKeepsPlainPaste() {
        #expect(PasteDestination.pasteTitle(to: nil) == "Paste")
        #expect(PasteDestination.pasteTitle(to: nil, suffix: " as Plain Text") == "Paste as Plain Text")
    }

    @Test func theSuffixFollowsTheApp() {
        let icon = IconRef.file(URL(filePath: "/System/Applications/TextEdit.app"))
        let textEdit = PasteDestination(name: "TextEdit", icon: icon)
        let title = PasteDestination.pasteTitle(to: textEdit, suffix: " as Plain Text")
        #expect(title == "Paste to TextEdit as Plain Text")
    }
}
