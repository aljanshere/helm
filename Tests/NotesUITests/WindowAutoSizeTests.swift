import Testing
import NotesUI

/// windowAutoSize.test.ts.
struct WindowAutoSizeTests {
    @Test func sumsContentFindBarAndChrome() {
        #expect(WindowAutoSize.computeTargetHeight(content: 200, findBar: 0, chrome: 100, zoom: 1) == 300)
        #expect(WindowAutoSize.computeTargetHeight(content: 200, findBar: 44, chrome: 100, zoom: 1) == 344)
    }

    @Test func clampsTo128Through860ScaledByZoom() {
        #expect(WindowAutoSize.computeTargetHeight(content: 0, findBar: 0, chrome: 0, zoom: 1) == 128)
        #expect(WindowAutoSize.computeTargetHeight(content: 5000, findBar: 0, chrome: 100, zoom: 1) == 860)
        #expect(WindowAutoSize.computeTargetHeight(content: 0, findBar: 0, chrome: 0, zoom: 1.5) == 192)
        #expect(WindowAutoSize.computeTargetHeight(content: 5000, findBar: 0, chrome: 100, zoom: 1.5) == 1290)
    }

    @Test func ignoresHeightsWithin2PointsOfTheAchievedOne() {
        #expect(!WindowAutoSize.isManualResize(height: 400, achieved: 400, resizing: false))
        #expect(!WindowAutoSize.isManualResize(height: 402, achieved: 400, resizing: false))
        #expect(!WindowAutoSize.isManualResize(height: 398, achieved: 400, resizing: false))
    }

    @Test func flagsOtherHeights() {
        #expect(WindowAutoSize.isManualResize(height: 403, achieved: 400, resizing: false))
        #expect(WindowAutoSize.isManualResize(height: 300, achieved: 400, resizing: false))
    }

    /// Requested 860, the system clamped the window to 700: a later 700 is ours, 860 would not be.
    @Test func comparesAgainstTheClampedHeight() {
        #expect(!WindowAutoSize.isManualResize(height: 700, achieved: 700, resizing: false))
        #expect(WindowAutoSize.isManualResize(height: 860, achieved: 700, resizing: false))
    }

    @Test func ignoresEverythingWhileOurResizeIsInFlight() {
        #expect(!WindowAutoSize.isManualResize(height: 300, achieved: 400, resizing: true))
    }
}
