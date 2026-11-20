import Foundation
import GRDB
import Testing
@testable import HelmCore

@MainActor
struct ChatRepositoryTests {
    private let database: DatabaseQueue
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    init() throws {
        database = try DatabaseQueue()
        try Migrations.migrator.migrate(database)
    }

    @Test func createdChatRoundTripsThroughANewRepository() throws {
        let chat = try ChatRepository(database).createChat(folder: "/Users/me", at: start)
        let reopened = try ChatRepository(database)
        #expect(reopened.chats.map(\.id) == [chat.id])
        #expect(reopened[chat.id]?.title == "New Chat")
        #expect(reopened[chat.id]?.folder == "/Users/me")
        #expect(reopened[chat.id]?.sessionID == nil)
    }

    @Test func messagesKeepTheirAppendOrderEvenInOneMillisecond() throws {
        let repository = try ChatRepository(database)
        let chat = try repository.createChat(folder: "~", at: start)
        try repository.append(.user, "hello\nsecond line", to: chat.id, at: start)
        try repository.append(.assistant, "Hi", to: chat.id, at: start)
        try repository.append(.tool, "Bash\n{}", to: chat.id, at: start)
        try repository.append(.assistant, "Done", to: chat.id, at: start)

        let messages = try ChatRepository(database).messages(in: chat.id)
        #expect(messages.map(\.role) == [.user, .assistant, .tool, .assistant])
        #expect(messages.map(\.text) == ["hello\nsecond line", "Hi", "Bash\n{}", "Done"])
    }

    @Test func firstUserMessageNamesTheChatAndMovesItToTheTop() throws {
        let repository = try ChatRepository(database)
        let older = try repository.createChat(folder: "~", at: start)
        let newer = try repository.createChat(folder: "~", at: start.addingTimeInterval(1))
        try repository.append(.user, "  what is helm\nmore", to: older.id, at: start.addingTimeInterval(2))
        try repository.append(.user, "renamed?", to: older.id, at: start.addingTimeInterval(3))

        let reopened = try ChatRepository(database)
        #expect(reopened.chats.map(\.id) == [older.id, newer.id])
        #expect(reopened[older.id]?.title == "what is helm")
        #expect(repository.chats.map(\.id) == [older.id, newer.id])
    }

    @Test func sessionAndFolderPersist() throws {
        let repository = try ChatRepository(database)
        let chat = try repository.createChat(folder: "~", at: start)
        try repository.setFolder("/tmp", for: chat.id)
        try repository.setSession("abc", for: chat.id, startedIn: "/tmp")
        try repository.setFolder("/tmp", for: chat.id)
        let reopened = try ChatRepository(database)
        #expect(reopened[chat.id]?.sessionID == "abc")
        #expect(reopened[chat.id]?.folder == "/tmp")
    }

    @Test func aNewFolderDropsTheSession() throws {
        let repository = try ChatRepository(database)
        let chat = try repository.createChat(folder: "~", at: start)
        try repository.setSession("abc", for: chat.id, startedIn: "~")
        try repository.setFolder("/tmp", for: chat.id)
        #expect(repository[chat.id]?.sessionID == nil)
        #expect(try ChatRepository(database)[chat.id]?.sessionID == nil)
    }

    @Test func aReplyThatStartedInTheOldFolderDoesNotSaveItsSession() throws {
        let repository = try ChatRepository(database)
        let chat = try repository.createChat(folder: "~", at: start)
        try repository.setFolder("/tmp", for: chat.id)
        try repository.setSession("old", for: chat.id, startedIn: "~")
        #expect(repository[chat.id]?.sessionID == nil)
        #expect(try ChatRepository(database)[chat.id]?.sessionID == nil)
    }

    @Test func deletingAChatDeletesItsMessages() throws {
        let repository = try ChatRepository(database)
        let gone = try repository.createChat(folder: "~", at: start)
        let kept = try repository.createChat(folder: "~", at: start)
        try repository.append(.user, "a", to: gone.id, at: start)
        try repository.append(.user, "b", to: kept.id, at: start)
        try repository.delete(gone.id)

        #expect(try ChatRepository(database).chats.map(\.id) == [kept.id])
        let orphans = try database.read { db in
            try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM ai_messages WHERE chat_id = ?", arguments: [gone.id.raw])
        }
        #expect(orphans == 0)
        #expect(try repository.messages(in: kept.id).map(\.text) == ["b"])
    }

    @Test func appendToAMissingChatThrowsAndWritesNothing() throws {
        let repository = try ChatRepository(database)
        #expect(throws: ChatRepository.MissingChat.self) {
            try repository.append(.user, "x", to: ChatID("nope"))
        }
        let count = try database.read { db in try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM ai_messages") }
        #expect(count == 0)
    }

    @Test func aFreshInstallListsAskAIAfterSearchGoogleOnce() throws {
        try Migrations.migrator.migrate(database)
        let fallbacks = try PreferencesRepository(database).all.values.filter { $0.fallbackOrder != nil }
            .sorted { ($0.fallbackOrder ?? 0) < ($1.fallbackOrder ?? 0) }
        #expect(fallbacks.count == 2)
        #expect(fallbacks.last?.item == ChatRepository.askAIItemID)
    }

