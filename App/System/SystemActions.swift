import AppKit
import HelmCore
import IOKit.hidsystem

/// The system commands that act on running apps, media keys, preferences, and volumes.
enum SystemActions {
    /// Posts the key down and up a keyboard's media key sends; the system routes it to the app that plays.
    static func post(_ key: SystemCommand.MediaKey) throws {
        let code = switch key {
        case .playPause: NX_KEYTYPE_PLAY
        case .nextTrack: NX_KEYTYPE_NEXT
        case .previousTrack: NX_KEYTYPE_PREVIOUS
        }
        for state in [0xA, 0xB] {
            guard let event = NSEvent.otherEvent(
                with: .systemDefined, location: .zero, modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state << 8)),
                timestamp: 0, windowNumber: 0, context: nil, subtype: 8, data1: Int(code) << 16 | state << 8, data2: -1
            )?.cgEvent else {
                throw SystemCommandError("Failed to Create the Media Key Event", reason: .mediaKeyEventFailed)
            }
            event.post(tap: .cghidEventTap)
        }
    }

    /// `frontmost` is the app in front when the command started, before a confirmation alert could take focus.
    @MainActor
    static func run(_ action: SystemCommand.AppGroupAction, frontmost: pid_t?) async throws -> String? {
        let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
        let pids = Set(action.targets(
            among: apps.map { ($0.processIdentifier, $0.bundleIdentifier) }, frontmost: frontmost, helm: getpid()
        ))
        let targets = apps.filter { pids.contains($0.processIdentifier) }
        switch action {
        case .hideAllExceptFrontmost: targets.forEach { $0.hide() }
        case .unhideAll: targets.forEach { $0.unhide() }
        case .quitAll, .quitAllExceptFrontmost: targets.forEach { $0.terminate() }
        case .restartFrontmost: return try await restart(targets.first)
        }
        return nil
    }

    /// Waits up to 10 s for the app to quit, so one that asks to save keeps its window until the user answers.
    @MainActor
    private static func restart(_ app: NSRunningApplication?) async throws -> String {
        guard let app, let url = app.bundleURL else {
            throw SystemCommandError("No Frontmost App to Restart", reason: .noFrontmostApp)
        }
        let name = app.localizedName ?? url.deletingPathExtension().lastPathComponent
        app.terminate()
        for _ in 0..<100 where !app.isTerminated {
            try await Task.sleep(for: .milliseconds(100))
        }
        guard app.isTerminated else { throw SystemCommandError("\(name) Did Not Quit", reason: .appDidNotQuit) }
        _ = try await NSWorkspace.shared.openApplication(at: url, configuration: .init())
        return "Restarted \(name)"
    }

    /// Returns whether hidden files show now. Finder reads the preference only at launch, so it relaunches.
    static func toggleHiddenFiles() async throws -> Bool {
        let shown = !flip("AppleShowAllFiles", in: "com.apple.finder")
        try await ChildProcess.run(URL(fileURLWithPath: "/usr/bin/killall"), ["Finder"])
        return shown
    }

    static func toggleStageManager() {
        _ = flip("GloballyEnabled", in: "com.apple.WindowManager")
    }

    /// Unmounts and ejects every ejectable or removable volume, such as disk images and external drives. Tries each
    /// one, so a busy disk does not keep the rest mounted, then throws one error that names each disk that stayed.
    /// Returns the HUD when no disk is mounted, and nil after a full eject.
    static func ejectAllDisks() async throws -> String? {
        let keys: Set<URLResourceKey> = [.volumeIsEjectableKey, .volumeIsRemovableKey]
        let volumes = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: Array(keys), options: .skipHiddenVolumes
        ) ?? []
        let ejectable = volumes.filter { volume in
            let values = try? volume.resourceValues(forKeys: keys)
            return values?.volumeIsEjectable == true || values?.volumeIsRemovable == true
        }
        guard !ejectable.isEmpty else { return "No disks to eject" }
        let failures = await Task.detached {
            ejectable.compactMap { volume -> (text: String, error: NSError)? in
                do {
                    try NSWorkspace.shared.unmountAndEjectDevice(at: volume)
                    return nil
                } catch {
                    let name = (try? volume.resourceValues(forKeys: [.volumeNameKey]))?.volumeName
                        ?? volume.lastPathComponent
                    return ("Could not eject \(name): \(reason(error))", error as NSError)
                }
            }
        }.value
        guard let first = failures.first?.error else { return nil }
        // The HUD names each disk; the report holds only the counts and the first OSStatus, such as fBsyErr.
        throw SystemCommandError(
            failures.map(\.text).joined(separator: "; "), reason: .ejectFailed,
            status: first.domain == NSOSStatusErrorDomain ? Int32(truncatingIfNeeded: first.code) : nil,
            count: (failures.count, ejectable.count)
        )
    }

    /// The plain reason for a failed eject; a disk with open files fails with `fBsyErr`.
    private static func reason(_ error: Error) -> String {
        let error = error as NSError
        return error.domain == NSOSStatusErrorDomain && error.code == fBsyErr ? "in use" : error.localizedDescription
    }

    /// Writes the negation of a Boolean preference of another app and returns the old value.
    private static func flip(_ key: String, in domain: String) -> Bool {
        let old = CFPreferencesGetAppBooleanValue(key as CFString, domain as CFString, nil)
        CFPreferencesSetAppValue(key as CFString, (!old) as CFBoolean, domain as CFString)
        CFPreferencesAppSynchronize(domain as CFString)
        return old
    }
}
