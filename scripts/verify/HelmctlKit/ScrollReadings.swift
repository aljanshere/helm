import Foundation

/// One scroll event a listen-only tap after every session tap heard: what apps receive.
public struct HeardScroll: Sendable {
    /// Milliseconds since the first tick was posted.
    public let atMS: Double
    public let lines: (vertical: Int64, horizontal: Int64)
    public let points: (vertical: Int64, horizontal: Int64)
    public let isContinuous: Bool
    /// True when Helm posted it, by Helm's marker in the event's source user data.
    public let isHelms: Bool
    public let targetPID: Int64

    public init(
        atMS: Double, lines: (Int64, Int64), points: (Int64, Int64), isContinuous: Bool, isHelms: Bool, targetPID: Int64
    ) {
        self.atMS = atMS
        self.lines = lines
        self.points = points
        self.isContinuous = isContinuous
        self.isHelms = isHelms
        self.targetPID = targetPID
    }
}

/// What `helmctl scroll` prints about the events apps received for its ticks.
public struct ScrollReport: Sendable {
    public let heard: Int
    public let helmEvents: Int
    public let continuous: Int
    public let sumPoints: (vertical: Int64, horizontal: Int64)
    public let sumLines: (vertical: Int64, horizontal: Int64)
    /// First heard event to last, in milliseconds.
    public let spanMS: Double
    /// For each tick, the time from its post to the first event heard after it, nil when none came before the next.
    public let latenciesMS: [Double?]

    public init(ticksMS: [Double], heard events: [HeardScroll]) {
        heard = events.count
        helmEvents = events.filter(\.isHelms).count
        continuous = events.filter(\.isContinuous).count
        sumPoints = events.reduce((0, 0)) { ($0.0 + $1.points.vertical, $0.1 + $1.points.horizontal) }
        sumLines = events.reduce((0, 0)) { ($0.0 + $1.lines.vertical, $0.1 + $1.lines.horizontal) }
        spanMS = (events.last?.atMS ?? 0) - (events.first?.atMS ?? 0)
        latenciesMS = ticksMS.indices.map { index in
            let next = ticksMS.indices.contains(index + 1) ? ticksMS[index + 1] : .infinity
            return events.first { $0.atMS >= ticksMS[index] && $0.atMS < next }.map { $0.atMS - ticksMS[index] }
        }
    }
}
