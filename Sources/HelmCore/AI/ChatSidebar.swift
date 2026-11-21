import Foundation

/// The AI Chat sidebar: Recent, Last week, Older, then Archive, newest first, filtered by the Search Chats text.
public struct ChatSidebar: Equatable, Sendable {
    public enum Row: Equatable, Sendable {
        case section(String)
        case chat(ChatID)
        /// A search that matches no chat.
        case noChats
    }

    private static let day: TimeInterval = 24 * 60 * 60

    public let rows: [Row]

    /// Recent and Archive always show, unless a search matches nothing. Recent holds the chats of the last 7 days;
    /// Last week (7 to 14 days) and Older show only when they hold a chat. Archive lists its chats only while
    /// `showsArchive` is on or a search runs, so its header stays a toggle.
    public init(chats: [ChatThread], search: String, showsArchive: Bool, now: Date = Date()) {
        let query = search.trimmingCharacters(in: .whitespaces)
        let matching = query.isEmpty ? chats : chats.filter { $0.title.localizedStandardContains(query) }
        guard query.isEmpty || !matching.isEmpty else {
            rows = [.noChats]
            return
        }
        let kept = matching.filter { !$0.isArchived }
        let age = { (chat: ChatThread) in now.timeIntervalSince(chat.updatedAt) }
        let lastWeek = kept.filter { (7 * Self.day..<14 * Self.day).contains(age($0)) }.map { Row.chat($0.id) }
        let older = kept.filter { age($0) >= 14 * Self.day }.map { Row.chat($0.id) }
        let archived = matching.filter(\.isArchived).map { Row.chat($0.id) }
        let showsArchived = showsArchive || !query.isEmpty
        rows = [.section("Recent")] + kept.filter { age($0) < 7 * Self.day }.map { Row.chat($0.id) }
            + (lastWeek.isEmpty ? [] : [.section("Last week")] + lastWeek)
            + (older.isEmpty ? [] : [.section("Older")] + older)
            + [.section("Archive")] + (showsArchived ? archived : [])
    }
}
