import Darwin
import Foundation
import Synchronization

/// Pings the main thread every `threshold` from a background thread. A ping still unanswered after `threshold`
/// reports a hang once, with the main thread's stack at that moment.
enum HangWatchdog {
    static let threshold: TimeInterval = 2

    private final class Ping: Sendable {
        let answered = Atomic(false)
    }

    /// Bumped as a blocking wait starts and as it ends, so it is odd while one runs.
    private static let waits = Atomic<UInt64>(0)

    /// Runs `body`, which blocks its thread on purpose, such as the wait for reports before `exit`; on the main
    /// thread, a ping that overlaps it is not a hang.
    static func excusing<T>(_ body: () -> T) -> T {
        guard Thread.isMainThread else { return body() }
        waits.add(1, ordering: .sequentiallyConsistent)
        defer { waits.add(1, ordering: .sequentiallyConsistent) }
        return body()
    }

    /// Pings the main thread once and waits `threshold`. True when it did not answer, the Mac stayed awake, and no
    /// excused wait overlapped.
    static func missedPing(threshold: TimeInterval) -> Bool {
        let ping = Ping()
        let waitsBefore = waits.load(ordering: .sequentiallyConsistent)
        let awake = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
        let wall = clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)
        DispatchQueue.main.async { ping.answered.store(true, ordering: .relaxed) }
        Thread.sleep(forTimeInterval: threshold)
        // The Mac slept during the wait when the clock that counts sleep ran well ahead of the one that does not;
        // the main thread had no chance to answer then.
        let slept = clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW) - wall
            > clock_gettime_nsec_np(CLOCK_UPTIME_RAW) - awake + 500_000_000
        let excused = !waitsBefore.isMultiple(of: 2) || waits.load(ordering: .sequentiallyConsistent) != waitsBefore
        return !ping.answered.load(ordering: .relaxed) && !slept && !excused
    }

    /// Call on the main thread.
    static func start() {
        let main = pthread_mach_thread_np(pthread_self())
        let thread = Thread {
            var reported = false
            while true {
                guard missedPing(threshold: threshold) else {
                    reported = false
                    continue
                }
                guard !reported else { continue }
                reported = true
                let frames = MainThreadStack.capture(main).map(Symbols.frame)
                ErrorReports.record(ErrorReport(
                    kind: .hang, level: .error, message: "The main thread did not answer for 2 s", frames: frames
                ))
            }
        }
        thread.name = "com.aljan.helm.hang-watchdog"
        thread.qualityOfService = .utility
        thread.start()
    }
}

/// Walks a suspended thread's frame pointers. Nothing between suspend and resume allocates, because the suspended
/// thread may hold the malloc lock.
enum MainThreadStack {
    static let maxFrames = 128

    static func capture(_ thread: thread_t) -> [UInt] {
        #if arch(arm64)
        let buffer = UnsafeMutablePointer<UInt>.allocate(capacity: maxFrames)
        defer { buffer.deallocate() }
        var count = 0
        guard thread_suspend(thread) == KERN_SUCCESS else { return [] }
        var state = arm_thread_state64_t()
        var stateCount = mach_msg_type_number_t(
            MemoryLayout<arm_thread_state64_t>.size / MemoryLayout<natural_t>.size
        )
        let read = withUnsafeMutablePointer(to: &state) { pointer in
            pointer.withMemoryRebound(to: natural_t.self, capacity: Int(stateCount)) {
                thread_get_state(thread, thread_state_flavor_t(ARM_THREAD_STATE64), $0, &stateCount)
            }
        }
        if read == KERN_SUCCESS {
            buffer[0] = strip(UInt(state.__pc))
            buffer[1] = strip(UInt(state.__lr))
            count = 2
            var framePointer = strip(UInt(state.__fp))
            var pair: (UInt, UInt) = (0, 0)
            while framePointer != 0, count < maxFrames {
                var size: vm_size_t = 0
                let result = withUnsafeMutablePointer(to: &pair) {
                    vm_read_overwrite(mach_task_self_, vm_address_t(framePointer), 16,
                                      vm_address_t(UInt(bitPattern: $0)), &size)
                }
                guard result == KERN_SUCCESS, pair.1 != 0 else { break }
                buffer[count] = strip(pair.1)
                count += 1
                // Each caller's frame sits higher on the stack; anything else is a broken chain.
                guard pair.0 > framePointer else { break }
                framePointer = pair.0
            }
        }
        thread_resume(thread)
        return Array(UnsafeBufferPointer(start: buffer, count: count))
        #else
        return []
        #endif
    }

    /// Drops pointer-authentication bits, which a signed return address carries above the 47-bit address.
    private static func strip(_ address: UInt) -> UInt {
        address & 0x0000_7FFF_FFFF_FFFF
    }
}

enum Symbols {
    private typealias Demangle = @convention(c) (
        UnsafePointer<CChar>?, Int, UnsafeMutablePointer<CChar>?, UnsafeMutablePointer<Int>?, UInt32
    ) -> UnsafeMutablePointer<CChar>?

    private static let swiftDemangle: Demangle? = dlsym(
        UnsafeMutableRawPointer(bitPattern: -2), "swift_demangle"
    ).map { unsafeBitCast($0, to: Demangle.self) }

    static func demangle(_ symbol: String) -> String {
        guard let swiftDemangle, let result = swiftDemangle(symbol, symbol.utf8.count, nil, nil, 0) else {
            return symbol
        }
        defer { free(result) }
        return String(cString: result)
    }

    static func frame(_ address: UInt) -> ErrorReport.Frame {
        var info = Dl_info()
        guard dladdr(UnsafeRawPointer(bitPattern: address), &info) != 0 else {
            return ErrorReport.Frame(function: "?", image: "?", address: address)
        }
        let image = info.dli_fname.map { URL(fileURLWithPath: String(cString: $0)).lastPathComponent } ?? "?"
        let symbol = info.dli_sname.map { demangle(String(cString: $0)) } ?? "?"
        return ErrorReport.Frame(function: symbol, image: image, address: address)
    }
}
