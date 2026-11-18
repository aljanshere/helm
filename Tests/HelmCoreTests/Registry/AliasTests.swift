import HelmCore
import Testing

struct AliasTests {
    @Test(arguments: ["cc", "my app", "x1", "2048"])
    func acceptsLowercaseLettersDigitsAndSpaces(text: String) {
        #expect(Alias(text)?.text == text)
    }

    @Test func lowercasesUppercaseInputAndTrimsTheEnds() {
        #expect(Alias("  CC Mail ")?.text == "cc mail")
    }

    @Test(arguments: ["C!", "c-c", "c.c", "çay", "a_b", "", "   ", "tab\there"])
    func refusesPunctuationOtherLettersAndBlankText(text: String) {
        #expect(Alias(text) == nil)
    }

    @Test func showsEachSpaceAsAVisibleMark() {
        #expect(Alias("my mail app")?.display == "my␣mail␣app")
        #expect(Alias("cc")?.display == "cc")
    }
}
