import HelmctlKit
import Testing

struct DrawnCaretTests {
    private let width = 40
    private let rows = 30

    /// A dark field with a bright caret in column 4 and dimmer text in columns 8 to 30.
    private func capture(caret: Range<Int>?, text: Range<Int>?) -> [UInt8] {
        var luma = [UInt8](repeating: 30, count: width * rows)
        for row in caret ?? 0..<0 { luma[row * width + 4] = 250 }
        for row in text ?? 0..<0 {
            for column in stride(from: 8, to: 30, by: 3) { luma[row * width + column] = 120 }
        }
        return luma
    }

    private func reading(_ luma: [UInt8]) -> DrawnCaret? {
        DrawnCaret(luma: luma, width: width, caretColumns: 2..<7, minimumRows: 12, textColumns: 7..<40)
    }

    @Test func aCaretCenteredOnTheTextReadsNoOffset() {
        let drawn = reading(capture(caret: 6..<22, text: 9..<19))
        #expect(drawn?.caret == 6..<22)
        #expect(drawn?.text == 9..<19)
        #expect(drawn?.offset == 0)
    }

    @Test func aCaretAboveTheTextReadsANegativeOffset() {
        #expect(reading(capture(caret: 2..<18, text: 12..<24))?.offset == -8)
    }

    @Test func aDescenderDoesNotMoveTheText() {
        var luma = capture(caret: 6..<22, text: 9..<19)
        for row in 19..<23 { luma[row * width + 11] = 120 }
        #expect(reading(luma)?.text == 9..<19)
    }

    @Test func theTextIsTheLineNearestTheCaret() {
        var luma = capture(caret: 6..<22, text: 9..<19)
        for row in 23..<28 {
            for column in stride(from: 8, to: 30, by: 3) { luma[row * width + column] = 120 }
        }
        #expect(reading(luma)?.text == 9..<19)
    }

    @Test func dimTextUnderTheCaretDoesNotLengthenIt() {
        var luma = capture(caret: 6..<22, text: 9..<19)
        for row in 22..<28 { luma[row * width + 4] = 120 }
        #expect(reading(luma)?.caret == 6..<22)
    }

    @Test func aCaretThatBlinkedOffReadsNothing() {
        var luma = capture(caret: nil, text: 9..<19)
        for row in 9..<19 { luma[row * width + 4] = 120 }
        #expect(reading(luma) == nil)
    }

    @Test func aFieldWithNoTextReadsNothing() {
        #expect(reading(capture(caret: 6..<22, text: nil)) == nil)
    }
}
