import Foundation

/// The deeplink that opens a note: Copy Deeplink copies it, Create Quicklink saves it, and Helm opens it.
public enum NoteLink {
    public static func url(for noteId: String) -> String {
        "helm://notes/\(noteId)"
    }

    public static func noteId(in url: URL) -> String? {
        guard url.scheme == "helm", url.host() == "notes", url.pathComponents.count == 2 else { return nil }
        return url.pathComponents[1]
    }
}
