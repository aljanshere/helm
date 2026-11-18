public struct Note: Codable, Sendable, Equatable {
    public var id: String
    public var title: String?
    public var text: String
    public var rawContent: String?
    public var pinned: Double?
    public var createdAt: String
    public var updatedAt: String
    public var deletedAt: String?
    public var lastAccessedAt: String
    public var caretPosition: Int
}

public struct NoteUpdate: Sendable {
    public var title: String?
    public var text: String?
    public var rawContent: String?
    public var caretPosition: Int?

    public init(title: String? = nil, text: String? = nil, rawContent: String? = nil, caretPosition: Int? = nil) {
        self.title = title
        self.text = text
        self.rawContent = rawContent
        self.caretPosition = caretPosition
    }
}

public struct WindowData: Sendable {
    public var currentNote: Note?
    public var previousNoteId: String?
    public var nextNoteId: String?
    public var pinnedShortcutNoteIds: [String]
}

public struct Page<T: Sendable>: Sendable {
    public var entries: [T]
    public var nextCursor: String?
}

public enum NoteError: Error {
    case invalidNoteId
    case noteNotFound
    case updateConflict
}
