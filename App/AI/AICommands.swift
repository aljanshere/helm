import AppKit
import HelmCore

enum AICommands {
    static let chat = CommandID("helm.ai-chat")
    static let askAI = CommandID("helm.ask-ai")

    static let table = [
        Command(id: chat, title: "AI Chat", subtitle: "AI", icon: .symbol("bubble.left.and.text.bubble.right")),
        Command(id: askAI, title: "Ask AI", subtitle: "AI", icon: .symbol("sparkles"), takesQuery: true)
    ]
}

extension PanelController {
    /// Returns false when `command` is not an AI command. Ask AI sends the query only from its fallback row.
    func openAICommand(_ command: CommandID) -> Bool {
        switch command {
        case AICommands.chat:
            openAIChat(sending: nil)
        case AICommands.askAI:
            let selected = activeList?.selectedItem?.id
            let isFallbackRow = navigation.top == nil && selected.map(fallbackIDs.contains) == true
            openAIChat(sending: isFallbackRow ? quickAIQuery : nil)
        default:
            return false
        }
        return true
    }

    /// Tab in root search with a non-empty query.
    func quickAI() -> Bool {
        guard let query = quickAIQuery else { return false }
        openAIChat(sending: query)
        return true
    }

    var quickAIQuery: String? {
        let query = rootSearchTerm.trimmingCharacters(in: .whitespaces)
        return navigation.top == nil && !query.isEmpty ? query : nil
    }

    private func openAIChat(sending query: String?) {
        let keyDown = NSApp.currentEvent.flatMap { $0.type == .keyDown ? $0.timestamp : nil }
        log.notice("ai_chat.open quick=\(query != nil)")
        send(.commandRan(closesWindow: true, at: Date()))
        NSApp.sendAction(
            #selector(AppDelegate.openAIChat(_:)), to: nil, from: AIChatRequest(query: query, keyDown: keyDown)
        )
    }
}

/// What the launcher asks AppDelegate's `openAIChat(_:)` for: the query to send, and the uptime of the key that
/// opened the window.
final class AIChatRequest: NSObject {
    let query: String?
    let keyDown: TimeInterval?

    init(query: String?, keyDown: TimeInterval?) {
        self.query = query
        self.keyDown = keyDown
    }
}
