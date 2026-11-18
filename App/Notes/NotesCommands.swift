import Foundation
import HelmCore

/// The notes commands run without a launcher screen: the launcher hides and the notes window takes over.
enum NotesCommand: String, CaseIterable {
    case toggle = "helm.toggle-notes"
    case create = "helm.create-note"
    case search = "helm.search-notes"

    init?(_ id: CommandID) {
        self.init(rawValue: id.raw)
    }

    static let table = [
        Command(id: CommandID(toggle.rawValue), title: "Toggle Notes", subtitle: "Notes", icon: .symbol("note.text")),
        Command(id: CommandID(create.rawValue), title: "Create Note", subtitle: "Notes",
                icon: .symbol("square.and.pencil")),
        Command(id: CommandID(search.rawValue), title: "Search Notes", subtitle: "Notes",
                icon: .symbol("magnifyingglass"))
    ]
}

extension PanelController {
    func runNotesCommand(_ command: NotesCommand) {
        send(.commandRan(closesWindow: true, at: Date()))
        onNotesCommand(command)
    }
}
