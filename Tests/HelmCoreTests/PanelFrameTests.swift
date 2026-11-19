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

    @Test func aSavedPlaceOpensWhereItWasDroppedOnAMovedScreen() {
        let dropped = CGRect(x: 100, y: 300, width: 750, height: 475)
        let saved = PanelFrame.offset(of: dropped, on: builtIn)
        #expect(saved == CGPoint(x: 100, y: 207))
        #expect(PanelFrame.frame(for: builtIn, visible: builtIn, saved: saved) == dropped)
        let moved = CGRect(x: -1512, y: 100, width: 1512, height: 982)
        #expect(PanelFrame.frame(for: moved, visible: moved, saved: saved) == dropped.offsetBy(dx: -1512, dy: 100))
    }

    @Test func noSavedPlaceOpensAtTheDefault() {
        #expect(PanelFrame.frame(for: builtIn, visible: builtIn, saved: nil) == PanelFrame.frame(for: builtIn))
    }

    @Test func aSavedPlaceOffASmallerScreenIsClampedIn() {
        let small = CGRect(x: 0, y: 0, width: 1280, height: 800)
        let visible = CGRect(x: 0, y: 70, width: 1280, height: 706)
        let frame = PanelFrame.frame(for: small, visible: visible, saved: CGPoint(x: 1500, y: 600))
        #expect(frame == CGRect(x: 530, y: 70, width: 750, height: 475))
    }

    @Test func clampingKeepsTheTopLeftOfAPanelLargerThanTheScreen() {
        let tiny = CGRect(x: 0, y: 0, width: 600, height: 400)
        let frame = PanelFrame.clamped(CGRect(x: 50, y: -40, width: 750, height: 475), to: tiny)
        #expect(frame.minX == 0)
        #expect(frame.maxY == 400)
    }

    @Test func aDragNearACenterLineSnapsOntoIt() {
        let near = CGRect(x: 381 + 8, y: 253 - 7, width: 750, height: 475)
        let drag = PanelFrame.dragged(near, screen: builtIn, visible: builtIn)
        #expect(drag.frame.origin == CGPoint(x: 381, y: 253.5))
        #expect(drag.onVerticalCenter && drag.onHorizontalCenter)
    }

    @Test func aDragPastTheSnapDistanceMovesFreely() {
        let far = CGRect(x: 381 + 9, y: 600, width: 750, height: 475)
        let drag = PanelFrame.dragged(far, screen: builtIn, visible: builtIn)
        #expect(drag.frame.origin == CGPoint(x: 390, y: 507))
        #expect(!drag.onVerticalCenter && !drag.onHorizontalCenter)
    }

    @Test func aDragOffTheScreenStaysFullyOnIt() {
        let visible = CGRect(x: 0, y: 70, width: 1512, height: 879)
        let offScreen = CGRect(x: -200, y: 900, width: 750, height: 475)
        let drag = PanelFrame.dragged(offScreen, screen: builtIn, visible: visible)
        #expect(drag.frame == CGRect(x: 0, y: 949 - 475, width: 750, height: 475))
    }

    @Test func pointerOffEveryScreenFallsBackToTheFirst() {
        #expect(PanelFrame.screen(under: CGPoint(x: 5000, y: 5000), in: [left, builtIn]) == left)
        #expect(PanelFrame.screen(under: .zero, in: []) == nil)
    }
}
