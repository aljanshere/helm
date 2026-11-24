import CoreGraphics
import Testing
import HelmCore

/// Restore remembers its frame, and the others take arguments or change state instead of the frame.
private let framelessCommands: Set<WindowCommand> = [
    .restore, .toggleFullscreen, .minimize, .minimizeOnDisplay, .resizeWindow, .moveWindow
]
private let unshapedCommands = framelessCommands.union([.nextDisplay, .previousDisplay])

struct WindowCommandTests {
    private let builtIn = CGRect(x: 0, y: 0, width: 1512, height: 982)
    private let right = CGRect(x: 1512, y: 738, width: 1920, height: 1080)
    private let aboveLeft = CGRect(x: -408, y: 982, width: 1920, height: 1080)
    private var threeScreens: [CGRect] { [builtIn, aboveLeft, right] }

    /// `expected` covers every command that is not a tile, a display move, or frameless. Tiles are covered by
    /// `everyTileIsTheFractionOfTheScreenItNames`.
    private func expectFrames(_ expected: [WindowCommand: CGRect], window: CGRect, screen: CGRect) {
        let shaped = WindowCommand.allCases.filter { $0.tile == nil && !unshapedCommands.contains($0) }
        #expect(Set(shaped).isSubset(of: expected.keys))
        for (command, frame) in expected {
            #expect(command.frame(window: window, screens: [screen]) == frame, "\(command)")
        }
    }

    @Test func everyCommandOnTheBuiltInVisibleFrame() {
        let visible = CGRect(x: 0, y: 0, width: 1512, height: 950)
        expectFrames([
            .leftHalf: CGRect(x: 0, y: 0, width: 756, height: 950),
            .rightHalf: CGRect(x: 756, y: 0, width: 756, height: 950),
            .topHalf: CGRect(x: 0, y: 475, width: 1512, height: 475),
            .bottomHalf: CGRect(x: 0, y: 0, width: 1512, height: 475),
            .firstThird: CGRect(x: 0, y: 0, width: 504, height: 950),
            .centerThird: CGRect(x: 504, y: 0, width: 504, height: 950),
            .lastThird: CGRect(x: 1008, y: 0, width: 504, height: 950),
            .firstTwoThirds: CGRect(x: 0, y: 0, width: 1008, height: 950),
            .lastTwoThirds: CGRect(x: 504, y: 0, width: 1008, height: 950),
            .topLeftQuarter: CGRect(x: 0, y: 475, width: 756, height: 475),
            .topRightQuarter: CGRect(x: 756, y: 475, width: 756, height: 475),
            .bottomLeftQuarter: CGRect(x: 0, y: 0, width: 756, height: 475),
            .bottomRightQuarter: CGRect(x: 756, y: 0, width: 756, height: 475),
            .maximize: visible,
            .center: CGRect(x: 356, y: 175, width: 800, height: 600),
            .reasonableSize: CGRect(x: 303, y: 190, width: 907, height: 570),
            .almostMaximize: CGRect(x: 76, y: 48, width: 1361, height: 855),
            .maximizeHeight: CGRect(x: 100, y: 0, width: 800, height: 950),
            .maximizeWidth: CGRect(x: 0, y: 100, width: 1512, height: 600),
            .makeLarger: CGRect(x: 84, y: 84, width: 832, height: 632),
            .makeSmaller: CGRect(x: 116, y: 116, width: 768, height: 568),
            .moveLeft: CGRect(x: 0, y: 100, width: 800, height: 600),
            .moveRight: CGRect(x: 712, y: 100, width: 800, height: 600),
            .moveUp: CGRect(x: 100, y: 350, width: 800, height: 600),
            .moveDown: CGRect(x: 100, y: 0, width: 800, height: 600)
        ], window: CGRect(x: 100, y: 100, width: 800, height: 600), screen: visible)
    }

