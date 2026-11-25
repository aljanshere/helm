import Foundation
import HelmctlKit
import Testing

struct PasteboardRestoreTests {
    let write = PasteboardRestore.Write(changeCount: 12, digest: "lane")

    @Test func leavesABoardNobodyWrote() {
        let decision = PasteboardRestore.decide(savedChangeCount: 10, lastWrite: nil, changeCount: 10) { "owner" }
        #expect(decision == .unchanged)
    }

    @Test func keepsACopyMadeWhenTheLaneNeverWrote() {
        let decision = PasteboardRestore.decide(savedChangeCount: 10, lastWrite: nil, changeCount: 11) { "owner" }
        #expect(decision == .keptOwnerCopy)
    }

    @Test func restoresWhileTheBoardHoldsTheLanesLastWrite() {
        let decision = PasteboardRestore.decide(savedChangeCount: 10, lastWrite: write, changeCount: 12) { "lane" }
        #expect(decision == .restored)
    }

    @Test func keepsACopyMadeAfterTheLanesLastWrite() {
        var digestRead = false
        let decision = PasteboardRestore.decide(savedChangeCount: 10, lastWrite: write, changeCount: 13) {
            digestRead = true
            return "lane"
        }
        #expect(decision == .keptOwnerCopy)
        #expect(!digestRead)
    }

    @Test func keepsABoardWhoseContentIsNoLongerTheLanes() {
        let decision = PasteboardRestore.decide(savedChangeCount: 10, lastWrite: write, changeCount: 12) { "owner" }
        #expect(decision == .keptOwnerCopy)
    }

    @Test func digestTellsBoardsApartByContentSplitAndOrder() {
        let text = [("public.utf8-plain-text", Data("abc".utf8))]
        let other = [("public.utf8-plain-text", Data("abd".utf8))]
        #expect(PasteboardRestore.digest([text]) == PasteboardRestore.digest([text]))
        #expect(PasteboardRestore.digest([text]) != PasteboardRestore.digest([other]))
        let split = PasteboardRestore.digest([[("a", Data("bc".utf8))]])
        #expect(split != PasteboardRestore.digest([[("ab", Data("c".utf8))]]))
        #expect(PasteboardRestore.digest([text, []]) != PasteboardRestore.digest([[], text]))
        #expect(PasteboardRestore.digest([]) != PasteboardRestore.digest([[]]))
    }
}
