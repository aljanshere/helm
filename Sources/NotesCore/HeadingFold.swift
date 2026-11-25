import Foundation

/// Collapsible headings: a folded heading hides every paragraph after it up to the next heading of the same or a
/// higher level.
public enum HeadingFold {
    /// The paragraphs folded headings hide; `levels[i]` is paragraph i's heading level, nil for any other block.
    public static func hidden(levels: [Int?], folded: Set<Int>) -> IndexSet {
        var hidden = IndexSet()
        for heading in folded.sorted() {
            guard let level = levels[heading] else { continue }
            var index = heading + 1
            while index < levels.count, (levels[index] ?? .max) > level {
                hidden.insert(index)
                index += 1
            }
        }
        return hidden
    }

    /// The folded headings that hide paragraph `index`: the fold it lies in and every folded parent.
    public static func hiding(_ index: Int, levels: [Int?], folded: Set<Int>) -> Set<Int> {
        var hiding = Set<Int>()
        var bound = levels[index] ?? .max
        for heading in stride(from: index - 1, through: 0, by: -1) {
            guard let level = levels[heading], level < bound else { continue }
            if folded.contains(heading) { hiding.insert(heading) }
            bound = level
        }
        return hiding
    }

    /// What is persisted for a heading: its text after how many earlier headings share it, so a renamed heading
    /// opens again and a duplicate keeps its own state.
    public static func keys(titles: [String]) -> [String] {
        var seen: [String: Int] = [:]
        return titles.map { title in
            let count = seen[title, default: 0]
            seen[title] = count + 1
            return "\(count):\(title)"
        }
    }
}