    @Test func instructionsAndArchivePersist() throws {
        let repository = try ChatRepository(database)
        let chat = try repository.createChat(folder: "~", at: start)
        try repository.setInstructions("Answer in Azerbaijani.", for: chat.id)
        try repository.setArchived(true, for: chat.id)
        let reopened = try ChatRepository(database)
        #expect(reopened[chat.id]?.instructions == "Answer in Azerbaijani.")
        #expect(reopened[chat.id]?.isArchived == true)
        try reopened.setArchived(false, for: chat.id)
        #expect(try ChatRepository(database)[chat.id]?.isArchived == false)
    }

    @Test func aChatFromBeforeAIV3HasNoInstructionsAndIsNotArchived() throws {
        let old = try DatabaseQueue()
        var migrator = DatabaseMigrator()
        for migration in Migrations.all.prefix(while: { $0.id != "ai_v3" }) {
            migrator.registerMigration(migration.id, migrate: migration.migrate)
        }
        try migrator.migrate(old)
        let chat = try ChatRepository(old).createChat(folder: "~", at: start)
        try Migrations.migrator.migrate(old)
        let upgraded = try ChatRepository(old)
        #expect(upgraded[chat.id]?.instructions == "")
        #expect(upgraded[chat.id]?.isArchived == false)
    }

    @Test func upgradingToAIV4KeepsMessagesAndSavesThinkingRows() throws {
        let old = try DatabaseQueue()
        var migrator = DatabaseMigrator()
        for migration in Migrations.all.prefix(while: { $0.id != "ai_v4" }) {
            migrator.registerMigration(migration.id, migrate: migration.migrate)
        }
        try migrator.migrate(old)
        let before = try ChatRepository(old)
        let chat = try before.createChat(folder: "~", at: start)
        try before.append(.user, "hi", to: chat.id, at: start)
        try Migrations.migrator.migrate(old)
        let upgraded = try ChatRepository(old)
        try upgraded.append(.thinking, "2\nHmm", to: chat.id, at: start)
        #expect(try upgraded.messages(in: chat.id).map(\.role) == [.user, .thinking])
        try upgraded.delete(chat.id)
        #expect(try old.read { db in try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM ai_messages") } == 0)
    }

    @Test func sidebarListsRecentThenArchiveAndSearchesBoth() throws {
        let repository = try ChatRepository(database)
        let kept = try repository.createChat(folder: "~", at: start)
        let archived = try repository.createChat(folder: "~", at: start.addingTimeInterval(1))
        try repository.append(.user, "trip plans", to: kept.id, at: start.addingTimeInterval(2))
        try repository.append(.user, "old trip", to: archived.id, at: start.addingTimeInterval(3))
        try repository.setArchived(true, for: archived.id)
        let chats = repository.chats
        let now = start.addingTimeInterval(60)

        #expect(ChatSidebar(chats: chats, search: "", showsArchive: false, now: now).rows == [
            .section("Recent"), .chat(kept.id), .section("Archive")
        ])
        #expect(ChatSidebar(chats: chats, search: "", showsArchive: true, now: now).rows == [
            .section("Recent"), .chat(kept.id), .section("Archive"), .chat(archived.id)
        ])
        #expect(ChatSidebar(chats: chats, search: "TRIP", showsArchive: false, now: now).rows == [
            .section("Recent"), .chat(kept.id), .section("Archive"), .chat(archived.id)
        ])
        #expect(ChatSidebar(chats: chats, search: "old", showsArchive: false, now: now).rows == [
            .section("Recent"), .section("Archive"), .chat(archived.id)
        ])
        #expect(ChatSidebar(chats: [], search: "", showsArchive: false, now: now).rows == [
            .section("Recent"), .section("Archive")
        ])
        #expect(ChatSidebar(chats: chats, search: "zzz", showsArchive: true, now: now).rows == [.noChats])
    }

    @Test func sidebarSplitsChatsByAge() throws {
        let repository = try ChatRepository(database)
        let day: TimeInterval = 24 * 60 * 60
        let old = try repository.createChat(folder: "~", at: start)
        let lastWeek = try repository.createChat(folder: "~", at: start.addingTimeInterval(10 * day))
        let recent = try repository.createChat(folder: "~", at: start.addingTimeInterval(17 * day))
        let now = start.addingTimeInterval(20 * day)

        #expect(ChatSidebar(chats: repository.chats, search: "", showsArchive: false, now: now).rows == [
            .section("Recent"), .chat(recent.id), .section("Last week"), .chat(lastWeek.id), .section("Older"),
            .chat(old.id), .section("Archive")
        ])
    }

    @Test func turnsDropToolRowsAndJoinTurnsOfOneRole() {
        let chat = ChatID("c")
        let messages: [(ChatMessageRole, String)] = [
            (.user, "first"), (.assistant, ""), (.user, "again"), (.assistant, "Looking"), (.tool, "Bash\n{}"),
            (.assistant, "Found it")
        ]
        let turns = ChatMessage.turns(messages.map { role, text in
            ChatMessage(id: text, chat: chat, role: role, text: text, createdAt: start)
        })
        #expect(turns == [
            ChatTurn(role: .user, text: "first\n\nagain"), ChatTurn(role: .assistant, text: "Looking\n\nFound it")
        ])
    }
}
