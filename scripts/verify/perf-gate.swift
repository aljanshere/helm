#!/usr/bin/env swift
// Decides a perf rule from the JSON of `helmctl perf` runs of one probe, measured in one session.
//
// Usage:
//   scripts/verify/perf-gate.swift --probe keystroke|hotkey|cmdk|files|move --main <json>... --twin <json>...
//     --head <json>... [--cap <ms>]
//
// --main holds the trunk runs, --twin the runs of trunk's A/A twin (`build-app.sh <trunk> --twin`), --head the PR's.
// The JSON does not name its probe, so --probe says which `helmctl perf` probe wrote every file.
// Each build's samples_ms are pooled, and the deciding number is the median of that pool. The A/A gap
// (twin minus main) is what two builds of the same code differ by in this session. The head fails when its gap
// (head minus main) is larger than 1.5 × |A/A gap| or the probe's floor, whichever is larger. Per-run p95 is printed
// but decides only through --cap, an absolute limit that fails the head when the median of its per-run p95 is above
// <ms>.
// Exit status: 0 pass, 1 fail, 2 bad input.
import Foundation

// Each floor and run count keeps the A/A false-fail at or under 5% in a bootstrap of saved runs of identical code
// (5 or 20 runs drawn per build, 10,000 draws, worst of 2 to 7 sessions per probe). A single twin's A/A gap is noisy,
// so a limit of 1 × |A/A gap| with a 0.5 ms floor failed identical keystroke code 9%, hotkey 21%, ⌘K 20% of the time.
let aaFactor = 1.5
let probes: [String: (floorMs: Double, runs: Int)] = [
    "keystroke": (0.75, 5),
    "hotkey": (3.5, 5),
    // ⌘K samples fall into two frame groups, and which group a run favors moves the pooled median by several ms:
    // with 5 runs a build a limit under 5% A/A false-fail caught a 5 ms slowdown in at most 35% of draws; 20 runs
    // catch it in 76% or more.
    "cmdk": (3, 20),
    // shortcut: these floors are guesses, not from a bootstrap; calibrate them once saved sessions of each exist.
    "files": (10, 5),
    "move": (0.75, 5)
]

struct Run {
    let file: String
    let samples: [Double]
    let p95: Double
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("perf-gate: \(message)\n".utf8))
    exit(2)
}

func median(_ values: [Double]) -> Double {
    let sorted = values.sorted()
    let mid = sorted.count / 2
    return sorted.count % 2 == 1 ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2
}

func load(_ path: String, probe: String) -> Run {
    guard let data = FileManager.default.contents(atPath: path),
          let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        fail("\(path) is not a JSON object")
    }
    guard let samples = json["samples_ms"] as? [Double], !samples.isEmpty, let p95 = json["p95_ms"] as? Double else {
        fail("\(path) has no samples_ms or p95_ms")
    }
    // Only `perf keystroke` writes `keystrokes`, so a keystroke file mixed with a hotkey or ⌘K file shows.
    let named = json["probe"] as? String ?? (json["keystrokes"] != nil ? "keystroke" : nil)
    if let named, named != probe { fail("\(path) is a \(named) run, not \(probe)") }
    if named == nil, probe == "keystroke" { fail("\(path) is not a keystroke run") }
    return Run(file: path, samples: samples, p95: p95)
}

let usage = "usage: perf-gate.swift --probe \(probes.keys.sorted().joined(separator: "|")) "
    + "--main <json>... --twin <json>... --head <json>... [--cap <ms>]"
var groups: [String: [String]] = [:]
var group: String?
var probeName: String?
var cap: Double?
var args = CommandLine.arguments.dropFirst()
while let arg = args.popFirst() {
    switch arg {
    case "--main", "--twin", "--head":
        group = String(arg.dropFirst(2))
    case "--probe":
        guard let value = args.popFirst() else { fail(usage) }
        probeName = value
    case "--cap":
        guard let value = args.popFirst().flatMap(Double.init), value.isFinite, value > 0 else { fail(usage) }
        cap = value
    default:
        guard let name = group, !arg.hasPrefix("--") else { fail(usage) }
        groups[name, default: []].append(arg)
    }
}
guard let probeName, let probe = probes[probeName] else { fail(usage) }
let builds = ["main", "twin", "head"].map { name -> (name: String, runs: [Run]) in
    guard let paths = groups[name] else { fail("no --\(name) runs; \(usage)") }
    guard paths.count >= probe.runs else {
        fail("--\(name) has \(paths.count) runs; \(probeName) needs \(probe.runs) runs a build")
    }
    return (name, paths.map { load($0, probe: probeName) })
}

func format(_ value: Double) -> String { String(format: "%.2f", value) }
func signed(_ value: Double) -> String { String(format: "%+.2f", value) }

print("build  runs  samples  pooled median  median run p95  run p95")
var medians: [String: Double] = [:]
var headP95 = 0.0
for build in builds {
    let pooled = build.runs.flatMap(\.samples)
    let p95s = build.runs.map(\.p95)
    medians[build.name] = median(pooled)
    if build.name == "head" { headP95 = median(p95s) }
    let columns = [
        build.name.padding(toLength: 5, withPad: " ", startingAt: 0),
        String(format: "%4ld  %7ld  %13.2f  %14.2f", build.runs.count, pooled.count, median(pooled), median(p95s)),
        p95s.map(format).joined(separator: " ")
    ]
    print(columns.joined(separator: "  "))
}
let mainMedian = medians["main"] ?? 0
let aaGap = (medians["twin"] ?? 0) - mainMedian
let headGap = (medians["head"] ?? 0) - mainMedian
let limit = max(aaFactor * abs(aaGap), probe.floorMs)
print("A/A gap (twin - main): \(signed(aaGap)) ms")
print("head gap (head - main): \(signed(headGap)) ms")
print("limit: max(\(aaFactor) × |A/A gap|, \(probeName) floor \(format(probe.floorMs))) = \(format(limit)) ms")
var failed = false
if headGap > limit {
    print("FAIL: head pooled median is \(signed(headGap)) ms over main, above the \(format(limit)) ms limit")
    failed = true
}
if let cap, headP95 > cap {
    print("FAIL: head median run p95 \(format(headP95)) ms is above the \(format(cap)) ms cap")
    failed = true
}
if failed { exit(1) }
print("pass")
