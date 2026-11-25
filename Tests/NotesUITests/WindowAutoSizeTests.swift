import CoreGraphics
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

    /// Visible frame 0,82 1600x888 (Dock 82 high); the window's top at y 450.
    @Test func growsDownToTheVisibleBottomThenStops() {
        let visible = CGRect(x: 0, y: 82, width: 1600, height: 888)
        let frame = CGRect(x: 580, y: 269, width: 440, height: 181)
        let fit = { WindowAutoSize.fitted(frame, to: $0, minimum: 128, visible: visible) }
        #expect(fit(300) == CGRect(x: 580, y: 150, width: 440, height: 300))
        #expect(fit(600) == CGRect(x: 580, y: 82, width: 440, height: 368))
        #expect(fit(128) == CGRect(x: 580, y: 322, width: 440, height: 128))
    }

    /// The Dock grew under a window at the visible bottom: only 51 pt fit under its top at y 133.
    @Test func keepsTheMinimumAndMovesUpWhenTheDockGrowsUnderIt() {
        let visible = CGRect(x: 0, y: 82, width: 1600, height: 888)
        let frame = CGRect(x: 580, y: 4, width: 440, height: 129)
        let fit = { WindowAutoSize.fitted(frame, to: $0, minimum: $1, visible: visible) }
        #expect(fit(128, 128) == CGRect(x: 580, y: 82, width: 440, height: 128))
        #expect(fit(300, 128) == CGRect(x: 580, y: 82, width: 440, height: 128))
        #expect(fit(96, 96) == CGRect(x: 580, y: 82, width: 440, height: 96))
        #expect(fit(192, 192) == CGRect(x: 580, y: 82, width: 440, height: 192))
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
