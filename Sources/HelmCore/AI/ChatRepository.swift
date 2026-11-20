import Foundation
import GRDB

public struct ChatID: Hashable, Sendable {
    public let raw: String

    public init(_ raw: String) {
        self.raw = raw
    }
}

public struct ChatThread: Equatable, Sendable {
    public static let untitled = "New Chat"

    public let id: ChatID
    public var title: String
    public let createdAt: Date
    public var updatedAt: Date
    /// The `claude` CLI session this chat resumes; nil until Claude Code first replies.
    public var sessionID: String?
    /// Claude Code's working folder.
    public var folder: String
    /// Sent with every reply as the system prompt; empty sends none.
    public var instructions = ""
    /// An archived chat leaves Recent for the sidebar's Archive section.
    public var isArchived = false

    /// A chat is named after the first line of its first message.
    static func title(from text: String) -> String {
        let line = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return untitled }
        return trimmed.count > 60 ? String(trimmed.prefix(59)) + "…" : trimmed
    }
}

public enum ChatMessageRole: String, Sendable {
    /// A tool row is a Claude Code tool call: its text is the tool name, a newline, and the input as JSON. A thinking
    /// row's text is how many seconds the model thought, a newline, and the thinking, which may be empty.
    case user, assistant, tool, thinking
}

public struct ChatMessage: Equatable, Sendable {
    public let id: String
    public let chat: ChatID
    public let role: ChatMessageRole
    public let text: String
    public let createdAt: Date

    /// What a provider is sent: tool rows and empty replies are left out, and turns of the same role are joined,
    /// because a reply split by tool rows or a failed reply would otherwise send two turns of one role in a row.
    public static func turns(_ messages: [ChatMessage]) -> [ChatTurn] {
        var turns: [ChatTurn] = []
        for message in messages where !message.text.isEmpty {
            let role: ChatRole
            switch message.role {
            case .user: role = .user
            case .assistant: role = .assistant
            case .tool, .thinking: continue
            }
            if let last = turns.last, last.role == role {
                turns[turns.count - 1] = ChatTurn(role: role, text: last.text + "\n\n" + message.text)
            } else {
                turns.append(ChatTurn(role: role, text: message.text))
            }
        }
        return turns
    }
}

/// The `ai_chats` and `ai_messages` tables. Chats are read once at launch, newest first; messages are read per chat.
@MainActor
public final class ChatRepository {
    private let writer: any DatabaseWriter
    public private(set) var chats: [ChatThread]

    public init(_ writer: any DatabaseWriter) throws {
        self.writer = writer
        let rows = try writer.read { db in
            try Row.fetchAll(db, sql: "SELECT * FROM ai_chats ORDER BY updated_at DESC, id DESC")
        }
        chats = rows.map { row in
            ChatThread(
                id: ChatID(row["id"]), title: row["title"], createdAt: row["created_at"], updatedAt: row["updated_at"],
                sessionID: row["session_id"], folder: row["folder"], instructions: row["instructions"],
                isArchived: row["archived"]
            )
        }
    }

    /// Chat Settings' Additional Instructions and the sidebar's Archive. Runs once, as migration `ai_v3`.
    nonisolated static func addInstructionsAndArchive(_ db: Database) throws {
        try db.execute(sql: """
            ALTER TABLE ai_chats ADD COLUMN instructions TEXT NOT NULL DEFAULT '';
            ALTER TABLE ai_chats ADD COLUMN archived INTEGER NOT NULL DEFAULT 0 CHECK (archived IN (0, 1));
            """)
    }

