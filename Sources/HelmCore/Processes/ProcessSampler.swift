import Darwin
import Foundation

public enum CPUUsage {
    /// The share of one core the process used between two samples, so a busy two-thread process can read 200%. Nil
    /// when no time passed or the counter went back, as when the pid now names a new process.
    public static func percent(previousNanos: UInt64, currentNanos: UInt64, elapsedNanos: UInt64) -> Double? {
        guard elapsedNanos > 0, currentNanos >= previousNanos else { return nil }
        return Double(currentNanos - previousNanos) / Double(elapsedNanos) * 100
    }
}

/// Reads every process Helm can see through libproc. Another user's process shows its pid, name, path, and uid,
/// but no CPU or memory.
public actor ProcessSampler {
    private struct Usage {
        let cpuNanos: UInt64
        let memoryBytes: UInt64
    }

    private let timebase: mach_timebase_info_data_t
    private var previous: (at: UInt64, cpuNanos: [pid_t: UInt64])?

    public init() {
        var timebase = mach_timebase_info_data_t()
        mach_timebase_info(&timebase)
        self.timebase = timebase
    }

    /// `appNames` maps a running app's pid to its localized name. CPU compares against the previous sample.
    public func sample(appNames: [pid_t: String]) -> [ProcessRecord] {
        let now = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
        let last = previous
        var cpuNanos: [pid_t: UInt64] = [:]
        let records = Self.allPIDs().compactMap { pid -> ProcessRecord? in
            var info = proc_bsdshortinfo()
            let size = Int32(MemoryLayout<proc_bsdshortinfo>.size)
            guard proc_pidinfo(pid, PROC_PIDT_SHORTBSDINFO, 0, &info, size) == size, info.pbsi_status != SZOMB
            else { return nil }
            let path = Self.path(of: pid)
            let comm = withUnsafeBytes(of: info.pbsi_comm) { String(bytes: $0.prefix { $0 != 0 }, encoding: .utf8) }
            let name = appNames[pid] ?? path.map { ($0 as NSString).lastPathComponent } ?? comm ?? String(pid)
            let usage = usage(of: pid)
            if let usage { cpuNanos[pid] = usage.cpuNanos }
            let cpu = usage.flatMap { usage in
                last.flatMap { last in
                    last.cpuNanos[pid].flatMap {
                        CPUUsage.percent(previousNanos: $0, currentNanos: usage.cpuNanos, elapsedNanos: now - last.at)
                    }
                }
            }
            return ProcessRecord(
                pid: pid, name: name, path: path, uid: info.pbsi_uid, cpuPercent: cpu, memoryBytes: usage?.memoryBytes
            )
        }
        previous = (now, cpuNanos)
        return records
    }

    private static func allPIDs() -> [pid_t] {
        let count = proc_listallpids(nil, 0)
        guard count > 0 else { return [] }
        // Room for processes that start between the two calls.
        var pids = [pid_t](repeating: 0, count: Int(count) + 64)
        let filled = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        return Array(pids.prefix(Int(max(filled, 0))))
    }

    private static func path(of pid: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        guard length > 0 else { return nil }
        return String(bytes: buffer.prefix(Int(length)).map { UInt8(bitPattern: $0) }, encoding: .utf8)
    }

    private func usage(of pid: pid_t) -> Usage? {
        var info = rusage_info_v4()
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
        }
        guard result == 0 else { return nil }
        let ticks = info.ri_user_time + info.ri_system_time
        return Usage(
            cpuNanos: ticks * UInt64(timebase.numer) / UInt64(timebase.denom), memoryBytes: info.ri_phys_footprint
        )
    }
}
