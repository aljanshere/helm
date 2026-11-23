import AppKit
import HelmCore

extension PanelController {
    /// What Tab sets the field to: the selected row's path completed, while root search lists a typed path's
    /// folder. Nil when Tab opens Quick AI, which it also does once the field already reads the completion.
    var pathCompletion: String? {
        let text = header.field.stringValue
        guard navigation.top == nil, case .file(let file)? = results.selectedItem?.kind,
              let path = PathQuery(text, home: FileManager.default.homeDirectoryForCurrentUser),
              file.url != path.folder
        else { return nil }
        let completion = path.completion(name: file.name, isDirectory: file.url.hasDirectoryPath)
        return completion == text ? nil : completion
    }

    func completePath() -> Bool {
        let home = FileManager.default.homeDirectoryForCurrentUser
        if navigation.top == nil, let path = PathQuery(header.field.stringValue, home: home) {
            pathListing.settle(path.folder)
        }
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
