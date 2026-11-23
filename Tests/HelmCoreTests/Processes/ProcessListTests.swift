import Darwin
import Foundation
import Testing
import HelmCore

struct ProcessListTests {
    private func record(_ pid: pid_t, _ name: String, cpu: Double? = nil, memory: UInt64? = nil) -> ProcessRecord {
        ProcessRecord(
            pid: pid, name: name, path: "/usr/local/bin/\(name)", uid: 501, cpuPercent: cpu, memoryBytes: memory
        )
    }

    private func pids(_ records: [ProcessRecord]) -> [pid_t] { records.map(\.pid) }

    @Test func anEmptyQuerySortsByCPUDescendingWithUnknownLast() {
        let records = [record(1, "a", cpu: 2), record(2, "b"), record(3, "c", cpu: 40), record(4, "d", cpu: 0)]
        #expect(pids(ProcessList.rows(records, query: "", sort: .cpu)) == [3, 1, 4, 2])
    }

    @Test func memorySortIgnoresCPU() {
        let records = [
            record(1, "a", cpu: 90, memory: 10), record(2, "b", cpu: 1, memory: 500), record(3, "c", cpu: 50)
        ]
        #expect(pids(ProcessList.rows(records, query: "", sort: .memory)) == [2, 1, 3])
    }

    @Test func tiesSortByNameThenPID() {
        let records = [record(9, "zsh", cpu: 1), record(7, "bash", cpu: 1), record(5, "zsh", cpu: 1), record(6, "x")]
        #expect(pids(ProcessList.rows(records, query: "", sort: .cpu)) == [7, 5, 9, 6])
    }

    @Test func aDigitQueryPutsTheExactPIDFirstThenPrefixesThenNames() {
        let records = [
            record(4123, "worker", cpu: 9), record(412, "launchd", cpu: 0), record(41, "other", cpu: 50),
            record(7, "app412", cpu: 1), record(8, "unrelated", cpu: 99)
        ]
        #expect(pids(ProcessList.rows(records, query: "412", sort: .cpu)) == [412, 4123, 7])
        #expect(pids(ProcessList.rows(records, query: "PID 412", sort: .cpu)) == [412, 4123, 7])
        #expect(pids(ProcessList.rows(records, query: "pid412", sort: .cpu)) == [412, 4123, 7])
    }

    @Test func aNameQueryMatchesFuzzilyAndDropsTheRest() {
        let records = [record(1, "Safari", cpu: 1), record(2, "Finder", cpu: 5), record(3, "SafariBookmarksSync")]
        let rows = ProcessList.rows(records, query: "safari", sort: .cpu)
        #expect(pids(rows) == [1, 3])
        #expect(pids(ProcessList.rows(records, query: "fndr", sort: .cpu)) == [2])
    }

    @Test func aHelperIsFoundByItsAppName() {
        let helper = ProcessRecord(
            pid: 30, name: "Code Helper",
            path: "/Applications/Visual Studio Code.app/Contents/Frameworks/Code Helper.app/Contents/MacOS/Code Helper",
            uid: 501
        )
        #expect(pids(ProcessList.rows([helper, record(31, "zsh")], query: "visual studio", sort: .cpu)) == [30])
    }

    @Test func aHelperShowsTheOutermostAppAsItsParentAndIcon() {
        let path = "/Applications/Foo.app/Contents/Frameworks/Bar.app/Contents/MacOS/Bar"
        let helper = ProcessRecord(pid: 30, name: "Bar", path: path, uid: 501)
        #expect(helper.appURL?.path == "/Applications/Foo.app")
        #expect(helper.parentAppName == "Foo")
        let row = RootItem(process: helper)
        #expect(row.subtitle == "PID 30 · Foo")
        #expect(row.icon == .file(URL(fileURLWithPath: "/Applications/Foo.app")))
    }

    @Test func anAppsOwnProcessHasNoParentAndAPlainExecutableHasNoApp() {
        let app = ProcessRecord(pid: 1, name: "Foo", path: "/Applications/Foo.app/Contents/MacOS/Foo", uid: 501)
        #expect(app.parentAppName == nil)
        #expect(RootItem(process: app).subtitle == "PID 1")
        let tool = record(2, "zsh")
        #expect(tool.appURL == nil)
        #expect(RootItem(process: tool).icon == .file(URL(fileURLWithPath: "/usr/local/bin/zsh")))
        #expect(RootItem(process: ProcessRecord(pid: 3, name: "kernel_task", path: nil, uid: 0)).icon
            == .symbol("gearshape"))
    }

    @Test func theUsageColumnShowsCPUAndMemory() {
        #expect(record(1, "a", cpu: 12.34, memory: 140 * 1_048_576).usageLabel == "12.3%   140 MB")
        #expect(record(1, "a", memory: 3 * 1_073_741_824).usageLabel == "3.0 GB")
        #expect(record(1, "a").usageLabel.isEmpty)
    }

    @Test func cpuPercentIsTheShareOfOneCore() {
        #expect(CPUUsage.percent(previousNanos: 1_000, currentNanos: 501_000, elapsedNanos: 1_000_000) == 50)
        #expect(CPUUsage.percent(previousNanos: 0, currentNanos: 2_000_000, elapsedNanos: 1_000_000) == 200)
        #expect(CPUUsage.percent(previousNanos: 5, currentNanos: 1, elapsedNanos: 10) == nil)
        #expect(CPUUsage.percent(previousNanos: 0, currentNanos: 1, elapsedNanos: 0) == nil)
    }
}
