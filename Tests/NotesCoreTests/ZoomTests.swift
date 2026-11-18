import Testing
@testable import NotesCore

struct ZoomTests {
    @Test func clampsToRangeAndDefaultsToOne() {
        #expect(Zoom.clamp(0.5) == 0.75)
        #expect(Zoom.clamp(3) == 2)
        #expect(Zoom.clamp(nil) == 1)
        #expect(Zoom.clamp(.nan) == 1)
    }

    @Test func stepsWithoutFloatDriftAndStopsAtLimits() {
        #expect(Zoom.next(1) == 1.05)
        #expect(Zoom.next(1.1) == 1.15)
        #expect(Zoom.previous(1) == 0.95)
        #expect(Zoom.next(2) == 2)
        #expect(Zoom.previous(0.75) == 0.75)
    }
}
