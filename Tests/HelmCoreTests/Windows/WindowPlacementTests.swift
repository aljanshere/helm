import CoreGraphics
import Testing
import HelmCore

struct WindowPlacementTests {
    private let visible = CGRect(x: 0, y: 30, width: 1600, height: 887)

    @Test func aWindowThatKeptAWiderSizeStaysOnAnEdgeTilesEdge() {
        let lastFourth = CGRect(x: 1200, y: 30, width: 400, height: 887)
        let landed = CGRect(x: 1200, y: 30, width: 574, height: 887)
        let placed = WindowCommand.placed(landed, given: lastFourth, screens: [visible])
        #expect(placed == CGRect(x: 1026, y: 30, width: 574, height: 887))
        let firstFourth = CGRect(x: 0, y: 30, width: 400, height: 887)
        let atStart = CGRect(x: 0, y: 30, width: 574, height: 887)
        #expect(WindowCommand.placed(atStart, given: firstFourth, screens: [visible]) == atStart)
    }

    /// Measured live: Notes keeps a width of 701 in the third fourth and the other launcher puts it at x 599.
    @Test func aWindowThatKeptAWiderSizeTakesItsMiddleTilesShareOfTheRoom() {
        let thirdFourth = CGRect(x: 800, y: 30, width: 400, height: 887)
        let landed = CGRect(x: 800, y: 30, width: 701, height: 887)
        let placed = WindowCommand.placed(landed, given: thirdFourth, screens: [visible])
        #expect(placed == CGRect(x: 599, y: 30, width: 701, height: 887))
    }

    @Test func aWindowLargerOnBothAxesStaysCenteredOnACenterTile() {
        let screen = CGRect(x: 0, y: 0, width: 1200, height: 900)
        let center = CGRect(x: 400, y: 300, width: 400, height: 300)
        let landed = CGRect(x: 400, y: 100, width: 600, height: 500)
        let placed = WindowCommand.placed(landed, given: center, screens: [screen])
        #expect(placed == CGRect(x: 300, y: 200, width: 600, height: 500))
    }

    @Test func aTallerWindowInAFullHeightTileKeepsItsTop() {
        let leftHalf = CGRect(x: 0, y: 30, width: 800, height: 887)
        let landed = CGRect(x: 0, y: 0, width: 800, height: 917)
        #expect(WindowCommand.placed(landed, given: leftHalf, screens: [visible]) == landed)
    }

    @Test func aShorterWindowInATopTileKeepsItsTop() {
        let topThird = CGRect(x: 0, y: 621, width: 1600, height: 296)
        let shorter = CGRect(x: 0, y: 622, width: 1600, height: 295)
        #expect(WindowCommand.placed(shorter, given: topThird, screens: [visible]) == shorter)
    }

    /// Measured live: System Settings keeps a width of 740, and the other launcher puts it at these x values.
    @Test func aNarrowerWindowTakesItsTilesShareOfTheRoom() {
        let landed = CGRect(x: 0, y: 30, width: 740, height: 887)
        let tiles: [(given: CGRect, x: CGFloat)] = [
            (CGRect(x: 800, y: 30, width: 800, height: 887), 860),
            (CGRect(x: 400, y: 30, width: 800, height: 887), 430),
            (CGRect(x: 400, y: 30, width: 1200, height: 887), 860),
            (CGRect(x: 0, y: 30, width: 800, height: 887), 0)
        ]
        for tile in tiles {
            #expect(WindowCommand.placed(landed, given: tile.given, screens: [visible]).minX == tile.x)
        }
    }

    @Test func aNarrowerWindowOnAFullWidthTileStartsAtItsLeftEdge() {
        let maximizeWidth = CGRect(x: 0, y: 207, width: 1600, height: 533)
        let landed = CGRect(x: 120, y: 207, width: 740, height: 533)
        let placed = WindowCommand.placed(landed, given: maximizeWidth, screens: [visible])
        #expect(placed == CGRect(x: 0, y: 207, width: 740, height: 533))
    }

    @Test func aShorterWindowInABottomTileSitsOnTheBottomEdge() {
        let bottomHalf = CGRect(x: 0, y: 30, width: 1600, height: 443)
        let landed = CGRect(x: 0, y: 173, width: 1600, height: 300)
        let placed = WindowCommand.placed(landed, given: bottomHalf, screens: [visible])
        #expect(placed == CGRect(x: 0, y: 30, width: 1600, height: 300))
    }

    @Test func aWindowOfTheTilesSizeTakesTheTile() {
        let rightHalf = CGRect(x: 800, y: 30, width: 800, height: 887)
        let landed = CGRect(x: 790, y: 40, width: 800, height: 887)
        #expect(WindowCommand.placed(landed, given: rightHalf, screens: [visible]) == rightHalf)
    }
}
