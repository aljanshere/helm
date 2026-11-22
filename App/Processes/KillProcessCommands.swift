import AppKit
import HelmCore

enum KillProcessCommand {
    static let id = CommandID("helm.kill-process")
    static let icon = IconRef.tile(symbol: "xmark.octagon.fill", group: .system)
    static let table = [
        Command(
            id: id, title: "Kill Process", subtitle: "System", icon: icon,
            keywords: ["kill", "process", "pid", "task", "force quit"]
        )
    ]
}

private enum ProcessAction: String {
    case kill, forceKill, killAll, copyPath, copyPID, showInFinder
}

enum ProcessActions {
    static func actions(for record: ProcessRecord) -> [Action] {
        let paths: [Action] = record.path == nil ? [] : [
            Action(
                id: ProcessAction.copyPath.rawValue, title: "Copy Path", shortcut: ShortcutTable.keys(for: .copy)
            ),
            Action(id: ProcessAction.showInFinder.rawValue, title: "Show in Finder")
        ]
        return [
            Action(
                id: ProcessAction.kill.rawValue, title: "Kill Process",
                shortcut: ShortcutTable.keys(for: .primaryAction)
            ),
            Action(
                id: ProcessAction.forceKill.rawValue, title: "Force Kill Process",
                shortcut: ShortcutTable.keys(for: .secondaryAction), style: .destructive
            ),
            Action(id: ProcessAction.killAll.rawValue, title: "Kill All “\(record.name)”", style: .destructive)
        ] + paths + [Action(id: ProcessAction.copyPID.rawValue, title: "Copy PID")]
    }
}

extension PanelController {
    func processScreen(for command: CommandID) -> (any PushedScreen)? {
        guard command == KillProcessCommand.id else { return nil }
        let screen = KillProcessScreen()
        screen.results.onSelectionChange = { [unowned self] in selectionChanged() }
        screen.onActionItemChange = { [unowned self] in updateFooter() }
        return screen
    }

    /// A held key never kills twice: a key that began before the panel showed or before the list refreshed after a
    /// kill, or a repeat, runs nothing. On the list, `actionItem` already limits ↵ and a footer click to a row that
    /// shows.
    func runProcessAction(_ action: Action, on record: ProcessRecord) {
        closeActionPanel()
        guard let screen = navigation.top?.content as? KillProcessScreen else { return }
        if let event = NSApp.currentEvent, event.type == .keyDown,
           ![AlertKeyGate(shownAt: panel.shownAt), screen.killGate].allSatisfy({ gate in
               gate.admits(pressedAt: event.timestamp, isRepeat: event.isARepeat)
           }) {
            return
        }
        switch ProcessAction(rawValue: action.id) {
        case .kill: plan(.one(record), signal: .terminate, from: record, on: screen)
        case .forceKill: plan(.one(record), signal: .kill, from: record, on: screen)
        case .killAll:
            let same = KillRules.sameName(record, in: screen.records, ownPID: getpid(), ownUID: getuid())
            plan(.allNamed(record.name, same), signal: .terminate, from: record, on: screen)
        case .copyPath: record.path.map { copy($0, hud: "Copied Path") }
        case .copyPID: copy(String(record.pid), hud: "Copied PID")
        case .showInFinder:
            guard let path = record.path else { return }
            send(.commandRan(closesWindow: true, at: Date()))
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
        case nil: break
        }
    }

    /// `row` is the row the action ran on. The alert keeps the target it opened with, so a refresh while it shows never
    /// changes what it ends; a process that ended meanwhile fails as already ended.
    private func plan(_ target: KillTarget, signal: KillSignal, from row: ProcessRecord, on screen: KillProcessScreen) {
        switch KillRules.plan(target, signal: signal, ownPID: getpid(), ownUID: getuid()) {
        case .refuse(let title):
            toast.show("\(title)", style: .failure)
        case .confirm(let title, let message, let confirmTitle):
            confirmAlert.onCancel = { [unowned self] in
                dismissAlert()
                log.notice("alert.cancelled")
            }
            confirmAlert.onConfirm = { [unowned self, weak screen] in
                dismissAlert()
                guard let screen else { return }
                kill(target, signal: signal, from: row, on: screen)
            }
            confirmAlert.show(title: title, message: message, confirmTitle: confirmTitle, over: panel)
            log.notice("alert.shown title=\(title, privacy: .public)")
        }
    }

    /// Sends the signal, then after SIGTERM checks for up to 1 second off the main thread whether the processes
    /// ended, because a process can catch SIGTERM and keep running. The panel stays open and the list refreshes.
    private func kill(_ target: KillTarget, signal: KillSignal, from row: ProcessRecord, on screen: KillProcessScreen) {
        let (name, records) = switch target {
        case .one(let record): (record.name, [record])
        case .allNamed(let name, let records): (name, records)
        }
        let signalName = signal == .terminate ? "term" : "kill"
        screen.killSent(from: row)
        let failures = records.compactMap { record -> KillFailure? in
            guard case .failure(let failure) = ProcessKiller.send(signal, to: record.pid) else { return nil }
            return failure
        }
        // Kill All reports a failure only when every process failed; the ones that ended are the point.
        if let failure = failures.first, failures.count == records.count {
            let result = Self.logResult(failure)
            log.notice("process.kill signal=\(signalName, privacy: .public) result=\(result, privacy: .public)")
            toast.show("\(ProcessKiller.failureTitle(failure, name: name))", style: .failure)
            return screen.refresh()
        }
        let pids = records.map(\.pid)
        Task { [weak self, weak screen] in
            let stillRunning = signal == .terminate
                ? await Task.detached { await Self.anyAlive(pids) }.value
                : false
            let result = stillRunning ? "still_running" : "ok"
            self?.log.notice("process.kill signal=\(signalName, privacy: .public) result=\(result, privacy: .public)")
            if stillRunning {
                self?.toast.show("\(name) Is Still Running", style: .warning)
            } else {
                self?.toast.show("Killed \(name)", style: .success)
            }
            screen?.refresh()
        }
    }

    private nonisolated static func anyAlive(_ pids: [pid_t]) async -> Bool {
        let deadline = ContinuousClock.now + .seconds(1)
        while pids.contains(where: ProcessKiller.isAlive) {
            guard ContinuousClock.now < deadline else { return true }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return false
    }

    private static func logResult(_ failure: KillFailure) -> String {
        switch failure {
        case .notPermitted: "eperm"
        case .noSuchProcess: "esrch"
        case .other(let code): "errno_\(code)"
        }
    }
}
