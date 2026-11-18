import CoreGraphics
import Testing
import HelmCore

struct RestoreFramesTests {
    private let screen = CGRect(x: 0, y: 0, width: 1600, height: 900)
    private let start = CGRect(x: 100, y: 100, width: 640, height: 480)

    @Test func restoreReturnsTheFrameBeforeTheFirstMoveOnce() {
        var frames = RestoreFrames<Int>()
        frames.moved(1, by: .leftHalf, from: start)
        frames.moved(1, by: .maximize, from: CGRect(x: 0, y: 0, width: 800, height: 900))
        #expect(frames.target(of: .restore, window: 1, current: screen, screens: [screen]) == start)

        frames.moved(1, by: .restore, from: screen)
        #expect(frames.target(of: .restore, window: 1, current: start, screens: [screen]) == nil)
    }

    @Test func aMoveThatFailedLeavesNothingToRestore() {
        let frames = RestoreFrames<Int>()
        let target = frames.target(of: .leftHalf, window: 1, current: start, screens: [screen])
        #expect(target == CGRect(x: 0, y: 0, width: 800, height: 900))
        #expect(frames.target(of: .restore, window: 1, current: start, screens: [screen]) == nil)
    }

    @Test func aClosedWindowForgetsItsFrame() {
        var frames = RestoreFrames<Int>()
        frames.moved(1, by: .leftHalf, from: start)
        frames.moved(2, by: .leftHalf, from: start)
        frames.forget { $0 == 1 }
        #expect(frames.target(of: .restore, window: 1, current: screen, screens: [screen]) == nil)
        #expect(frames.target(of: .restore, window: 2, current: screen, screens: [screen]) == start)
    }

    @Test func checkingClosedWindowsNeverAsksAboutAnotherApp() {
        var frames = RestoreFrames<Int>()
        for window in [1, 20, 21] { frames.moved(window, by: .leftHalf, from: start) }
        var asked: [Int] = []
        frames.forget(windowsOf: { $0 < 10 }, where: { asked.append($0); return true })
        #expect(asked == [1])
        #expect(frames.target(of: .restore, window: 1, current: screen, screens: [screen]) == nil)
        #expect(frames.target(of: .restore, window: 20, current: screen, screens: [screen]) == start)
    }
}
