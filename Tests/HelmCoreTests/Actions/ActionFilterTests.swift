import Testing
import HelmCore

struct ActionFilterTests {
    private let sections = [
        ActionSection(title: "Calculator", actions: [
            Action(id: "open", title: "Open Application"),
            Action(id: "finder", title: "Show in Finder"),
            Action(id: "copy", title: "Copy Path"),
            Action(id: "quit", title: "Quit Application"),
            Action(id: "force", title: "Force Quit Application")
        ]),
        ActionSection(title: nil, actions: [Action(id: "reset", title: "Reset Ranking")])
    ]

    @Test func anEmptyFilterKeepsTheSections() {
        #expect(ActionFilter.filter(sections, by: "") == sections)
        #expect(ActionFilter.filter(sections, by: "  ") == sections)
    }

    @Test func aFilterFlattensIntoOneUntitledSection() {
        let filtered = ActionFilter.filter(sections, by: "copy")
        #expect(filtered == [ActionSection(title: nil, actions: [Action(id: "copy", title: "Copy Path")])])
    }

    @Test func aFilterMatchesAcrossSections() {
        let filtered = ActionFilter.filter(sections, by: "r")
        #expect(filtered.count == 1)
        #expect(filtered[0].title == nil)
        #expect(filtered[0].actions.map(\.id).contains("reset"))
    }

    @Test func aWholeWordMatchRanksAboveAMatchInsideAWord() {
        let filtered = ActionFilter.filter(sections, by: "co")
        #expect(filtered.first?.actions.first?.id == "copy")
    }

    @Test func aLaterWholeWordMatchMovesAboveAnEarlierMatchInsideAWord() {
        let sections = [ActionSection(title: nil, actions: [
            Action(id: "shrink", title: "Shrink Window"),
            Action(id: "ink", title: "Open Ink Settings")
        ])]
        let ids = ActionFilter.filter(sections, by: "ink").first?.actions.map(\.id)
        #expect(ids == ["ink", "shrink"])
    }

    @Test func aQuitMatchesBothQuitActionsInPanelOrder() {
        let ids = ActionFilter.filter(sections, by: "quit").first?.actions.map(\.id)
        #expect(ids?.prefix(2) == ["quit", "force"])
    }

    @Test func noMatchIsNoSection() {
        #expect(ActionFilter.filter(sections, by: "zzqxj").isEmpty)
    }
}
