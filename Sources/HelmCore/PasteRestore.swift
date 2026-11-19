/// The one pasteboard restore a paste leaves pending. A paste that starts while another's restore is pending keeps
/// the contents that paste saved, because the pasteboard now holds only Helm's own transient write. Only the latest
/// paste restores, and only when nothing but Helm wrote the pasteboard since.
public struct PasteRestore<Contents> {
    public struct Ticket: Equatable, Sendable {
        let id: Int
    }

    private struct Pending {
        let contents: Contents
        let written: Int
        let ticket: Ticket
    }

    private var pending: Pending?
    private var nextID = 0

    public init() {}

    /// The contents to save before a paste writes, given the pasteboard's `changeCount` and what it holds now.
    public func contentsToSave(changeCount: Int, current: () -> Contents) -> Contents {
        pendingContents(changeCount: changeCount) ?? current()
    }

    /// What the user had on the pasteboard before a paste whose own write is still there, or nil when the pasteboard
    /// holds what the user put there.
    public func pendingContents(changeCount: Int) -> Contents? {
        guard let pending, pending.written == changeCount else { return nil }
        return pending.contents
    }

    /// Records the paste's own write; `changeCount` is read right after it.
    public mutating func wrote(_ saved: Contents, changeCount: Int) -> Ticket {
        nextID += 1
        let ticket = Ticket(id: nextID)
        pending = Pending(contents: saved, written: changeCount, ticket: ticket)
        return ticket
    }

    /// The contents to write back once the paste with `ticket` is done, or nil when a newer paste owns the restore or
    /// another app wrote the pasteboard since Helm did.
    public mutating func finish(_ ticket: Ticket, changeCount: Int) -> Contents? {
        guard let pending, pending.ticket == ticket else { return nil }
        self.pending = nil
        return pending.written == changeCount ? pending.contents : nil
    }
}
