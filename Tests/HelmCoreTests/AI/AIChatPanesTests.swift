import Testing
@testable import HelmCore

struct AIChatPanesTests {
    private let both = AIChatLayout(showsSidebar: true, showsChatSettings: true)
    private let sidebar = AIChatLayout(showsSidebar: true, showsChatSettings: false)
    private let settings = AIChatLayout(showsSidebar: false, showsChatSettings: true)
    private let none = AIChatLayout(showsSidebar: false, showsChatSettings: false)

    @Test func aPaneThatOpensHidesTheOtherOnlyWhenBothDoNotFit() {
        #expect(sidebar.showing(.chatSettings, true, fitsBoth: false) == settings)
        #expect(sidebar.showing(.chatSettings, true, fitsBoth: true) == both)
        #expect(settings.showing(.sidebar, true, fitsBoth: false) == sidebar)
        #expect(both.showing(.chatSettings, false, fitsBoth: false) == sidebar)
    }

    @Test func panesCloseBeforeAnyOpens() {
        #expect(sidebar.step(toward: settings) == none)
        #expect(none.step(toward: settings) == settings)
        #expect(settings.step(toward: settings) == nil)
        #expect(none.step(toward: both) == both)
    }

    /// Inputs land at any point of a transition: each step moves toward the latest target, no step both opens and
    /// closes a pane, and the panes end at the target the last input set.
    @Test func randomInputsDuringStepsEndAtTheLastInput() {
        var random = SystemRandomNumberGenerator()
        for fitsBoth in [false, true] {
            var shown = sidebar
            var target = shown
            for _ in 0..<2000 {
                if Bool.random(using: &random) {
                    let pane: AIChatPane = Bool.random(using: &random) ? .sidebar : .chatSettings
                    target = target.showing(pane, !target.shows(pane), fitsBoth: fitsBoth)
                }
                guard let next = shown.step(toward: target) else { continue }
                let opens = (!shown.showsSidebar && next.showsSidebar)
                    || (!shown.showsChatSettings && next.showsChatSettings)
                let closes = (shown.showsSidebar && !next.showsSidebar)
                    || (shown.showsChatSettings && !next.showsChatSettings)
                #expect(!(opens && closes))
                shown = next
                #expect(fitsBoth || shown != both)
            }
            while let next = shown.step(toward: target) { shown = next }
            #expect(shown == target)
        }
    }
}
