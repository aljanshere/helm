import AppKit

extension NSTableView {
    /// Removes the rows at `removed`, then inserts rows at `inserted`, with no animation. NSTableView still animates
    /// the update over the context's duration, and the key after a big change waited about 8 ms in `keyDown` for the
    /// window server to draw it, so the update gets no time.
    func replaceRows(_ removed: IndexSet, with inserted: IndexSet) {
        NSAnimationContext.beginGrouping()
        NSAnimationContext.current.duration = 0
        beginUpdates()
        removeRows(at: removed, withAnimation: [])
        insertRows(at: inserted, withAnimation: [])
        endUpdates()
        NSAnimationContext.endGrouping()
    }
}
