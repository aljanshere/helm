import AppKit

/// Times a hotkey that shows a Helm window other than the launcher, such as ⌥N for notes. The first, untimed press
/// finds the window, so a window Helm builds on first use is not counted.
func perfWindow(_ options: Options) {
    guard let text = options.hotkey else { fail("usage: helmctl perf window --hotkey <combo> --n <count>") }
    guard let pid = helmPID(options) else { fail("\(options.bundleID) is not running") }
    let hotkey = combo(text)
    let before = Set(windowRecords(.optionOnScreenOnly).filter { $0.ownerPID == pid }.map(\.number))
    var shown: WindowRecord?
    post(hotkey)
    let found = waitUntil(timeout: 5) {
        shown = windowRecords(.optionOnScreenOnly).first {
            $0.ownerPID == pid && $0.layer != panelLayer && !before.contains($0.number)
        }
        return shown != nil
    }
    guard found, let window = shown else { fail("\(text) showed no new Helm window within 5 s") }
    func isOnScreen() -> Bool {
        windowRecords(.optionIncludingWindow, CGWindowID(window.number)).first?.isOnScreen ?? false
    }
    post(hotkey)
    guard waitUntil(timeout: 1, { !isOnScreen() }) else { fail("\(text) did not hide the window within 1 s") }
    var samples: [Double] = []
    for _ in 0..<options.count {
        Thread.sleep(forTimeInterval: 0.25)
        let start = DispatchTime.now().uptimeNanoseconds
        post(hotkey)
        while !isOnScreen() {
            guard elapsedMS(since: start) < 2000 else { fail("the window did not show within 2 s") }
            usleep(250)
        }
        samples.append(elapsedMS(since: start))
        post(hotkey)
        guard waitUntil(timeout: 1, { !isOnScreen() }) else { fail("the window did not hide within 1 s") }
    }
    emit([
        "window": json(window),
        "n": samples.count,
        "p50_ms": percentile(0.5, of: samples) ?? -1,
        "p95_ms": percentile(0.95, of: samples) ?? -1,
        "min_ms": samples.min() ?? -1,
        "max_ms": samples.max() ?? -1,
        "samples_ms": samples
    ])
}
