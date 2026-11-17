public enum ActionFilter {
    /// The sections unchanged for an empty filter. Otherwise one untitled section with the matching actions, best
    /// score first, ties in panel order.
    public static func filter(_ sections: [ActionSection], by text: String, matcher: Matcher = Matcher())
        -> [ActionSection] {
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { return sections }
        let actions = sections.flatMap(\.actions)
        let scores = matcher.scores(for: text, in: actions.map(\.title))
        let matched = zip(actions, scores).enumerated().compactMap { index, pair in
            pair.1.map { (index: index, action: pair.0, score: $0) }
        }
        let sorted = matched.sorted { ($0.score, -$0.index) > ($1.score, -$1.index) }.map(\.action)
        return sorted.isEmpty ? [] : [ActionSection(title: nil, actions: sorted)]
    }
}
