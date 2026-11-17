import CoreGraphics
import Testing
import HelmCore

struct PanelFrameTests {
    private let builtIn = CGRect(x: 0, y: 0, width: 1512, height: 982)
    private let left = CGRect(x: -1920, y: 0, width: 1920, height: 1080)
    private let above = CGRect(x: 0, y: 982, width: 1920, height: 1080)

    private func topGap(_ frame: CGRect, on screen: CGRect) -> CGFloat {
        screen.maxY - frame.maxY
    }

    @Test func builtInNotchScreen() {
        let frame = PanelFrame.frame(for: builtIn)
        #expect(frame == CGRect(x: 381, y: 982 - 137 - 475, width: 750, height: 475))
        #expect(topGap(frame, on: builtIn) == 137)
    }

    @Test func fullHDScreen() {
        let screen = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let frame = PanelFrame.frame(for: screen)
        #expect(frame == CGRect(x: 585, y: 1080 - 163 - 475, width: 750, height: 475))
    }

    @Test func shortScreenUsesTheFortySixPercentRule() {
        let screen = CGRect(x: 0, y: 0, width: 1280, height: 800)
        let frame = PanelFrame.frame(for: screen)
        #expect(topGap(frame, on: screen) == 150)
        #expect(frame.minX == 265)
    }

    @Test func ruleSwitchesAt855Points() {
        #expect(topGap(PanelFrame.frame(for: CGRect(x: 0, y: 0, width: 1512, height: 854)),
                       on: CGRect(x: 0, y: 0, width: 1512, height: 854)) == 174)
        #expect(topGap(PanelFrame.frame(for: CGRect(x: 0, y: 0, width: 1512, height: 855)),
                       on: CGRect(x: 0, y: 0, width: 1512, height: 855)) == 103)
    }

    @Test func screenWithNegativeOrigin() {
        #expect(PanelFrame.frame(for: left) == CGRect(x: -1335, y: 1080 - 163 - 475, width: 750, height: 475))
        let lowered = CGRect(x: -1920, y: -300, width: 1920, height: 1080)
        #expect(PanelFrame.frame(for: lowered) == CGRect(x: -1335, y: 780 - 163 - 475, width: 750, height: 475))
    }

    @Test func picksTheScreenUnderThePointer() {
        let screens = [builtIn, left, above]
        #expect(PanelFrame.screen(under: CGPoint(x: 100, y: 100), in: screens) == builtIn)
        #expect(PanelFrame.screen(under: CGPoint(x: -10, y: 500), in: screens) == left)
        #expect(PanelFrame.screen(under: CGPoint(x: 1700, y: 1500), in: screens) == above)
    }

    @Test func sharedEdgesFollowNSMouseInRect() {
        let screens = [left, builtIn, above]
        #expect(PanelFrame.screen(under: CGPoint(x: 0, y: 500), in: screens) == builtIn)
        #expect(PanelFrame.screen(under: CGPoint(x: 500, y: 982), in: screens) == builtIn)
        #expect(PanelFrame.screen(under: CGPoint(x: 500, y: 982.5), in: screens) == above)
    }

    @Test func pointerOffEveryScreenFallsBackToTheFirst() {
        #expect(PanelFrame.screen(under: CGPoint(x: 5000, y: 5000), in: [left, builtIn]) == left)
        #expect(PanelFrame.screen(under: .zero, in: []) == nil)
    }
}
