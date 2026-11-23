import Darwin
import Foundation
import Testing
import HelmCore

struct KillRulesTests {
    private let ownPID: pid_t = 100
    private let ownUID: uid_t = 501

    private func record(
        _ pid: pid_t, _ name: String = "worker", uid: uid_t = 501, path: String? = nil
    ) -> ProcessRecord {
        ProcessRecord(pid: pid, name: name, path: path ?? "/Users/me/bin/\(name)", uid: uid)
    }

    private func plan(_ target: KillTarget, _ signal: KillSignal) -> KillPlan {
        KillRules.plan(target, signal: signal, ownPID: ownPID, ownUID: ownUID)
    }

    private func failure(of result: Result<Void, KillFailure>) -> KillFailure? {
        if case .failure(let failure) = result { failure } else { nil }
    }

    private func isConfirm(_ plan: KillPlan) -> Bool {
        if case .confirm = plan { true } else { false }
    }

    @Test func helmRefusesToKillItself() {
        #expect(plan(.one(record(ownPID, "Helm")), .terminate) == .refuse("Helm Cannot Kill Itself"))
        #expect(plan(.one(record(ownPID, "Helm")), .kill) == .refuse("Helm Cannot Kill Itself"))
    }

    @Test func aPlainKillAsksNamingTheProcessAndItsPID() {
        #expect(plan(.one(record(200)), .terminate) == .confirm(
            title: "Kill worker?", message: "“worker” (PID 200) gets a signal to quit and can save its work first.",
            confirmTitle: "Kill Process"
        ))
    }

    @Test func everyOneProcessAlertNamesThePID() {
        for (record, signal) in [(record(200), KillSignal.kill), (record(201, uid: 0), .terminate)] {
            guard case .confirm(_, let message, _) = plan(.one(record), signal) else {
                Issue.record("expected a confirm")
                continue
            }
            #expect(message.contains("(PID \(record.pid))"))
        }
    }

    @Test func aForceKillAlwaysConfirms() {
        #expect(isConfirm(plan(.one(record(200)), .kill)))
    }

    @Test func aKillOfASystemProcessConfirmsEvenForSIGTERM() {
        #expect(isConfirm(plan(.one(record(200, uid: 0)), .terminate)))
        let dock = record(201, path: "/System/Library/CoreServices/Dock.app/Contents/MacOS/Dock")
        #expect(isConfirm(plan(.one(dock), .terminate)))
        #expect(isConfirm(plan(.one(record(202, path: "/usr/sbin/cfprefsd")), .terminate)))
    }

    @Test func systemMeansAnotherUserOrASystemFolder() {
        #expect(KillRules.isSystem(record(1, uid: 0), ownUID: ownUID))
        #expect(KillRules.isSystem(record(1, path: "/Library/Apple/usr/bin/x"), ownUID: ownUID))
        #expect(!KillRules.isSystem(record(1, path: "/Applications/Foo.app/Contents/MacOS/Foo"), ownUID: ownUID))
        #expect(!KillRules.isSystem(ProcessRecord(pid: 1, name: "x", path: nil, uid: ownUID), ownUID: ownUID))
    }

    @Test func aBuiltInAppIsNotASystemProcess() {
        let chess = record(203, "Chess", path: "/System/Applications/Chess.app/Contents/MacOS/Chess")
        #expect(!KillRules.isSystem(chess, ownUID: ownUID))
        let safari = "/System/Volumes/Preboot/Cryptexes/App/System/Applications/Safari.app/Contents/MacOS/Safari"
        #expect(!KillRules.isSystem(record(204, "Safari", path: safari), ownUID: ownUID))
        #expect(KillRules.isSystem(record(205, "Chess", uid: 0, path: chess.path), ownUID: ownUID))
    }

    @Test func killAllTakesMyProcessesOfThatNameWithoutHelm() {
        let records = [
            record(200, "Helper"), record(201, "Helper"), record(202, "Helper", uid: 0), record(ownPID, "Helper"),
            record(203, "Other")
        ]
        let same = KillRules.sameName(records[0], in: records, ownPID: ownPID, ownUID: ownUID)
        #expect(same.map(\.pid) == [200, 201])
    }

    @Test func killAllConfirmsWithTheCount() {
        let plan = plan(.allNamed("Helper", [record(200, "Helper"), record(201, "Helper")]), .terminate)
        guard case .confirm(_, let message, _) = plan else {
            Issue.record("expected a confirm, got \(plan)")
            return
        }
        #expect(message.contains("2 processes"))
    }

    @Test func killAllWithNothingLeftRefuses() {
        guard case .refuse = plan(.allNamed("Helm", [record(ownPID, "Helm")]), .terminate) else {
            Issue.record("expected a refusal")
            return
        }
    }

    @Test func failuresNameTheProcess() {
        #expect(ProcessKiller.failureTitle(.notPermitted, name: "launchd") == "Not Permitted to Kill launchd")
        #expect(ProcessKiller.failureTitle(.noSuchProcess, name: "sleep") == "sleep Already Ended")
        #expect(ProcessKiller.failureTitle(.other(EINVAL), name: "x").hasPrefix("Failed to Kill x"))
    }

    @Test func aMissingProcessFailsAsAlreadyEnded() {
        let process = spawnedSleep()
        let pid = process.processIdentifier
        process.terminate()
        process.waitUntilExit()
        #expect(failure(of: ProcessKiller.send(.terminate, to: pid)) == .noSuchProcess)
        #expect(!ProcessKiller.isAlive(pid))
    }

    @Test func killingLaunchdIsNotPermitted() {
        #expect(failure(of: ProcessKiller.send(.terminate, to: 1)) == .notPermitted)
        #expect(ProcessKiller.isAlive(1))
    }

    @Test func terminateEndsASpawnedProcess() async throws {
        let process = spawnedSleep()
        defer { if process.isRunning { process.terminate() } }
        let pid = process.processIdentifier
        #expect(ProcessKiller.isAlive(pid))
        #expect(failure(of: ProcessKiller.send(.terminate, to: pid)) == nil)
        let deadline = Date().addingTimeInterval(2)
        while ProcessKiller.isAlive(pid), Date() < deadline { try await Task.sleep(for: .milliseconds(20)) }
        #expect(!ProcessKiller.isAlive(pid))
    }

    @Test func theSamplerFindsASpawnedProcessByName() async {
        let process = spawnedSleep()
        defer { process.terminate() }
        let sampler = ProcessSampler()
        let records = await sampler.sample(appNames: [:])
        let found = records.first { $0.pid == process.processIdentifier }
        #expect(found?.name == "sleep")
        #expect(found?.path == "/bin/sleep")
        #expect(found?.uid == getuid())
        #expect(found?.memoryBytes ?? 0 > 0)
        #expect(found?.cpuPercent == nil)
        let second = await sampler.sample(appNames: [:])
        #expect(second.first { $0.pid == process.processIdentifier }?.cpuPercent != nil)
    }
}

private func spawnedSleep() -> Process {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/bin/sleep")
    process.arguments = ["60"]
    try? process.run()
    return process
}
