import Foundation
import HelmCore
import Testing

struct TextPreviewTests {
    @Test func readsUTF8Text() {
        #expect(TextPreview.text(of: Data("# Plan\nship it\n".utf8)) == "# Plan\nship it\n")
    }

    @Test func dropsACharacterSplitAtTheCut() {
        let whole = Data("résumé ə".utf8)
        #expect(TextPreview.text(of: whole.dropLast()) == "résumé ")
    }

    @Test func refusesBinary() {
        #expect(TextPreview.text(of: Data([0x89, 0x50, 0x4E, 0x47, 0x00, 0x1A])) == nil)
        #expect(TextPreview.text(of: Data([0xFF, 0xFE, 0xFD, 0xFC, 0xFB])) == nil)
    }
}
