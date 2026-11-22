import AppKit
import ErrorReports
import HelmCore

extension AppDelegate {
    func connectNotes() {
        panelController?.onNotesCommand = { [unowned self] in notes?.run($0) }
        notes?.onCreateQuicklink = { [unowned self] in panelController?.createQuicklink(name: $0, link: $1) }
    }

    @objc func toggleNotes(_ sender: Any?) {
        guard panelController?.refusedOnDesktop("open", on: .command(NotesHotkey.toggleNotes)) != true else { return }
        notes?.run(.toggle)
    }

    /// A note's deeplink, such as a quicklink made by the notes ⌘K's Create Quicklink, opens that note.
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls where notes?.open(url) != true {
            appLog.reportError("url.open unknown url=\(url.absoluteString, privacy: .public)")
        }
    }
}
