import AppKit
import HelmCore

extension PanelController {
    /// What Tab does in root search for the rows shown, or nil when the field names no path and Tab opens Quick AI.
    var pathTab: PathTab? {
        guard navigation.top == nil else { return nil }
        let selected: FileResult? = if case .file(let file)? = results.selectedItem?.kind { file } else { nil }
        return PathQuery.tab(
            for: header.field.stringValue, home: FileManager.default.homeDirectoryForCurrentUser,
            isListed: pathListing.isListed, selected: selected
        )
    }

    /// Tab on a typed path completes the selected row. Before the typed folder's listing lands, Tab completes once it
    /// lands, unless the field changed since; a key never waits on the main thread for a read.
    func completePath() -> Bool {
        pathListing.showLanded()
        switch pathTab {
        case nil: return false
        case .wait(let folder)?:
            let text = header.field.stringValue
            pathListing.whenListed(folder) { [weak self] in
                guard let self, header.field.stringValue == text else { return }
                _ = completePath()
            }
        case .complete(let text)?:
            header.field.stringValue = text
            header.field.currentEditor()?.selectedRange = NSRange(location: (text as NSString).length, length: 0)
            showResults()
        case .stay?: break
        }
        return true
    }

    /// A listing read that lands after the query moved to another folder, or under a pushed screen, redraws nothing.
    func pathListingChanged(in folder: URL) {
        let home = FileManager.default.homeDirectoryForCurrentUser
        guard navigation.top == nil, PathQuery(header.field.stringValue, home: home)?.folder == folder else { return }
        showResults(keeping: results.pickedItem)
    }
}
