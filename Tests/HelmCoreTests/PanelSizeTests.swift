import CoreGraphics
import Testing
import HelmCore

struct PanelSizeTests {
    private func size(
        _ mode: WindowMode, query: String = "", isPushed: Bool = false, listRevealed: Bool = false
    ) -> PanelSize {
        PanelSize(mode: mode, query: query, isPushed: isPushed, listRevealed: listRevealed)
    }

    @Test func defaultModeIsAlwaysTheFullPanel() {
        #expect(size(.default) == .expanded)
        #expect(size(.default, query: "s") == .expanded)
    }

    @Test func compactModeIsTheSearchBarWhileRootSearchIsEmpty() {
        #expect(size(.compact) == .compact)
        #expect(size(.compact).height == 64)
    }

    @Test func aQueryAPushedScreenOrARevealedListGrowTheCompactPanel() {
        #expect(size(.compact, query: "s") == .expanded)
        #expect(size(.compact, query: " ") == .expanded)
        #expect(size(.compact, isPushed: true) == .expanded)
        #expect(size(.compact, listRevealed: true) == .expanded)
        #expect(size(.compact, query: "s").height == 475)
    }

    @Test func resizingKeepsTheTopLeftCorner() {
        let visible = CGRect(x: 0, y: 0, width: 1600, height: 975)
        let full = CGRect(x: 425, y: 300, width: 750, height: 475)
        let compact = PanelFrame.resized(full, to: .compact, visible: visible)
        #expect(compact == CGRect(x: 425, y: 711, width: 750, height: 64))
        #expect(PanelFrame.resized(compact, to: .expanded, visible: visible) == full)
    }

    @Test func growingNearTheBottomMovesUpToStayOnScreen() {
        let visible = CGRect(x: 0, y: 80, width: 1600, height: 895)
        let compact = CGRect(x: 425, y: 100, width: 750, height: 64)
        let full = PanelFrame.resized(compact, to: .expanded, visible: visible)
        #expect(full == CGRect(x: 425, y: 80, width: 750, height: 475))
    }
}