    @Test func everyCommandOnAnOffsetFullHDVisibleFrame() {
        let visible = CGRect(x: 1512, y: 738, width: 1920, height: 1055)
        expectFrames([
            .leftHalf: CGRect(x: 1512, y: 738, width: 960, height: 1055),
            .rightHalf: CGRect(x: 2472, y: 738, width: 960, height: 1055),
            .topHalf: CGRect(x: 1512, y: 1266, width: 1920, height: 527),
            .bottomHalf: CGRect(x: 1512, y: 738, width: 1920, height: 528),
            .firstThird: CGRect(x: 1512, y: 738, width: 640, height: 1055),
            .centerThird: CGRect(x: 2152, y: 738, width: 640, height: 1055),
            .lastThird: CGRect(x: 2792, y: 738, width: 640, height: 1055),
            .firstTwoThirds: CGRect(x: 1512, y: 738, width: 1280, height: 1055),
            .lastTwoThirds: CGRect(x: 2152, y: 738, width: 1280, height: 1055),
            .topLeftQuarter: CGRect(x: 1512, y: 1266, width: 960, height: 527),
            .topRightQuarter: CGRect(x: 2472, y: 1266, width: 960, height: 527),
            .bottomLeftQuarter: CGRect(x: 1512, y: 738, width: 960, height: 528),
            .bottomRightQuarter: CGRect(x: 2472, y: 738, width: 960, height: 528),
            .maximize: visible,
            .center: CGRect(x: 2122, y: 1016, width: 700, height: 500),
            .reasonableSize: CGRect(x: 1960, y: 949, width: 1025, height: 633),
            .almostMaximize: CGRect(x: 1608, y: 791, width: 1728, height: 950),
            .maximizeHeight: CGRect(x: 1600, y: 738, width: 700, height: 1055),
            .maximizeWidth: CGRect(x: 1512, y: 800, width: 1920, height: 500),
            .makeLarger: CGRect(x: 1584, y: 784, width: 732, height: 532),
            .makeSmaller: CGRect(x: 1616, y: 816, width: 668, height: 468),
            .moveLeft: CGRect(x: 1512, y: 800, width: 700, height: 500),
            .moveRight: CGRect(x: 2732, y: 800, width: 700, height: 500),
            .moveUp: CGRect(x: 1600, y: 1293, width: 700, height: 500),
            .moveDown: CGRect(x: 1600, y: 738, width: 700, height: 500)
        ], window: CGRect(x: 1600, y: 800, width: 700, height: 500), screen: visible)
    }

    /// The frames each command gave a TextEdit window in a 1600 by 1000 VM whose visible frame is (0, 82, 1600, 888),
    /// read through Accessibility and flipped to Cocoa. Each started from Reasonable Size,
    /// (320, 260, 960, 532). Two readings differ by one point: TextEdit lands at 887 for a full 888 height, and a
    /// center sixth read 533 wide where Helm keeps shared edges and gives it 534.
    @Test func newCommandsMatchFramesMeasuredLive() {
        let visible = CGRect(x: 0, y: 82, width: 1600, height: 888)
        let reasonable = CGRect(x: 320, y: 260, width: 960, height: 532)
        let measured: [WindowCommand: CGRect] = [
            .centerHalf: CGRect(x: 400, y: 82, width: 800, height: 888),
            .topThird: CGRect(x: 0, y: 674, width: 1600, height: 296),
            .middleThird: CGRect(x: 0, y: 378, width: 1600, height: 296),
            .centerTwoThirds: CGRect(x: 267, y: 82, width: 1066, height: 888),
            .topCenterTwoThirds: CGRect(x: 267, y: 378, width: 1066, height: 592),
            .bottomCenterTwoThirds: CGRect(x: 267, y: 82, width: 1066, height: 592),
            .secondFourth: CGRect(x: 400, y: 82, width: 400, height: 888),
            .firstThreeFourths: CGRect(x: 0, y: 82, width: 1200, height: 888),
            .centerThreeFourths: CGRect(x: 200, y: 82, width: 1200, height: 888),
            .topFirstFourth: CGRect(x: 0, y: 748, width: 1600, height: 222),
            .topThreeFourths: CGRect(x: 0, y: 304, width: 1600, height: 666),
            .topCenterSixth: CGRect(x: 533, y: 526, width: 534, height: 444),
            .bottomRightSixth: CGRect(x: 1067, y: 82, width: 533, height: 444),
            .almostMaximize: CGRect(x: 80, y: 127, width: 1440, height: 799),
            .maximizeHeight: CGRect(x: 320, y: 82, width: 960, height: 888),
            .maximizeWidth: CGRect(x: 0, y: 260, width: 1600, height: 532),
            .makeLarger: CGRect(x: 304, y: 244, width: 992, height: 564),
            .makeSmaller: CGRect(x: 336, y: 276, width: 928, height: 500),
            .moveLeft: CGRect(x: 0, y: 260, width: 960, height: 532),
            .moveDown: CGRect(x: 320, y: 82, width: 960, height: 532)
        ]
        for (command, frame) in measured {
            #expect(command.frame(window: reasonable, screens: [visible]) == frame, "\(command)")
        }
    }

