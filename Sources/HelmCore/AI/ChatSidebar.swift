import Foundation

/// The AI Chat sidebar: Recent, then Archive, newest first, filtered by the Search Chats text.
public struct ChatSidebar: Equatable, Sendable {
    public enum Row: Equatable, Sendable {
        case section(String)
        case chat(ChatID)
        /// A search that matches no chat.
        case noChats
    }

    public let rows: [Row]

    /// Both headers always show, unless a search matches nothing. Archive lists its chats only while `showsArchive`
    /// is on or a search runs, so its header stays a toggle.
    public init(chats: [ChatThread], search: String, showsArchive: Bool) {
        let query = search.trimmingCharacters(in: .whitespaces)
        let matching = query.isEmpty ? chats : chats.filter { $0.title.localizedStandardContains(query) }
        guard query.isEmpty || !matching.isEmpty else {
            rows = [.noChats]
            return
        }
        let recent = matching.filter { !$0.isArchived }.map { Row.chat($0.id) }
        let archived = matching.filter(\.isArchived).map { Row.chat($0.id) }
        let showsArchived = showsArchive || !query.isEmpty
        rows = [.section("Recent")] + recent + [.section("Archive")] + (showsArchived ? archived : [])
    }
}
