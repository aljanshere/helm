import AppKit
import HelmCore
import os

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let appLog = Logger(subsystem: "com.aljan.helm", category: "app")
    private let perfLog = Logger(subsystem: "com.aljan.helm", category: "perf")

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        let bundleIdentifier = Bundle.main.bundleIdentifier ?? "com.aljan.helm"
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier)
            .filter { $0.processIdentifier != ownPID }
        guard others.isEmpty else {
            appLog.notice("already running, exiting")
            exit(0)
        }
        do {
            _ = try DataDirectory.resolve(
                environment: ProcessInfo.processInfo.environment,
                bundleIdentifier: bundleIdentifier
            )
        } catch {
            appLog.fault("data directory failed: \(error.localizedDescription, privacy: .public)")
            exit(1)
        }
        appLog.notice("""
            permissions accessibility=\(AXIsProcessTrusted()) \
            input_monitoring=\(CGPreflightListenEventAccess()) \
            screen_recording=\(CGPreflightScreenCaptureAccess())
            """)
        perfLog.notice("launcher.ready launcher_ready_ms=\(Self.millisecondsSinceProcessStart())")
    }

    private static func millisecondsSinceProcessStart() -> Int {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&mib, 4, &info, &size, nil, 0) == 0 else { return -1 }
        let start = info.kp_proc.p_un.__p_starttime
        let started = Double(start.tv_sec) + Double(start.tv_usec) / 1_000_000
        return Int((Date().timeIntervalSince1970 - started) * 1000)
    }
}
