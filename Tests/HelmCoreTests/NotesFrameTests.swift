import CoreGraphics
import Testing
import HelmCore

struct NotesFrameTests {
    /// The built-in screen with a 33 pt menu bar and a 70 pt Dock.
    private let builtIn = NotesFrame.Screen(
        frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
        visible: CGRect(x: 0, y: 70, width: 1512, height: 879)
    )
    private let left = NotesFrame.Screen(
        frame: CGRect(x: -1920, y: -200, width: 1920, height: 1080),
        visible: CGRect(x: -1920, y: -200, width: 1920, height: 1055)
    )
    private let right = NotesFrame.Screen(
        frame: CGRect(x: 1512, y: 100, width: 2560, height: 1440),
        visible: CGRect(x: 1512, y: 100, width: 2560, height: 1415)
    )
    private let above = NotesFrame.Screen(
        frame: CGRect(x: -300, y: 982, width: 1280, height: 800),
        visible: CGRect(x: -300, y: 982, width: 1280, height: 775)
    )
    private var screens: [NotesFrame.Screen] { [builtIn, left, right, above] }

    /// A 460 × 580 window whose top-left sits a quarter across and a tenth down the built-in visible frame.
    private let onBuiltIn = CGRect(x: 378, y: 949 - 87.9 - 580, width: 460, height: 580)

    @Test func aFrameOnTheActiveScreenStays() {
        #expect(NotesFrame.placed(onBuiltIn, active: builtIn, screens: screens) == onBuiltIn)
    }

    @Test func movesToTheSameRelativePlaceOnAScreenToTheLeft() {
        let frame = NotesFrame.placed(onBuiltIn, active: left, screens: screens)
        #expect(frame.size == onBuiltIn.size)
        #expect(abs(frame.minX - (-1920 + 0.25 * 1920)) < 0.001)
        #expect(abs(frame.maxY - (855 - 0.1 * 1055)) < 0.001)
    }

    @Test func movesToTheSameRelativePlaceOnABiggerScreenToTheRight() {
        let frame = NotesFrame.placed(onBuiltIn, active: right, screens: screens)
        #expect(frame.size == onBuiltIn.size)
        #expect(abs(frame.minX - (1512 + 0.25 * 2560)) < 0.001)
        #expect(abs(frame.maxY - (1515 - 0.1 * 1415)) < 0.001)
    }

    @Test func movesBackFromAScreenAbove() {
        let saved = CGRect(x: -300 + 640, y: 1757 - 155 - 300, width: 400, height: 300)
        let frame = NotesFrame.placed(saved, active: builtIn, screens: screens)
        #expect(frame.size == saved.size)
        #expect(abs(frame.minX - 756) < 0.001)
        #expect(abs(frame.maxY - (949 - 175.8)) < 0.001)
    }

    @Test func aFrameBiggerThanTheNewScreenShrinksToFit() {
        let tall = CGRect(x: 1612, y: 115, width: 1400, height: 1300)
        let frame = NotesFrame.placed(tall, active: above, screens: screens)
        #expect(frame.size == CGSize(width: 1280, height: 775))
        #expect(frame == above.visible)
    }

    @Test func aFrameOnTheRightEdgeStaysInsideTheNewVisibleFrame() {
        let nearRight = CGRect(x: 3600, y: 300, width: 460, height: 580)
        let frame = NotesFrame.placed(nearRight, active: above, screens: screens)
        #expect(frame.maxX == above.visible.maxX)
        #expect(above.visible.contains(frame))
    }

    @Test func aFramePartlyOffItsScreenIsClampedIntoTheNewOne() {
        let hanging = CGRect(x: -200, y: 300, width: 460, height: 580)
        let frame = NotesFrame.placed(hanging, active: right, screens: screens)
        #expect(frame.minX == right.visible.minX)
        #expect(right.visible.contains(frame))
    }

    @Test func aFrameOnAScreenThatIsGoneIsCenteredOnTheActiveScreen() {
        let gone = CGRect(x: 5000, y: 5000, width: 460, height: 580)
        let frame = NotesFrame.placed(gone, active: builtIn, screens: [builtIn])
        #expect(frame == CGRect(x: 526, y: 219.5, width: 460, height: 580))
    }

    @Test func theScreenHoldingMostOfTheFrameCountsAsItsScreen() {
        let mostlyOnBuiltIn = CGRect(x: 1200, y: 300, width: 460, height: 580)
        #expect(NotesFrame.placed(mostlyOnBuiltIn, active: builtIn, screens: screens) == mostlyOnBuiltIn)
    }
}
