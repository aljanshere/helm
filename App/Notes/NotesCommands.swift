import Foundation
import HelmCore

/// The notes commands run without a launcher screen: the launcher hides and the notes window takes over.
enum NotesCommand: CaseIterable {
    case toggle, create, search

    init?(_ id: CommandID) {
        guard let command = Self.allCases.first(where: { $0.id == id }) else { return nil }
        self = command
    }

    var id: CommandID {
        switch self {
        case .toggle: NotesHotkey.toggleNotes
        case .create: CommandID("helm.create-note")
        case .search: CommandID("helm.search-notes")
        }
    }

    static let table = [
        Command(id: toggle.id, title: "Toggle Notes", subtitle: "Notes", icon: .symbol("note.text")),
        Command(id: create.id, title: "Create Note", subtitle: "Notes", icon: .symbol("square.and.pencil")),
        Command(id: search.id, title: "Search Notes", subtitle: "Notes", icon: .symbol("magnifyingglass"))
    ]
}

extension PanelController {
    func runNotesCommand(_ command: NotesCommand) {
        send(.commandRan(closesWindow: true, at: Date()))
        onNotesCommand(command)
    }
}
