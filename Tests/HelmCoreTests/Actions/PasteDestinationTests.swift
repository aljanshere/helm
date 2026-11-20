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
    }
}
