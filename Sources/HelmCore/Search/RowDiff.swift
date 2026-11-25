/// The rows a list replaces to go from `old` to `new`: those between the runs both share at the start and at the end.
/// The list keeps the views of the shared rows, because re-adding a row view costs a full layout.
public enum RowDiff {
    public static func replaced<T: Equatable>(_ old: [T], _ new: [T]) -> (removed: Range<Int>, inserted: Range<Int>) {
        let head = zip(old, new).prefix { $0 == $1 }.count
        let tail = zip(old[head...].reversed(), new[head...].reversed()).prefix { $0 == $1 }.count
        return (head..<(old.count - tail), head..<(new.count - tail))
    }
}
