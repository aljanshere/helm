import AppKit
import HelmCore

extension PanelController {
    /// What Tab sets the field to: the selected row's path completed, while root search lists a typed path's
    /// folder. Nil when Tab opens Quick AI.
    var pathCompletion: String? {
        guard navigation.top == nil, case .file(let file)? = results.selectedItem?.kind,
              let path = PathQuery(header.field.stringValue, home: FileManager.default.homeDirectoryForCurrentUser)
        else { return nil }
        return path.completion(name: file.name, isDirectory: file.url.hasDirectoryPath)
    }

    func completePath() -> Bool {
        guard let text = pathCompletion else { return false }
        header.field.stringValue = text
        header.field.currentEditor()?.selectedRange = NSRange(location: (text as NSString).length, length: 0)
        showResults()
        return true
    }

    /// A listing read that lands after the query moved to another folder, or under a pushed screen, redraws nothing.
    func pathListingChanged(in folder: URL) {
        let home = FileManager.default.homeDirectoryForCurrentUser
        guard navigation.top == nil, PathQuery(header.field.stringValue, home: home)?.folder == folder else { return }
        showResults(keeping: results.pickedItem)
    }
}
