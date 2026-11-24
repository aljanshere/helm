import CoreGraphics
import HelmCore
import Testing

/// Visible frames of a wide display on the left, the laptop at the origin, a larger display on the right, and one
/// arranged above the laptop.
struct WindowDisplayCyclingTests {
    private let left = CGRect(x: -1920, y: 0, width: 1920, height: 1055)
    private let laptop = CGRect(x: 0, y: 0, width: 1512, height: 944)
    private let right = CGRect(x: 1512, y: 0, width: 2560, height: 1415)
    private let above = CGRect(x: 0, y: 982, width: 1920, height: 1055)
    private let displays = WindowSettings(cycling: .displays)

    private func presses(
        _ command: WindowCommand, _ count: Int, from window: CGRect, screens: [CGRect], settings: WindowSettings
    ) -> [CGRect?] {
        var frames: [CGRect?] = []
        var current: CGRect? = window
        for _ in 0..<count {
            guard let window = current else { break }
            current = command.frame(window: window, screens: screens, settings: settings)
            frames.append(current)
        }
        return frames
    }

    @Test func leftHalfTwiceEndsOnTheRightHalfOfTheLeftDisplay() {
        let window = CGRect(x: 200, y: 100, width: 800, height: 600)
        let frames = presses(.leftHalf, 2, from: window, screens: [left, laptop], settings: displays)
        #expect(frames == [
            CGRect(x: 0, y: 0, width: 756, height: 944), CGRect(x: -960, y: 0, width: 960, height: 1055)
        ])
    }

    @Test func repeatedPressesWalkHalfByHalfAndStopOnTheLastDisplay() {
        let screens = [laptop, right, left]
        let window = CGRect(x: 2000, y: 200, width: 900, height: 700)
        #expect(presses(.leftHalf, 6, from: window, screens: screens, settings: displays) == [
            CGRect(x: 1512, y: 0, width: 1280, height: 1415),
            CGRect(x: 756, y: 0, width: 756, height: 944),
            CGRect(x: 0, y: 0, width: 756, height: 944),
            CGRect(x: -960, y: 0, width: 960, height: 1055),
            CGRect(x: -1920, y: 0, width: 960, height: 1055),
            nil
        ])
        let rightHalfOfLaptop = CGRect(x: 756, y: 0, width: 756, height: 944)
        #expect(presses(.rightHalf, 3, from: rightHalfOfLaptop, screens: screens, settings: displays) == [
            CGRect(x: 1512, y: 0, width: 1280, height: 1415),
            CGRect(x: 2792, y: 0, width: 1280, height: 1415),
            nil
        ])
    }

    @Test func aPressOnTheLastDisplayLeavesTheFrameUnchanged() {
        let leftHalfOfLeft = CGRect(x: -1920, y: 0, width: 960, height: 1055)
        #expect(
            WindowCommand.leftHalf.frame(window: leftHalfOfLeft, screens: [left, laptop], settings: displays) == nil
        )
        let leftHalfOfLaptop = CGRect(x: 0, y: 0, width: 756, height: 944)
        #expect(WindowCommand.leftHalf.frame(window: leftHalfOfLaptop, screens: [laptop], settings: displays) == nil)
    }

    @Test func aDisplayArrangedAboveIsNotBeside() {
        let leftHalfOfLaptop = CGRect(x: 0, y: 0, width: 756, height: 944)
        #expect(
            WindowCommand.leftHalf.frame(window: leftHalfOfLaptop, screens: [laptop, above], settings: displays) == nil
        )
        let rightHalfOfAbove = CGRect(x: 960, y: 982, width: 960, height: 1055)
        #expect(
            WindowCommand.rightHalf.frame(window: rightHalfOfAbove, screens: [laptop, above], settings: displays) == nil
        )
        let rightHalfOfLaptop = CGRect(x: 756, y: 0, width: 756, height: 944)
        let next = WindowCommand.rightHalf.frame(
            window: rightHalfOfLaptop, screens: [laptop, above, right], settings: displays
        )
        #expect(next == CGRect(x: 1512, y: 0, width: 1280, height: 1415))
    }

    @Test func aHandMoveBetweenPressesStartsOver() {
        let movedByHand = CGRect(x: 40, y: 0, width: 756, height: 944)
        let frame = WindowCommand.leftHalf.frame(window: movedByHand, screens: [left, laptop], settings: displays)
        #expect(frame == CGRect(x: 0, y: 0, width: 756, height: 944))
    }

    @Test func gapsApplyOnTheNewDisplay() {
        let gaps = WindowSettings(windowGap: 8, screenGap: 16, cycling: .displays)
        let window = CGRect(x: 200, y: 100, width: 800, height: 600)
        let frames = presses(.leftHalf, 2, from: window, screens: [left, laptop], settings: gaps)
        #expect(frames == [
            CGRect(x: 16, y: 16, width: 736, height: 912), CGRect(x: -956, y: 16, width: 940, height: 1023)
        ])
    }

    @Test func sizeCyclingStaysTheSameWithTwoDisplays() {
        let sizes = WindowSettings(cycling: .sizes)
        let window = CGRect(x: 200, y: 100, width: 800, height: 600)
        let widths = presses(.leftHalf, 4, from: window, screens: [left, laptop], settings: sizes).map { $0?.width }
        #expect(widths == [756, 1008, 504, 756])
    }

    @Test func otherHalvesKeepTheirFrame() {
        let topHalf = CGRect(x: 0, y: 472, width: 1512, height: 472)
        #expect(WindowCommand.topHalf.frame(window: topHalf, screens: [laptop, above], settings: displays) == topHalf)
    }

    @Test func movingToTheNextDisplayIsTheDefault() {
        #expect(SettingKey<WindowCycling>.windowCycling.defaultValue == .displays)
    }
}
