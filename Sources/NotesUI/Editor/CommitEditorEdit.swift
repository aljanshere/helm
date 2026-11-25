import Foundation
import NotesCore

extension Notification.Name {
    static let commitEditorEdit = Self("notesEditor:commitEdit")
}

public extension NoteStore {
    /// The editor hands edits to the store after a typing pause; whatever flushes the store from outside the
    /// editor (hide, quit, keymap actions) calls this first so the latest keystrokes are included.
    func commitEditorEdit() {
        NotificationCenter.default.post(name: .commitEditorEdit, object: self)
    }
}
