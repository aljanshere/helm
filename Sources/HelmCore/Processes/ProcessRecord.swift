import Darwin
import Foundation

/// A running process as Kill Process lists it.
public struct ProcessRecord: Hashable, Sendable {
    public let pid: pid_t
    /// The localized app name for a running app, else the executable's file name, else the kernel's short name.
    public let name: String
    public let path: String?
    /// The outermost `.app` bundle that holds `path`, so a helper deep inside an app shows that app.
    public let appURL: URL?
    /// The enclosing app's name when it differs from `name`, as for a helper.
    public let parentAppName: String?
    public let uid: uid_t
    /// Nil until two samples, or when the process belongs to another user.
    public let cpuPercent: Double?
    /// The physical footprint, nil when unreadable.
    public let memoryBytes: UInt64?

    public init(
        pid: pid_t, name: String, path: String?, uid: uid_t, cpuPercent: Double? = nil, memoryBytes: UInt64? = nil
    ) {
        self.pid = pid
        self.name = name
        self.path = path
        self.uid = uid
        self.cpuPercent = cpuPercent
        self.memoryBytes = memoryBytes
        appURL = path.flatMap(Self.enclosingApp)
        let appName = appURL?.deletingPathExtension().lastPathComponent
        parentAppName = appName == name ? nil : appName
    }

    static func enclosingApp(of path: String) -> URL? {
        let components = path.split(separator: "/", omittingEmptySubsequences: false)
        guard let index = components.dropLast().firstIndex(where: { $0.hasSuffix(".app") }) else { return nil }
        return URL(fileURLWithPath: components[...index].joined(separator: "/"))
    }

    /// The right column: CPU and memory, each left out while unknown, such as `12.3%   140 MB`.
    public var usageLabel: String {
        let cpu = cpuPercent.map { String(format: "%.1f%%", $0) }
        let memory = memoryBytes.map { bytes in
            let megabytes = Double(bytes) / 1_048_576
            return megabytes < 1024 ? String(format: "%.0f MB", megabytes) : String(format: "%.1f GB", megabytes / 1024)
        }
        return [cpu, memory].compactMap(\.self).joined(separator: "   ")
    }
}

public enum ProcessSort: String, CaseIterable, Sendable {
    case cpu, memory

    func value(of record: ProcessRecord) -> Double? {
        switch self {
        case .cpu: record.cpuPercent
        case .memory: record.memoryBytes.map(Double.init)
        }
    }

    /// Descending by the sort key, unknown values last, ties by name and then pid.
    func precedes(_ lhs: ProcessRecord, _ rhs: ProcessRecord) -> Bool {
        switch (value(of: lhs), value(of: rhs)) {
        case let (left?, right?) where left != right: return left > right
        case (.some, nil): return true
        case (nil, .some): return false
        default:
            let order = lhs.name.localizedStandardCompare(rhs.name)
            return order == .orderedSame ? lhs.pid < rhs.pid : order == .orderedAscending
        }
    }
}

public enum ProcessList {
    private static let matcher = Matcher()

    /// Empty query: by the sort key. All digits, with or without a leading "PID": the exact pid, then pid prefixes,
    /// then name matches. Other text: by match score on the name and subtitle, ties by the sort key.
    public static func rows(_ records: [ProcessRecord], query: String, sort: ProcessSort) -> [ProcessRecord] {
        var text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return records.sorted(by: sort.precedes) }
        let number = text.lowercased().hasPrefix("pid") ? text.dropFirst(3).trimmingCharacters(in: .whitespaces) : text
        if !number.isEmpty, number.allSatisfy(\.isASCII), number.allSatisfy(\.isNumber) { text = number }
        guard text.allSatisfy(\.isASCII), text.allSatisfy(\.isNumber) else {
            let matches = matcher.matches(for: text, in: records.map(RootItem.init(process:)))
            return ranked(matches.compactMap { match in
                guard case .process(let record) = match.item.kind else { return nil }
                return (record, match.match.score)
            }, sort: sort)
        }
        let exact = records.filter { String($0.pid) == text }
        let prefixed = records.filter { String($0.pid).hasPrefix(text) && String($0.pid) != text }
            .sorted(by: sort.precedes)
        let rest = records.filter { !String($0.pid).hasPrefix(text) }
        let named = zip(rest, matcher.scores(for: text, in: rest.map(\.name))).compactMap { record, score in
            score.map { (record, $0) }
        }
        return exact + prefixed + ranked(named, sort: sort)
    }

    private static func ranked(_ scored: [(ProcessRecord, Int)], sort: ProcessSort) -> [ProcessRecord] {
        scored.sorted { lhs, rhs in lhs.1 != rhs.1 ? lhs.1 > rhs.1 : sort.precedes(lhs.0, rhs.0) }.map(\.0)
    }
}
