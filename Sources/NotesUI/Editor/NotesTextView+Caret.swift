import AppKit

extension NotesTextView {
    func caretLineRect() -> NSRect? {
        guard let textLayoutManager, let contentStorage = textLayoutManager.textContentManager,
              let location = contentStorage.location(
                  contentStorage.documentRange.location, offsetBy: selectedRange().location
              )
        else { return nil }
        var line: NSRect?
        textLayoutManager.enumerateTextSegments(
            in: NSTextRange(location: location), type: .standard, options: .rangeNotRequired
        ) { _, segment, _, _ in
            line = segment.offsetBy(dx: textContainerOrigin.x, dy: textContainerOrigin.y)
            return false
        }
        return line
    }

    /// The caret, the selection, and the list markers take Settings › Theme's accent, also while the window shows.
    func followAccent() {
        withObservationTracking {
            insertionPointColor = Accent.shared.color ?? .controlAccentColor
            Theme.applySelectionAccent(to: self)
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.followAccent()
                self?.invalidateAllFragments()
            }
        }
    }
}
