import HelmCore
import Testing

struct PasteRestoreTests {
    @Test func aSinglePasteRestoresWhatThePasteboardHeld() {
        var restore = PasteRestore<String>()
        let saved = restore.contentsToSave(changeCount: 1) { "original" }
        let ticket = restore.wrote(saved, changeCount: 2)
        #expect(restore.finish(ticket, changeCount: 2) == "original")
    }

    @Test func twoQuickPastesRestoreTheOriginalNotTheFirstEmoji() {
        var restore = PasteRestore<String>()
        let first = restore.wrote(restore.contentsToSave(changeCount: 1) { "original" }, changeCount: 2)
        let second = restore.wrote(restore.contentsToSave(changeCount: 2) { "🎉" }, changeCount: 3)
        #expect(restore.finish(first, changeCount: 3) == nil)
        #expect(restore.finish(second, changeCount: 3) == "original")
    }

    @Test func aCopyByAnotherAppIsNeverOverwritten() {
        var restore = PasteRestore<String>()
        let ticket = restore.wrote(restore.contentsToSave(changeCount: 1) { "original" }, changeCount: 2)
        #expect(restore.finish(ticket, changeCount: 3) == nil)
    }

    @Test func aPasteAfterAnotherAppCopiedSavesThatCopy() {
        var restore = PasteRestore<String>()
        let first = restore.wrote(restore.contentsToSave(changeCount: 1) { "original" }, changeCount: 2)
        let second = restore.wrote(restore.contentsToSave(changeCount: 3) { "copied" }, changeCount: 4)
        #expect(restore.finish(first, changeCount: 4) == nil)
        #expect(restore.finish(second, changeCount: 4) == "copied")
    }

    @Test func aPasteAfterTheRestoreSavesTheRestoredContents() {
        var restore = PasteRestore<String>()
        let first = restore.wrote(restore.contentsToSave(changeCount: 1) { "original" }, changeCount: 2)
        _ = restore.finish(first, changeCount: 2)
        #expect(restore.contentsToSave(changeCount: 3) { "restored" } == "restored")
    }
}
