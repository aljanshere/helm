import CoreGraphics
import HelmCore
import Testing

struct WindowExtrasTests {
    private let visible = CGRect(x: 0, y: 0, width: 1512, height: 950)

    @Test func repeatingAHalfCyclesHalfTwoThirdsAndOneThird() throws {
        let cycling = WindowSettings(cycling: .sizes)
        var window = CGRect(x: 100, y: 100, width: 800, height: 600)
        var widths: [CGFloat] = []
        for _ in 0..<4 {
            window = try #require(WindowCommand.leftHalf.frame(window: window, screens: [visible], settings: cycling))
            widths.append(window.width)
        }
        #expect(widths == [756, 1008, 504, 756])
        let half = CGRect(x: 756, y: 0, width: 756, height: 950)
        #expect(WindowCommand.rightHalf.frame(window: half, screens: [visible]) == half)
    }

    @Test func aWindowThatKeptAPointLessStillCycles() {
        let screen = CGRect(x: 0, y: 0, width: 1600, height: 888)
        let landed = CGRect(x: 0, y: 1, width: 1600, height: 443)
        let next = WindowCommand.bottomHalf.frame(
            window: landed, screens: [screen], settings: WindowSettings(cycling: .sizes)
        )
        #expect(next == CGRect(x: 0, y: 0, width: 1600, height: 592))
    }

    @Test func gapsSeparateTilesAndKeepThemOffTheScreenEdges() {
        let screen = CGRect(x: 0, y: 0, width: 1600, height: 900)
        let gaps = WindowSettings(windowGap: 8, screenGap: 16)
        let frame = { (command: WindowCommand) in command.frame(window: screen, screens: [screen], settings: gaps) }
        #expect(frame(.leftHalf) == CGRect(x: 16, y: 16, width: 780, height: 868))
        #expect(frame(.rightHalf) == CGRect(x: 804, y: 16, width: 780, height: 868))
        #expect(frame(.topRightQuarter) == CGRect(x: 804, y: 454, width: 780, height: 430))
        #expect(frame(.maximize) == CGRect(x: 16, y: 16, width: 1568, height: 868))
    }

    @Test func resizeWindowKeepsTheTopLeftCorner() {
        let window = CGRect(x: 100, y: 200, width: 800, height: 600)
        let resized = WindowCommand.resized(window, width: "1200", height: " 500 ")
        #expect(resized == CGRect(x: 100, y: 300, width: 1200, height: 500))
        #expect(WindowCommand.resized(window, width: "wide", height: "500") == nil)
        #expect(WindowCommand.resized(window, width: "0", height: "500") == nil)
        for bad in ["inf", "1e400", "nan", "-inf"] {
            #expect(WindowCommand.resized(window, width: bad, height: "500") == nil, "\(bad)")
            #expect(WindowCommand.moved(window, to: "\(bad),50", screens: [window]) == nil, "\(bad)")
        }
    }

    @Test func moveWindowCountsFromTheTopLeftOfItsScreen() {
        let screen = CGRect(x: 0, y: 0, width: 1600, height: 900)
        let window = CGRect(x: 300, y: 200, width: 800, height: 600)
        let moved = WindowCommand.moved(window, to: "100,50", screens: [screen])
        #expect(moved == CGRect(x: 100, y: 250, width: 800, height: 600))
        #expect(WindowCommand.moved(window, to: "100, 50", screens: [screen])?.origin == CGPoint(x: 100, y: 250))
        #expect(WindowCommand.moved(window, to: "100", screens: [screen]) == nil)
    }
}
