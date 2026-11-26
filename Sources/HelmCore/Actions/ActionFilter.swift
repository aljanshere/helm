public enum ActionFilter {
    /// The sections unchanged for an empty filter. Otherwise one untitled section with the matching actions, best
    /// score of the title and keywords first, ties in panel order.
    public static func filter(_ sections: [ActionSection], by text: String, matcher: Matcher = Matcher())
        -> [ActionSection] {
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { return sections }
        let actions = sections.flatMap(\.actions)
        let typed = text.trimmingCharacters(in: .whitespaces)
        let candidates = actions.indices.flatMap { index in
            [(index: index, text: actions[index].title, isKeyword: false)]
                + actions[index].keywords.map { (index: index, text: $0, isKeyword: true) }
        }
        var scores = [Int?](repeating: nil, count: actions.count)
        for (candidate, score) in zip(candidates, matcher.scores(for: text, in: candidates.map(\.text))) {
            guard var score else { continue }
            // A typed code such as "fa" ranks Persian above the names that merely start with it, such as Faroese.
            if candidate.isKeyword, candidate.text.caseInsensitiveCompare(typed) == .orderedSame { score += 2 }
            guard score > scores[candidate.index] ?? Int.min else { continue }
            scores[candidate.index] = score
        }
        let matched = zip(actions, scores).enumerated().compactMap { index, pair in
            pair.1.map { (index: index, action: pair.0, score: $0) }
        }
        let sorted = matched.sorted { ($0.score, -$0.index) > ($1.score, -$1.index) }.map(\.action)
        return sorted.isEmpty ? [] : [ActionSection(title: nil, actions: sorted)]
    }
}
