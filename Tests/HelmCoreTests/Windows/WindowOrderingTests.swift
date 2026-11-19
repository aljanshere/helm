import Testing
import HelmCore

struct WindowOrderingTests {
    private func window(
        _ number: UInt32, pid: Int32 = 10, minimized: Bool = false, hidden: Bool = false
    ) -> WindowRecord {
        WindowRecord(
            pid: pid, windowNumber: number, title: "w\(number)", appName: "App", isMinimized: minimized,
            isAppHidden: hidden
        )
    }

    @Test func hiddenAppsWindowsComeLastWithMinimizedOnes() {
        let ordered = WindowOrdering.ordered(
            [window(1, pid: 11, hidden: true), window(2), window(3, minimized: true), window(4, pid: 11, hidden: true)],
            frontToBack: [2], excluding: 99
        )
        #expect(ordered.map(\.windowNumber) == [2, 1, 3, 4])
    }

    @Test func visibleWindowsFollowTheScreenOrderFrontFirst() {
        let ordered = WindowOrdering.ordered(
            [window(1), window(2, pid: 11), window(3)], frontToBack: [3, 1, 2], excluding: 99
        )
        #expect(ordered.map(\.windowNumber) == [3, 1, 2])
    }

    @Test func minimizedWindowsComeLast() {
        let ordered = WindowOrdering.ordered(
            [window(1, minimized: true), window(2), window(3, minimized: true)], frontToBack: [2], excluding: 99
        )
        #expect(ordered.map(\.windowNumber) == [2, 1, 3])
    }

    @Test func helmsOwnWindowsAreSkipped() {
        let ordered = WindowOrdering.ordered(
            [window(1, pid: 99), window(2), window(3, pid: 99, minimized: true)], frontToBack: [1, 2], excluding: 99
        )
        #expect(ordered.map(\.windowNumber) == [2])
    }

    @Test func aWindowMissingFromAccessibilityIsNotListed() {
        let ordered = WindowOrdering.ordered([window(2)], frontToBack: [1, 2], excluding: 99)
        #expect(ordered.map(\.windowNumber) == [2])
    }

    @Test func aWindowOffTheScreenThatIsNotMinimizedIsNotListed() {
        let ordered = WindowOrdering.ordered([window(1), window(2)], frontToBack: [2], excluding: 99)
        #expect(ordered.map(\.windowNumber) == [2])
    }
}
