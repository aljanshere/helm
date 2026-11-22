import Darwin

public enum KillSignal: Sendable {
    /// SIGTERM, which the process can catch to quit cleanly.
    case terminate
    /// SIGKILL, which ends the process at once.
    case kill

    var number: Int32 {
        switch self {
        case .terminate: SIGTERM
        case .kill: SIGKILL
        }
    }
}

public enum KillTarget: Sendable {
    case one(ProcessRecord)
    /// Every process of the user with that name, without Helm.
    case allNamed(String, [ProcessRecord])
}

public enum KillPlan: Equatable, Sendable {
    /// The title of the failure toast.
    case refuse(String)
    case confirm(title: String, message: String, confirmTitle: String)
}

public enum KillRules {
    private static let systemPrefixes = ["/System/", "/usr/", "/bin/", "/sbin/", "/Library/Apple/"]

    /// Helm never kills itself. Every kill asks first and names the process and its PID, so a refresh that moves rows
    /// never decides what ends.
    public static func plan(_ target: KillTarget, signal: KillSignal, ownPID: pid_t, ownUID: uid_t) -> KillPlan {
        switch target {
        case .one(let record):
            if record.pid == ownPID { return .refuse("Helm Cannot Kill Itself") }
            let named = "“\(record.name)” (PID \(record.pid))"
            let isSystem = isSystem(record, ownUID: ownUID)
            switch (signal, isSystem) {
            case (.terminate, false):
                return .confirm(
                    title: "Kill \(record.name)?",
                    message: "\(named) gets a signal to quit and can save its work first.",
                    confirmTitle: "Kill Process"
                )
            case (.terminate, true):
                return .confirm(
                    title: "Kill System Process",
                    message: "\(named) is a system process. Killing it can make macOS unstable.",
                    confirmTitle: "Kill Process"
                )
            case (.kill, _):
                let warning = isSystem ? " It is a system process, and killing it can make macOS unstable." : ""
                return .confirm(
                    title: "Force Kill Process",
                    message: "\(named) ends at once and loses unsaved changes.\(warning)",
                    confirmTitle: "Force Kill"
                )
            }
        case .allNamed(let name, let records):
            let count = records.filter { $0.pid != ownPID && $0.uid == ownUID }.count
            guard count > 0 else { return .refuse("No Processes Named \(name) to Kill") }
            let noun = count == 1 ? "process" : "processes"
            return .confirm(
                title: "Kill All “\(name)”", message: "This sends a kill to \(count) \(noun) named “\(name)”.",
                confirmTitle: "Kill All"
            )
        }
    }

    /// Built-in apps such as Chess, and Safari in its cryptex, which sit under `/System` but are ordinary apps.
    private static let builtInAppPrefixes = [
        "/System/Applications/", "/System/Volumes/Preboot/Cryptexes/App/System/Applications/"
    ]

    /// Another user's process, or one whose executable sits in a macOS system folder outside the built-in apps.
    public static func isSystem(_ record: ProcessRecord, ownUID: uid_t) -> Bool {
        guard record.uid == ownUID else { return true }
        guard let path = record.path, !builtInAppPrefixes.contains(where: path.hasPrefix) else { return false }
        return systemPrefixes.contains { path.hasPrefix($0) }
    }

    /// Every record with that name and my uid, without Helm.
    public static func sameName(
        _ record: ProcessRecord, in records: [ProcessRecord], ownPID: pid_t, ownUID: uid_t
    ) -> [ProcessRecord] {
        records.filter { $0.name == record.name && $0.uid == ownUID && $0.pid != ownPID }
    }
}

public enum KillFailure: Error, Equatable, Sendable {
    case notPermitted, noSuchProcess, other(Int32)
}

public enum ProcessKiller {
    public static func send(_ signal: KillSignal, to pid: pid_t) -> Result<Void, KillFailure> {
        guard Darwin.kill(pid, signal.number) != 0 else { return .success(()) }
        switch errno {
        case EPERM: return .failure(.notPermitted)
        case ESRCH: return .failure(.noSuchProcess)
        case let code: return .failure(.other(code))
        }
    }

    /// A process that has ended but whose parent has not reaped it yet counts as ended.
    public static func isAlive(_ pid: pid_t) -> Bool {
        guard Darwin.kill(pid, 0) == 0 || errno == EPERM else { return false }
        var info = proc_bsdshortinfo()
        let size = Int32(MemoryLayout<proc_bsdshortinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDT_SHORTBSDINFO, 0, &info, size) == size else { return true }
        return info.pbsi_status != SZOMB
    }

    public static func failureTitle(_ failure: KillFailure, name: String) -> String {
        switch failure {
        case .notPermitted: "Not Permitted to Kill \(name)"
        case .noSuchProcess: "\(name) Already Ended"
        case .other(let code): "Failed to Kill \(name) (\(String(cString: strerror(code))))"
        }
    }
}
