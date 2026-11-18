/// A cell in a grid of sections, each laid out in rows of `columns` cells.
public struct GridPosition: Equatable, Sendable {
    public enum Move: Sendable {
        case left, right, rowAbove, rowBelow
    }

    public let section: Int
    public let item: Int

    public init(section: Int, item: Int) {
        self.section = section
        self.item = item
    }

    /// Left and right step through every cell in order. Up and down keep the column, landing on the last cell of a
    /// shorter row, and cross into the next section's first or the previous section's last row. A move past either
    /// end stays put.
    public func moved(_ move: Move, counts: [Int], columns: Int) -> GridPosition {
        let previous = counts[..<section].lastIndex { $0 > 0 }
        let next = counts[(section + 1)...].firstIndex { $0 > 0 }
        let moved = switch move {
        case .left: left(previous: previous, counts: counts)
        case .right: right(next: next, counts: counts)
        case .rowAbove: rowAbove(previous: previous, counts: counts, columns: columns)
        case .rowBelow: rowBelow(next: next, counts: counts, columns: columns)
        }
        return moved ?? self
    }

    private func left(previous: Int?, counts: [Int]) -> GridPosition? {
        if item > 0 { return GridPosition(section: section, item: item - 1) }
        return previous.map { GridPosition(section: $0, item: counts[$0] - 1) }
    }

    private func right(next: Int?, counts: [Int]) -> GridPosition? {
        if item + 1 < counts[section] { return GridPosition(section: section, item: item + 1) }
        return next.map { GridPosition(section: $0, item: 0) }
    }

    private func rowAbove(previous: Int?, counts: [Int], columns: Int) -> GridPosition? {
        if item >= columns { return GridPosition(section: section, item: item - columns) }
        guard let previous else { return nil }
        let lastRow = (counts[previous] - 1) / columns * columns
        return GridPosition(section: previous, item: min(lastRow + item, counts[previous] - 1))
    }

    private func rowBelow(next: Int?, counts: [Int], columns: Int) -> GridPosition? {
        let column = item % columns
        if item - column + columns < counts[section] {
            return GridPosition(section: section, item: min(item + columns, counts[section] - 1))
        }
        guard let next else { return nil }
        return GridPosition(section: next, item: min(column, counts[next] - 1))
    }
}