    @Test func everyTileIsTheFractionOfTheScreenItNames() {
        let visible = CGRect(x: 0, y: 0, width: 1200, height: 600)
        let tiles = WindowCommand.allCases.compactMap { command in command.tile.map { (command, $0) } }
        #expect(tiles.count == 41)
        for (command, tile) in tiles {
            let expected = CGRect(
                x: (tile.minX * 1200).rounded(), y: (tile.minY * 600).rounded(),
                width: (tile.width * 1200).rounded(), height: (tile.height * 600).rounded()
            )
            #expect(command.frame(window: .zero, screens: [visible]) == expected, "\(command)")
        }
        #expect(WindowCommand.leftHalf.tile == CGRect(x: 0, y: 0, width: 0.5, height: 1))
        #expect(WindowCommand.topRightQuarter.tile == CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5))
    }

    @Test func eachFamilyCoversTheScreenOnceInReadingOrder() throws {
        let visible = CGRect(x: 0, y: 0, width: 1511, height: 1001)
        let families: [[WindowCommand]] = [
            [.topThird, .middleThird, .bottomThird],
            [.firstFourth, .secondFourth, .thirdFourth, .lastFourth],
            [.topFirstFourth, .topSecondFourth, .topThirdFourth, .topLastFourth],
            [.topLeftSixth, .topCenterSixth, .topRightSixth, .bottomLeftSixth, .bottomCenterSixth, .bottomRightSixth]
        ]
        for family in families {
            let frames = try family.map { try #require($0.frame(window: .zero, screens: [visible])) }
            #expect(frames.map { $0.width * $0.height }.reduce(0, +) == visible.width * visible.height, "\(family)")
            for (index, frame) in frames.enumerated() {
                for other in frames[(index + 1)...] { #expect(!frame.intersects(other), "\(family)") }
            }
            let readingOrder = frames.sorted { ($0.maxY, -$0.minX) > ($1.maxY, -$1.minX) }
            #expect(frames == readingOrder, "\(family)")
        }
    }

    @Test func moveAndResizeStayInsideTheVisibleFrame() {
        let visible = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let large = CGRect(x: -50, y: 10, width: 990, height: 900)
        #expect(WindowCommand.makeLarger.frame(window: large, screens: [visible]) == visible)
        let pushed = WindowCommand.moveRight.frame(window: large, screens: [visible])
        #expect(pushed == CGRect(x: 10, y: 0, width: 990, height: 800))
    }

    /// Make Smaller stops at a quarter of each side of the visible frame, around the window's center, and grows a
    /// side that is already smaller. Measured on TextEdit in a VM whose visible frame is 1600 by 887.
    @Test func makeSmallerStopsAtAQuarterOfTheScreen() {
        let visible = CGRect(x: 0, y: 0, width: 1600, height: 887)
        let titleBarOnly = CGRect(x: 688, y: 417, width: 224, height: 53)
        let floor = CGRect(x: 600, y: 333, width: 400, height: 222)
        #expect(WindowCommand.makeSmaller.frame(window: titleBarOnly, screens: [visible]) == floor)
        #expect(WindowCommand.makeSmaller.frame(window: floor, screens: [visible]) == floor)
        var window = CGRect(x: 320, y: 177, width: 960, height: 533)
        for _ in 0..<30 {
            window = WindowCommand.makeSmaller.frame(window: window, screens: [visible]) ?? .null
        }
        #expect(window.size == floor.size)
        let wideAndShort = CGRect(x: 0, y: 0, width: 1600, height: 222)
        let shrunk = WindowCommand.makeSmaller.frame(window: wideAndShort, screens: [visible])
        #expect(shrunk == CGRect(x: 16, y: 0, width: 1568, height: 222))
    }

    @Test func aWindowThatKeptAWiderSizeStaysOnAnEdgeTilesEdge() {
        let visible = CGRect(x: 0, y: 30, width: 1600, height: 887)
        let lastFourth = CGRect(x: 1200, y: 30, width: 400, height: 887)
        let landed = CGRect(x: 1200, y: 30, width: 574, height: 887)
        let shifted = CGRect(x: 1026, y: 30, width: 574, height: 887)
        #expect(WindowCommand.placed(landed, given: lastFourth, screens: [visible]) == shifted)
        let firstFourth = CGRect(x: 0, y: 30, width: 400, height: 887)
        let atStart = CGRect(x: 0, y: 30, width: 574, height: 887)
        #expect(WindowCommand.placed(atStart, given: firstFourth, screens: [visible]) == atStart)
    }

    @Test func reasonableSizeCapsBothSides() {
        let visible = CGRect(x: 0, y: 0, width: 3000, height: 1600)
        let frame = WindowCommand.reasonableSize.frame(window: .zero, screens: [visible])
        #expect(frame == CGRect(x: 988, y: 350, width: 1025, height: 900))
    }

    @Test func oddSizesTileWithoutGapsOrOverlap() throws {
        let visible = CGRect(x: -409, y: 0, width: 1511, height: 1001)
        let window = CGRect(x: 0, y: 0, width: 100, height: 100)
        let frame = { (command: WindowCommand) in try #require(command.frame(window: window, screens: [visible])) }

        #expect(try frame(.leftHalf) == CGRect(x: -409, y: 0, width: 756, height: 1001))
        #expect(try frame(.rightHalf) == CGRect(x: 347, y: 0, width: 755, height: 1001))
        #expect(try frame(.topHalf) == CGRect(x: -409, y: 501, width: 1511, height: 500))
        #expect(try frame(.bottomHalf) == CGRect(x: -409, y: 0, width: 1511, height: 501))

        let thirds = try [frame(.firstThird), frame(.centerThird), frame(.lastThird)]
        #expect(thirds.map(\.width) == [504, 503, 504])
        #expect(thirds[0].minX == visible.minX && thirds[2].maxX == visible.maxX)
        #expect(thirds[0].maxX == thirds[1].minX && thirds[1].maxX == thirds[2].minX)
        #expect(try frame(.firstTwoThirds).maxX == thirds[1].maxX)
        #expect(try frame(.lastTwoThirds).minX == thirds[1].minX)
    }

    @Test func negativeOriginRoundsLikeOriginAtZero() throws {
        let shifted = CGRect(x: -1409, y: -1301, width: 1511, height: 1001)
        let atZero = CGRect(x: 0, y: 0, width: 1511, height: 1001)
        for command in WindowCommand.allCases where !framelessCommands.contains(command) {
            let window = CGRect(x: 10, y: 10, width: 333, height: 211)
            let moved = try #require(command.frame(window: window.offsetBy(dx: -1409, dy: -1301), screens: [shifted]))
            let reference = try #require(command.frame(window: window, screens: [atZero]))
            #expect(moved == reference.offsetBy(dx: -1409, dy: -1301), "\(command)")
        }
    }

    @Test func nextDisplayCyclesLeftToRightAcrossThreeScreens() {
        let onBuiltIn = CGRect(x: 0, y: 0, width: 756, height: 982)
        let onRight = CGRect(x: 1512, y: 738, width: 960, height: 1080)
        let onAboveLeft = CGRect(x: -408, y: 982, width: 960, height: 1080)
        #expect(WindowCommand.nextDisplay.frame(window: onAboveLeft, screens: threeScreens) == onBuiltIn)
        #expect(WindowCommand.nextDisplay.frame(window: onBuiltIn, screens: threeScreens) == onRight)
        #expect(WindowCommand.nextDisplay.frame(window: onRight, screens: threeScreens) == onAboveLeft)
    }

    @Test func previousDisplayCyclesTheOtherWay() {
        let onBuiltIn = CGRect(x: 0, y: 0, width: 756, height: 982)
        let onRight = CGRect(x: 1512, y: 738, width: 960, height: 1080)
        let onAboveLeft = CGRect(x: -408, y: 982, width: 960, height: 1080)
        #expect(WindowCommand.previousDisplay.frame(window: onBuiltIn, screens: threeScreens) == onAboveLeft)
        #expect(WindowCommand.previousDisplay.frame(window: onAboveLeft, screens: threeScreens) == onRight)
        #expect(WindowCommand.previousDisplay.frame(window: onRight, screens: threeScreens) == onBuiltIn)
    }

    @Test func nextDisplayScalesAFreeFrameToTheLargerScreen() {
        let window = CGRect(x: 100, y: 200, width: 800, height: 600)
        let frame = WindowCommand.nextDisplay.frame(window: window, screens: threeScreens)
        #expect(frame == CGRect(x: 1639, y: 958, width: 1016, height: 660))
    }

    @Test func nextThenPreviousDisplayLandsOnTheStartingFrame() throws {
        let small = CGRect(x: 0, y: 0, width: 1512, height: 941)
        let large = CGRect(x: 1512, y: 0, width: 1920, height: 1080)
        let start = CGRect(x: 1512, y: 148, width: 1001, height: 555)
        let moved = try #require(WindowCommand.nextDisplay.frame(window: start, screens: [small, large]))
        #expect(WindowCommand.previousDisplay.frame(window: moved, screens: [small, large]) == start)

        for left in stride(from: 0, to: 700, by: 37) {
            for width in stride(from: 200, to: 1300, by: 53) {
                let window = CGRect(x: left, y: left / 3, width: width, height: width * 3 / 5)
                let there = try #require(WindowCommand.nextDisplay.frame(window: window, screens: [small, large]))
                #expect(WindowCommand.previousDisplay.frame(window: there, screens: [small, large]) == window)
            }
        }
    }

    @Test func centerShrinksAWindowLargerThanTheScreen() {
        let visible = CGRect(x: 0, y: 82, width: 1600, height: 888)
        let window = CGRect(x: -100, y: 0, width: 2000, height: 700)
        let frame = WindowCommand.center.frame(window: window, screens: [visible])
        #expect(frame == CGRect(x: 0, y: 176, width: 1600, height: 700))
    }

    @Test func aWindowAcrossTwoScreensBelongsToTheOneHoldingMoreOfIt() {
        let straddling = CGRect(x: 1400, y: 800, width: 600, height: 400)
        let frame = WindowCommand.leftHalf.frame(window: straddling, screens: threeScreens)
        #expect(frame == CGRect(x: 1512, y: 738, width: 960, height: 1080))
    }

    @Test func aWindowOffEveryScreenUsesTheFirstScreen() {
        let offscreen = CGRect(x: 5000, y: 5000, width: 100, height: 100)
        #expect(WindowCommand.maximize.frame(window: offscreen, screens: [right, builtIn]) == right)
    }

    @Test func restoreAndNoScreensHaveNoFrame() {
        let window = CGRect(x: 0, y: 0, width: 100, height: 100)
        #expect(WindowCommand.restore.frame(window: window, screens: threeScreens) == nil)
        #expect(WindowCommand.maximize.frame(window: window, screens: []) == nil)
        #expect(WindowCommand.minimize.frame(window: window, screens: threeScreens) == nil)
    }
}
