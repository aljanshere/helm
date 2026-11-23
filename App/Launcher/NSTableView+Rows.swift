import AppKit

extension NSTableView {
    /// Removes the rows at `removed`, then inserts rows at `inserted`, with no animation.
    func replaceRows(_ removed: IndexSet, with inserted: IndexSet) {
        beginUpdates()
        removeRows(at: removed, withAnimation: [])
        insertRows(at: inserted, withAnimation: [])
        endUpdates()
    }
}
