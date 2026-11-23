import HelmctlKit
import Testing

struct ScrollReadingsTests {
    private func heard(_ atMS: Double, points: Int64, helm: Bool = true, continuous: Bool = false) -> HeardScroll {
        HeardScroll(
            atMS: atMS, lines: (0, 0), points: (points, 0), isContinuous: continuous, isHelms: helm, targetPID: 42
        )
    }

    @Test func aSmoothedTickReadsAsManyHelmEventsWhoseSumIsTheDistance() {
        let events = [heard(1, points: -12), heard(9, points: -10), heard(17, points: -8), heard(250, points: -1)]
        let report = ScrollReport(ticksMS: [0], heard: events)
        #expect(report.heard == 4)
        #expect(report.helmEvents == 4)
        #expect(report.sumPoints.vertical == -31)
        #expect(report.spanMS == 249)
        #expect(report.latenciesMS == [1])
    }

    @Test func eachTickGetsTheFirstEventHeardBeforeTheNextTick() {
        let events = [heard(3, points: 1), heard(15, points: 1), heard(44, points: 1)]
        let report = ScrollReport(ticksMS: [0, 20, 40], heard: events)
        #expect(report.latenciesMS == [3, nil, 4])
    }

    @Test func aPassedContinuousScrollCountsNoHelmEvents() {
        let events = [0.0, 20].map { heard($0, points: 10, helm: false, continuous: true) }
        let report = ScrollReport(ticksMS: [0, 20], heard: events)
        #expect(report.helmEvents == 0)
        #expect(report.continuous == 2)
        #expect(report.sumPoints.vertical == 20)
    }

    @Test func nothingHeardReportsNoLatency() {
        let report = ScrollReport(ticksMS: [0], heard: [])
        #expect(report.heard == 0)
        #expect(report.spanMS == 0)
        #expect(report.latenciesMS == [nil])
    }
}
