import Testing
import HelmCore

struct PolicyTokensTests {
    @Test func startsAccessory() {
        #expect(PolicyTokens().policy == .accessory)
    }

    @Test func openingAWindowIsRegularAndClosingItIsAccessory() {
        var tokens = PolicyTokens()
        tokens.open("settings")
        #expect(tokens.policy == .regular)
        tokens.close("settings")
        #expect(tokens.policy == .accessory)
    }

    @Test func nestedWindowsStayRegularUntilTheLastCloses() {
        var tokens = PolicyTokens()
        tokens.open("settings")
        tokens.open("chat")
        tokens.close("settings")
        #expect(tokens.policy == .regular)
        tokens.close("chat")
        #expect(tokens.policy == .accessory)
    }

    @Test func reopeningAnOpenWindowNeedsOneClose() {
        var tokens = PolicyTokens()
        tokens.open("settings")
        tokens.open("settings")
        tokens.close("settings")
        #expect(tokens.policy == .accessory)
    }

    @Test func thePanelOverridesARegularWindowWhileItShows() {
        var tokens = PolicyTokens()
        tokens.open("settings")
        tokens.panelShows = true
        #expect(tokens.policy == .accessory)
        tokens.panelShows = false
        #expect(tokens.policy == .regular)
    }
}
