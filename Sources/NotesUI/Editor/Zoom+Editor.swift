import AppKit
import NotesCore
import SwiftUI

extension EnvironmentValues {
    /// The notes zoom (ui.ts `zoom`); `NotesView` sets it from `Settings`.
    @Entry var notesZoom = Zoom.default
}

extension NotesTextView {
    /// Restyles the whole text and the typing attributes at `zoom`; the setter re-creates the fragments.
    func apply(zoom: Double) {
        guard zoom != self.zoom, let textStorage else { return }
        self.zoom = zoom
        textStorage.beginEditing()
        Styler.restyle(textStorage, in: NSRange(location: 0, length: textStorage.length), zoom: zoom)
        textStorage.endEditing()
        let block = typingAttributes[.noteBlock] as? BlockAttr ?? .paragraph
        typingAttributes.merge(Styler.attributes(block: block, inline: typingAttributes, zoom: zoom)) { $1 }
    }
}

extension NotesEditor {
    /// `updateNSView`'s environment: scroller knob for the colour scheme, zoom for the text and the chrome insets.
    static func apply(_ environment: EnvironmentValues, to scrollView: NSScrollView) {
        scrollView.scrollerKnobStyle = environment.colorScheme == .dark ? .light : .dark
        let zoom = CGFloat(environment.notesZoom)
        let insets = chromeInsets
        scrollView.contentInsets = NSEdgeInsets(
            top: insets.top * zoom, left: insets.left, bottom: insets.bottom * zoom, right: insets.right
        )
        (scrollView.documentView as? NotesTextView)?.apply(zoom: environment.notesZoom)
    }
}
