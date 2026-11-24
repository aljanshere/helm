import CoreGraphics
import Foundation

/// One line of `log stream --style ndjson` or `log show --style ndjson`.
public struct LogEntry: Sendable {
    public let message: String
    public let processID: Int

    public init?(ndjson line: Data) {
        guard let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              let message = object["eventMessage"] as? String,
              let processID = object["processID"] as? Int else { return nil }
        self.message = message
        self.processID = processID
    }
}

/// One entry of `CGWindowListCopyWindowInfo`. `frame` is in global display coordinates, origin at the top left.
public struct WindowRecord: Sendable {
    public let number: Int
    public let ownerPID: Int
    public let layer: Int
    public let isOnScreen: Bool
    public let alpha: Double
    public let name: String
    public let frame: CGRect

    public init?(_ info: [String: Any]) {
        guard let number = info[kCGWindowNumber as String] as? Int,
              let ownerPID = info[kCGWindowOwnerPID as String] as? Int,
              let layer = info[kCGWindowLayer as String] as? Int,
              let bounds = info[kCGWindowBounds as String] as? NSDictionary,
              let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary) else { return nil }
        self.number = number
        self.ownerPID = ownerPID
        self.layer = layer
        self.isOnScreen = info[kCGWindowIsOnscreen as String] as? Bool ?? false
        self.alpha = info[kCGWindowAlpha as String] as? Double ?? 0
        self.name = info[kCGWindowName as String] as? String ?? ""
        self.frame = frame
    }
}

/// Where a window sits on the screens. `screens` are `NSScreen.frame` values, the primary screen first.
public struct Placement: Sendable {
    public let screen: Int
    public let topGap: Double
    public let centerOffsetX: Double

    public init?(window: CGRect, screens: [CGRect]) {
        guard let primary = screens.first else { return nil }
        let flipped = screens.map { CGRect(x: $0.minX, y: primary.maxY - $0.maxY, width: $0.width, height: $0.height) }
        guard let index = flipped.firstIndex(where: { $0.contains(CGPoint(x: window.midX, y: window.midY)) }) else {
            return nil
        }
        screen = index
        topGap = window.minY - flipped[index].minY
        centerOffsetX = window.midX - flipped[index].midX
    }
}

public func metric(_ name: String, in message: String) -> Double? {
    message.split(separator: " ").first { $0.hasPrefix("\(name)=") }.flatMap { Double($0.dropFirst(name.count + 1)) }
}

/// The time from the last key to the first file rows of each search `perf files` typed, from Helm's perf lines in
/// log order. Each typed text starts with a keystroke that leaves one character, and the last file line before the
/// next one is the whole text's: a slow key can let a search for the first letters land before it. Search Files
/// logs the length of the text a line is for, so only lines for the whole text count there.
public func fileRowTimes(in messages: [String], textLength: Int) -> [Double] {
    var times: [Double] = []
    var last: Double?
    for message in messages {
        let length = metric("query_length", in: message).map { Int($0) }
        if let time = metric("root_files_ms", in: message) {
            last = time
        } else if let time = metric("file_results_ms", in: message), length == textLength {
            last = time
        } else if metric("keystroke_render_ms", in: message) != nil, length == 1, let time = last {
            times.append(time)
            last = nil
        }
    }
    return times + (last.map { [$0] } ?? [])
}

private let shiftedSymbols = Dictionary(uniqueKeysWithValues: zip("~!@#$%^&*()_+{}|:\"<>?", "`1234567890-=[]\\;',./"))

/// The US-layout key name that types `character`, and whether it needs shift, such as ("a", true) for "A".
public func typedKey(_ character: Character) -> (key: String, shift: Bool) {
    if character == " " { return ("space", false) }
    if character.isASCII, character.isUppercase { return (character.lowercased(), true) }
    if let base = shiftedSymbols[character] { return (String(base), true) }
    return (String(character), false)
}

/// The C arguments as strings, or nil when one is not valid UTF-8. `CommandLine.arguments` turns such bytes into
/// U+FFFD, which `type` would then post as text.
public func utf8Arguments(_ arguments: some Collection<UnsafeMutablePointer<CChar>?>) -> [String]? {
    let strings = arguments.compactMap { $0.flatMap { String(validatingCString: $0) } }
    return strings.count == arguments.count ? strings : nil
}

/// The nearest-rank percentile, such as `percentile(0.95, of: samples)` for p95.
public func percentile(_ fraction: Double, of samples: [Double]) -> Double? {
    guard !samples.isEmpty else { return nil }
    let sorted = samples.sorted()
    let rank = Int((fraction * Double(sorted.count)).rounded(.up))
    return sorted[min(max(rank, 1), sorted.count) - 1]
}

/// A lone modifier press or release, such as `cmd:down` or `cmd:up`, posted as one flags-changed event so later
/// helmctl calls run while the modifier is held.
public struct ModifierStep: Sendable, Equatable {
    public let keyCode: UInt16
    /// The flags the event carries: the modifier's own while it goes down, none once it goes up.
    public let flags: CGEventFlags

    public init?(_ text: String) {
        let keys: [String: (UInt16, CGEventFlags)] = [
            "cmd": (0x37, .maskCommand), "shift": (0x38, .maskShift), "opt": (0x3A, .maskAlternate),
            "ctrl": (0x3B, .maskControl)
        ]
        let parts = text.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 2, let (keyCode, flag) = keys[parts[0]], ["down", "up"].contains(parts[1]) else {
            return nil
        }
        self.keyCode = keyCode
        flags = parts[1] == "down" ? flag : []
    }

    public var isDown: Bool { !flags.isEmpty }
}
