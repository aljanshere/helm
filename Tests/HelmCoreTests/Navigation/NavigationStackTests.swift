import Testing
import HelmCore

struct NavigationStackTests {
    private let search = CommandID("helm.search-quicklinks")
    private let create = CommandID("helm.create-quicklink")

    @Test func pushCoversTheRootAndPopGivesItsTextBack() throws {
        var stack = NavigationStack<String>()
        #expect(stack.context == .root)

        stack.push("list", command: search, covering: "search q")
        stack.push("form", command: create, covering: "helm")
        #expect(stack.screens.map(\.content) == ["list", "form"])
        #expect(stack.context == .pushed)

        let firstPop = stack.pop()
        let first = try #require(firstPop)
        #expect(first.popped.content == "form")
        #expect(first.searchText == "helm")
        let secondPop = stack.pop()
        let second = try #require(secondPop)
        #expect(second.popped.content == "list")
        #expect(second.searchText == "search q")
        #expect(stack.context == .root)
        let thirdPop = stack.pop()
        #expect(thirdPop?.searchText == nil)
    }

    @Test func popToRootEmptiesTheStackTopFirstAndClearsTheRootText() throws {
        var stack = NavigationStack<String>()
        stack.push("list", command: search, covering: "search q")
        stack.push("form", command: create, covering: "")

        let popped = stack.popToRoot()
        #expect(popped.map(\.content) == ["form", "list"])
        #expect(stack.screens.isEmpty)
        stack.push("list", command: search, covering: "")
        let uncovered = stack.pop()?.searchText
        #expect(uncovered == "")
    }

    @Test func aHotkeyOpensItsScreenAloneAndMarksIt() throws {
        var stack = NavigationStack<String>()
        stack.push("form", command: create, covering: "create")

        let replaced = stack.open("list", byHotkeyOf: search)
        #expect(replaced.map(\.content) == ["form"])
        #expect(stack.screens.map(\.content) == ["list"])
        #expect(stack.top?.openedByHotkey == true)
        #expect(stack.context == .openedByHotkey)

        stack.push("form", command: create, covering: "")
        #expect(stack.context == .pushed)
        let uncovered = stack.pop()?.searchText
        #expect(uncovered == "")
        #expect(stack.context == .openedByHotkey)
    }
}
