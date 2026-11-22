import CoreGraphics

/// The model picker's geometry in points: the list card's items top down, and where both cards open.
public enum ModelPickerLayout {
    public static let listWidth: CGFloat = 380
    public static let listMaximumHeight: CGFloat = 280
    public static let detailWidth: CGFloat = 200
    /// The search row above its 1-point line; the list starts under the line.
    public static let searchHeight: CGFloat = 39
    public static let padding: CGFloat = 8
    public static let rowHeight: CGFloat = 36
    /// A section's header slot: its title 15 under the slot's top, 7 above the first row.
    public static let headerHeight: CGFloat = 32
    static let buttonGap: CGFloat = 8
    static let cardGap: CGFloat = 6

    public enum Item: Equatable, Sendable {
        /// The 1-point line sits `padding` under `top`.
        case separator(top: CGFloat)
        case header(group: Int, top: CGFloat)
        /// `index` is the option's place in the shown options.
        case row(index: Int, top: CGFloat)
    }

    /// The items for shown options of these groups, in order, and the height of the list under the search row. The
    /// first group has no header, so its rows start right under the padding; every later group opens with a line 8
    /// under the last row and its header's slot under that line.
    public static func items(groups: [Int]) -> (items: [Item], height: CGFloat) {
        var items: [Item] = []
        var top = padding
        for (index, group) in groups.enumerated() {
            if index > 0, group != groups[index - 1] {
                items.append(.separator(top: top))
                top += padding + 1
                items.append(.header(group: group, top: top))
                top += headerHeight
            }
            items.append(.row(index: index, top: top))
            top += rowHeight
        }
        return (items, top + padding)
    }

    public struct Cards: Equatable, Sendable {
        public let list: CGRect
        public let detail: CGRect
    }

    /// In screen points, y up. `box` is the Model button's box: the list card's left edge sits 1 left of it and its top
    /// 8 under it, flush with the open ring's left edge and 7 under its bottom, and the detail card sits 6 to the
    /// list's right with the tops aligned. Both move as one to stay in `visible`: left so the detail card ends inside
    /// it, up when either would cross its bottom.
    public static func cards(below box: CGRect, listHeight: CGFloat, detailHeight: CGFloat, visible: CGRect) -> Cards {
        let top = box.minY - buttonGap
        let list = CGRect(x: box.minX - 1, y: top - listHeight, width: listWidth, height: listHeight)
        let detail = CGRect(x: list.maxX + cardGap, y: top - detailHeight, width: detailWidth, height: detailHeight)
        let shiftX = max(min(0, visible.maxX - detail.maxX), visible.minX - list.minX)
        let shiftY = min(max(0, visible.minY - min(list.minY, detail.minY)), visible.maxY - top)
        return Cards(
            list: list.offsetBy(dx: shiftX, dy: shiftY), detail: detail.offsetBy(dx: shiftX, dy: shiftY)
        )
    }
}
