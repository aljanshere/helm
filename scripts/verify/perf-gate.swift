#!/usr/bin/env swift
// Decides a perf rule from the JSON of `helmctl perf` runs of one probe, measured in one session.
//
// Usage:
//   scripts/verify/perf-gate.swift --main <json>... --twin <json>... --head <json>... [--cap <ms>]
//
// --main holds the trunk runs, --twin the runs of trunk's A/A twin (`build-app.sh <trunk> --twin`), --head the PR's.
// Each build's samples_ms are pooled, and the deciding number is the median of that pool. The A/A gap
// (twin minus main) is what two builds of the same code differ by in this session. The head fails when its gap
// (head minus main) is larger than the A/A gap or the floor, whichever is larger. Per-run p95 is printed but decides
// only through --cap, which fails the head when the median of its per-run p95 is above <ms>.
// Exit status: 0 pass, 1 fail, 2 bad input.
import Foundation

// Pooled medians of identical keystroke builds differed by 0.01 to 0.30 ms (100 samples a run, 3 to 4 runs a build).
let floorMs = 0.5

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

func load(_ path: String) -> Run {
    guard let data = FileManager.default.contents(atPath: path),
          let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        fail("\(path) is not a JSON object")
    }
    guard let samples = json["samples_ms"] as? [Double], !samples.isEmpty, let p95 = json["p95_ms"] as? Double else {
        fail("\(path) has no samples_ms or p95_ms")
    }
    return Run(file: path, samples: samples, p95: p95)
}

let usage = "usage: perf-gate.swift --main <json>... --twin <json>... --head <json>... [--cap <ms>]"
var groups: [String: [String]] = [:]
var group: String?
var cap: Double?
var args = CommandLine.arguments.dropFirst()
while let arg = args.popFirst() {
    switch arg {
    case "--main", "--twin", "--head":
        group = String(arg.dropFirst(2))
    case "--cap":
        guard let value = args.popFirst().flatMap(Double.init) else { fail(usage) }
        cap = value
    default:
        guard let name = group, !arg.hasPrefix("--") else { fail(usage) }
        groups[name, default: []].append(arg)
    }
}
let builds = ["main", "twin", "head"].map { name -> (name: String, runs: [Run]) in
    guard let paths = groups[name] else { fail("no --\(name) runs; \(usage)") }
    return (name, paths.map(load))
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
let limit = max(abs(aaGap), floorMs)
print("A/A gap (twin - main): \(signed(aaGap)) ms")
print("head gap (head - main): \(signed(headGap)) ms")
print("limit: max(|A/A gap|, \(format(floorMs))) = \(format(limit)) ms")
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