    /// Thinking rows. SQLite cannot change a CHECK, so the table is copied into a new one. Runs once, as `ai_v4`.
    nonisolated static func allowThinkingRows(_ db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE ai_messages_v4 (
                id TEXT NOT NULL PRIMARY KEY,
                chat_id TEXT NOT NULL REFERENCES ai_chats(id) ON DELETE CASCADE,
                position INTEGER NOT NULL,
                role TEXT NOT NULL CHECK (role IN ('user', 'assistant', 'tool', 'thinking')),
                text TEXT NOT NULL,
                created_at TEXT NOT NULL,
                UNIQUE (chat_id, position)
            ) STRICT, WITHOUT ROWID;
            INSERT INTO ai_messages_v4 SELECT id, chat_id, position, role, text, created_at FROM ai_messages;
            DROP TABLE ai_messages;
            ALTER TABLE ai_messages_v4 RENAME TO ai_messages;
            """)
    }

    nonisolated static func createTables(_ db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE ai_chats (
                id TEXT NOT NULL PRIMARY KEY,
                title TEXT NOT NULL,
                session_id TEXT,
                folder TEXT NOT NULL,
                created_at TEXT NOT NULL,
                updated_at TEXT NOT NULL
            ) STRICT, WITHOUT ROWID;
            CREATE TABLE ai_messages (
                id TEXT NOT NULL PRIMARY KEY,
                chat_id TEXT NOT NULL REFERENCES ai_chats(id) ON DELETE CASCADE,
                position INTEGER NOT NULL,
                role TEXT NOT NULL CHECK (role IN ('user', 'assistant', 'tool')),
                text TEXT NOT NULL,
                created_at TEXT NOT NULL,
                UNIQUE (chat_id, position)
            ) STRICT, WITHOUT ROWID;
            """)
    }

    /// A fresh install lists Ask AI after the other fallbacks. Runs once, as migration `ai_v2_seed`.
    nonisolated static func seedAskAIFallback(_ db: Database) throws {
        try db.execute(
            sql: """
                INSERT INTO item_preferences (item_id, fallback_order)
                VALUES (?, (SELECT COALESCE(MAX(fallback_order), 0) + 1 FROM item_preferences))
                """,
            arguments: [askAIItemID.raw]
        )
    }

    public nonisolated static let askAIItemID = ItemID("cmd:helm.ask-ai")

    public subscript(id: ChatID) -> ChatThread? {
        chats.first { $0.id == id }
    }

    public func createChat(folder: String, at now: Date = Date()) throws -> ChatThread {
        let chat = ChatThread(
            id: ChatID(ulid(at: now)), title: ChatThread.untitled, createdAt: now, updatedAt: now, sessionID: nil,
            folder: folder
        )
        try writer.write { db in
            try db.execute(
                sql: """
                    INSERT INTO ai_chats (id, title, session_id, folder, created_at, updated_at)
                    VALUES (?, ?, NULL, ?, ?, ?)
                    """,
                arguments: [chat.id.raw, chat.title, folder, now, now]
            )
        }
        chats.insert(chat, at: 0)
        return chat
    }

    public func messages(in chat: ChatID) throws -> [ChatMessage] {
        try writer.read { db in
            try Row.fetchAll(
                db, sql: "SELECT * FROM ai_messages WHERE chat_id = ? ORDER BY position", arguments: [chat.raw]
            ).compactMap { row in
                guard let role = ChatMessageRole(rawValue: row["role"]) else { return nil }
                return ChatMessage(
                    id: row["id"], chat: chat, role: role, text: row["text"], createdAt: row["created_at"]
                )
            }
        }
    }

    /// Adds a message at the end of the chat. The first user message names the chat, and the chat moves to the top.
    @discardableResult
    public func append(
        _ role: ChatMessageRole, _ text: String, to chat: ChatID, at now: Date = Date()
    ) throws -> ChatMessage {
        guard let index = chats.firstIndex(where: { $0.id == chat }) else { throw MissingChat() }
        var thread = chats[index]
        if role == .user, thread.title == ChatThread.untitled { thread.title = ChatThread.title(from: text) }
        thread.updatedAt = now
        let message = ChatMessage(id: ulid(at: now), chat: chat, role: role, text: text, createdAt: now)
        try writer.write { db in
            try db.execute(
                sql: """
                    INSERT INTO ai_messages (id, chat_id, position, role, text, created_at)
                    VALUES (?, ?, (SELECT COALESCE(MAX(position), 0) + 1 FROM ai_messages WHERE chat_id = ?), ?, ?, ?)
                    """,
                arguments: [message.id, chat.raw, chat.raw, role.rawValue, text, now]
            )
            try db.execute(
                sql: "UPDATE ai_chats SET title = ?, updated_at = ? WHERE id = ?",
                arguments: [thread.title, now, chat.raw]
            )
        }
        chats.remove(at: index)
        chats.insert(thread, at: 0)
        return message
    }

    /// A session belongs to the folder its reply ran in, so a reply that outlived a folder change saves nothing.
    public func setSession(_ sessionID: String, for chat: ChatID, startedIn folder: String) throws {
        guard let index = chats.firstIndex(where: { $0.id == chat }) else { throw MissingChat() }
        guard chats[index].folder == folder else { return }
        try writer.write { db in
            try db.execute(sql: "UPDATE ai_chats SET session_id = ? WHERE id = ?", arguments: [sessionID, chat.raw])
        }
        chats[index].sessionID = sessionID
    }

    /// Claude Code keeps its sessions per working folder, so a new folder drops the session to resume.
    public func setFolder(_ folder: String, for chat: ChatID) throws {
        guard let index = chats.firstIndex(where: { $0.id == chat }) else { throw MissingChat() }
        guard chats[index].folder != folder else { return }
        try writer.write { db in
            try db.execute(
                sql: "UPDATE ai_chats SET folder = ?, session_id = NULL WHERE id = ?", arguments: [folder, chat.raw]
            )
        }
        chats[index].folder = folder
        chats[index].sessionID = nil
    }

    public func setInstructions(_ instructions: String, for chat: ChatID) throws {
        guard let index = chats.firstIndex(where: { $0.id == chat }) else { throw MissingChat() }
        try writer.write { db in
            try db.execute(
                sql: "UPDATE ai_chats SET instructions = ? WHERE id = ?", arguments: [instructions, chat.raw]
            )
        }
        chats[index].instructions = instructions
    }

    public func setArchived(_ isArchived: Bool, for chat: ChatID) throws {
        guard let index = chats.firstIndex(where: { $0.id == chat }) else { throw MissingChat() }
        try writer.write { db in
            try db.execute(sql: "UPDATE ai_chats SET archived = ? WHERE id = ?", arguments: [isArchived, chat.raw])
        }
        chats[index].isArchived = isArchived
    }

    public func delete(_ chat: ChatID) throws {
        try writer.write { db in
            try db.execute(sql: "DELETE FROM ai_chats WHERE id = ?", arguments: [chat.raw])
        }
        chats.removeAll { $0.id == chat }
    }

    public struct MissingChat: Error {}
}
