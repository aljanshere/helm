import AppKit

let swatchTitle = "helmctl swatch"

/// Shows a solid sRGB square from this process until `--seconds` pass, so Pick Color has a known color to read.
func swatch(_ options: Options) {
    let words = options.words
    guard words.count == 4, words[1].count == 6, let rgb = UInt32(words[1], radix: 16),
          let left = Double(words[2]), let top = Double(words[3]) else {
        fail("usage: helmctl swatch <RRGGBB> <x> <y> [--seconds <n>]")
    }
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let size = 160.0
    let window = NSWindow(
        contentRect: NSRect(x: left, y: NSScreen.screens[0].frame.maxY - top - size, width: size, height: size),
        styleMask: .borderless, backing: .buffered, defer: false
    )
    window.title = swatchTitle
    window.colorSpace = .sRGB
    window.backgroundColor = NSColor(
        srgbRed: CGFloat(rgb >> 16 & 0xFF) / 255, green: CGFloat(rgb >> 8 & 0xFF) / 255,
        blue: CGFloat(rgb & 0xFF) / 255, alpha: 1
    )
    window.level = .floating
    window.orderFrontRegardless()
    emit(["swatch": words[1], "window": window.windowNumber, "center": [left + size / 2, top + size / 2],
          "seconds": options.seconds])
    DispatchQueue.main.asyncAfter(deadline: .now() + options.seconds) { exit(0) }
    app.run()
}

/// ↵ on Pick Color to the loupe on screen, p50 and p95 over `--n` picks. The loupe is the first on-screen window that
/// was not on screen before ↵. Esc closes it before the next pick.
func perfSampler(_ options: Options) {
    guard let pid = helmPID(options) else { fail("\(options.bundleID) is not running") }
    guard !panelOnScreen(pid) else { fail("hide the launcher before the run") }
    var samples: [Double] = []
    var loupe: [String: Any] = [:]
    for _ in 0..<options.count {
        post(combo(launcherHotkey))
        guard waitUntil(timeout: 1, { panelOnScreen(pid) }) else { fail("the launcher did not show") }
        Thread.sleep(forTimeInterval: 0.05)
        postText("pick color")
        Thread.sleep(forTimeInterval: 0.4)
        let before = Set(windowRecords(.optionOnScreenOnly).map(\.number))
        let start = DispatchTime.now().uptimeNanoseconds
        post(combo("return"))
        var shown: WindowRecord?
        while shown == nil {
            shown = windowRecords(.optionOnScreenOnly).first { !before.contains($0.number) && $0.name != swatchTitle }
            guard shown == nil else { break }
            guard elapsedMS(since: start) < 2000 else { fail("no loupe showed within 2 s of ↵") }
            usleep(250)
        }
        samples.append(elapsedMS(since: start))
        guard let shown else { fail("no loupe showed") }
        loupe = json(shown)
        loupe["owner_pid"] = shown.ownerPID
        post(combo("esc"))
        let closed = waitUntil(timeout: 2) {
            windowRecords(.optionIncludingWindow, CGWindowID(shown.number)).first?.isOnScreen != true
        }
        guard closed else { fail("Esc did not close the loupe within 2 s") }
        Thread.sleep(forTimeInterval: 0.3)
    }
    emit([
        "n": samples.count,
        "p50_ms": percentile(0.5, of: samples) ?? -1,
        "p95_ms": percentile(0.95, of: samples) ?? -1,
        "max_ms": samples.max() ?? -1,
        "helm_pid": pid,
        "loupe": loupe,
        "samples_ms": samples
    ])
}
