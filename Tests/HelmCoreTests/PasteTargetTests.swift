import HelmCore
import Testing

struct PasteTargetTests {
    private final class Window {}

    @Test func aKeyHelmWindowWinsOverTheFrontmostApp() {
        let note = Window()
        let target = PasteTarget<Window, String>(keyWindow: note, otherApp: "TextEdit")
        #expect(target?.hasKeys(keyWindow: note) { _ in false } == true)
        #expect(target?.hasKeys(keyWindow: nil) { _ in true } == false)
    }

    @Test func anAppGetsKeysOnlyWhileNoHelmWindowHoldsKey() {
        let target = PasteTarget<Window, String>(keyWindow: nil, otherApp: "TextEdit")
        #expect(target?.hasKeys(keyWindow: Window()) { $0 == "TextEdit" } == false)
        #expect(target?.hasKeys(keyWindow: nil) { $0 == "TextEdit" } == true)
        #expect(target?.hasKeys(keyWindow: nil) { _ in false } == false)
    }

    @Test func noTargetWithoutAKeyWindowOrAnotherApp() {
        #expect(PasteTarget<Window, String>(keyWindow: nil, otherApp: nil) == nil)
    }
}
