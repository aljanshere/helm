import Foundation

/// Finds names the user meant when the typed text has a typo. Spotlight cannot match typos, so one more query asks for
/// candidate names, and Helm keeps those whose start, or the start of one of their words, is a few edits from the text.
/// An edit adds, drops, or changes one letter, or swaps two neighbor letters (optimal string alignment distance).
public enum TypoMatch {
    /// The typo query runs only when the name queries listed fewer rows than this.
    public static let fewRows = 8
    /// The candidate query reads only this many letters of the text. A name within the allowed edits of the whole text
    /// is also within them of its start, so the names it misses would fail `edits` anyway.
    static let patternLength = 10

    /// No typo under 5 letters, 1 from 5 to 8 letters, and 2 from 9 letters on.
    public static func allowedEdits(forLength length: Int) -> Int {
        switch length {
        case ..<5: 0
        case 5...8: 1
        default: 2
        }
    }

    /// One Spotlight query for the names that might be within the allowed edits of the text, or nil when the text
    /// allows none. Each edit touches at most two neighbor letters, so a name within `k` edits matches the text with
    /// `k` of its letter pairs replaced by `*`, at the start of the name or of a word (the `w` flag). One query term
    /// stands for each choice of pairs.
    public static func predicate(for text: String) -> String? {
        let letters = Array(text.trimmingCharacters(in: .whitespaces))
        let edits = allowedEdits(forLength: letters.count)
        guard edits > 0 else { return nil }
        let head = Array(letters.prefix(patternLength))
        let pairs = Array(0..<(head.count - 1))
        let gaps = edits == 1 ? pairs.map { [$0] } : pairs.flatMap { first in
            pairs.filter { $0 >= first + 2 }.map { [first, $0] }
        }
        return gaps.map { starts in
            var pattern = ""
            var next = 0
            for start in starts {
                pattern += QueryEscaping.escape(String(head[next..<start])) + "*"
                next = start + 2
            }
            pattern += QueryEscaping.escape(String(head[next...]))
            return "kMDItemFSName == \"\(pattern)*\"cdw"
        }.joined(separator: " || ")
    }

    /// The fewest edits that turn `text` into the start of `name` or of one of its words, or nil when more than the
    /// text allows. Case and accents do not count. Words start as in `FileRanker.closeness`.
    public static func edits(of name: String, to text: String) -> Int? {
        let typed = fold(text)
        let allowed = allowedEdits(forLength: typed.count)
        guard allowed > 0 else { return nil }
        var letters: [Character] = []
        var starts: [Int] = []
        var before: Character?
        for character in name {
            let startsWord = before.map { before in
                !before.isLetter && !before.isNumber || before.isLetter != character.isLetter
                    || before.isLowercase && character.isUppercase
            } ?? true
            if startsWord, character.isLetter || character.isNumber { starts.append(letters.count) }
            letters += fold(String(character))
            before = character
        }
        let best = starts.map { prefixDistance(typed, letters[$0...], limit: allowed) }.min()
        return best.flatMap { $0 <= allowed ? $0 : nil }
    }

    /// The offsets of the `limit` names closest to `text`, fewest edits first, then shortest, as `FileRanker` orders
    /// typo matches. Every name counts, so the meant name is kept however many farther ones come before it. Nil once
    /// `isWanted` turns false, so a scan of thousands of names does not hold up the next keystroke's search.
    public static func closest(
        _ names: some Sequence<String?>, to text: String, limit: Int, while isWanted: () -> Bool
    ) -> [Int]? {
        var found: [(index: Int, rank: (edits: Int, length: Int))] = []
        for (index, name) in names.enumerated() {
            guard isWanted() else { return nil }
            guard let name, let edits = edits(of: name, to: text) else { continue }
            found.append((index, (edits, name.count)))
        }
        return found.sorted { ($0.rank.edits, $0.rank.length, $0.index) < ($1.rank.edits, $1.rank.length, $1.index) }
            .prefix(limit).map(\.index)
    }

    private static func fold(_ text: String) -> [Character] {
        Array(text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil))
    }

    /// The fewest edits that turn `text` into some start of `name`, looking at starts up to `limit` letters longer.
    static func prefixDistance(_ text: [Character], _ name: ArraySlice<Character>, limit: Int) -> Int {
        let name = Array(name.prefix(text.count + limit))
        var rows = [Array(0...name.count)]
        for row in 1...text.count {
            var current = [row] + Array(repeating: 0, count: name.count)
            for column in name.indices.map({ $0 + 1 }) {
                let changes = text[row - 1] == name[column - 1] ? 0 : 1
                current[column] = min(rows[row - 1][column] + 1, current[column - 1] + 1,
                                      rows[row - 1][column - 1] + changes)
                if row > 1, column > 1, text[row - 1] == name[column - 2], text[row - 2] == name[column - 1] {
                    current[column] = min(current[column], rows[row - 2][column - 2] + 1)
                }
            }
            rows.append(current)
        }
        return rows[text.count].min() ?? text.count
    }
}
