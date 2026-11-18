#!/usr/bin/env swift
// Writes App/Resources/emoji.json from Unicode and CLDR data, plus the symbol list below.
//
// Usage:
//   swift scripts/gen-emoji.swift emoji-test.txt annotations.json annotationsDerived.json \
//     emoji-frequency.html > App/Resources/emoji.json
//
// Sources:
//   https://www.unicode.org/Public/emoji/latest/emoji-test.txt
//   https://github.com/unicode-org/cldr-json, cldr-annotations-full/annotations/en/annotations.json
//   https://github.com/unicode-org/cldr-json, cldr-annotations-derived-full/annotationsDerived/en/annotations.json
//   https://home.unicode.org/emoji/emoji-frequency/, "Frequency of Emoji Use 2019", saved 2026-11-18.
//     Its table lists emoji most used first; that order becomes `rank` (0 is most used). The page
//     counts skin tones and genders under one base emoji, so only that base gets a rank.
import Foundation

// Apple Color Emoji on macOS 27.2 has no glyph for any Emoji 18.0 character.
let maxEmojiVersion = 17.0

// value | category | name | extra keywords, comma-separated. CLDR keywords are added when CLDR has the symbol.
let symbolTable = """
←|Arrows|left arrow|back
→|Arrows|right arrow|forward
↑|Arrows|up arrow|
↓|Arrows|down arrow|
⇐|Arrows|left double arrow|
⇒|Arrows|right double arrow|implies
⇑|Arrows|up double arrow|
⇓|Arrows|down double arrow|
⇔|Arrows|left right double arrow|if and only if
⟵|Arrows|long left arrow|
⟶|Arrows|long right arrow|
↺|Arrows|anticlockwise open circle arrow|undo
↻|Arrows|clockwise open circle arrow|redo,reload
−|Math|minus sign|subtract
×|Math|multiplication sign|times
÷|Math|division sign|divide
±|Math|plus-minus sign|
≠|Math|not equal to|
≈|Math|almost equal to|approximately
≤|Math|less-than or equal to|
≥|Math|greater-than or equal to|
∞|Math|infinity|
√|Math|square root|
∑|Math|summation|sigma,sum
∏|Math|product|
∫|Math|integral|
∂|Math|partial differential|
∆|Math|increment|delta
π|Math|pi|
°|Math|degree|
‰|Math|per mille|
¬|Math|not sign|
∧|Math|logical and|
∨|Math|logical or|
∈|Math|element of|
∉|Math|not an element of|
⊂|Math|subset of|
⊃|Math|superset of|
∩|Math|intersection|
∪|Math|union|
∅|Math|empty set|
∀|Math|for all|
∃|Math|there exists|
µ|Math|micro sign|mu
$|Currency|dollar|usd
€|Currency|euro|eur
£|Currency|pound|gbp
¥|Currency|yen|jpy,yuan
¢|Currency|cent|
₹|Currency|indian rupee|inr
₽|Currency|ruble|rub
₺|Currency|turkish lira|try
₼|Currency|manat|azn
₩|Currency|won|krw
₪|Currency|new shekel|ils
₫|Currency|dong|vnd
₴|Currency|hryvnia|uah
₸|Currency|tenge|kzt
₱|Currency|peso|php
₦|Currency|naira|ngn
฿|Currency|baht|thb
₿|Currency|bitcoin|btc
⌘|Keys|command|cmd,key
⌥|Keys|option|alt,opt,key
⇧|Keys|shift|key
⌃|Keys|control|ctrl,key
⎋|Keys|escape|esc,key
⌫|Keys|delete|backspace,key
⌦|Keys|forward delete|key
⏎|Keys|return|enter,key
↵|Keys|enter|return,key
⇥|Keys|tab|key
⇤|Keys|back tab|key
⇪|Keys|caps lock|key
⇞|Keys|page up|key
⇟|Keys|page down|key
␣|Keys|space|key
"""

struct Record: Encodable {
    let value: String
    let name: String
    let keywords: [String]
    let category: String
    var rank: Int?
}

struct Annotation: Decodable {
    let `default`: [String]?
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("gen-emoji: \(message)\n".utf8))
    exit(1)
}

func loadAnnotations(_ path: String) throws -> [String: [String]] {
    let root = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: path))) as? [String: Any]
    guard let outer = root?.values.first as? [String: Any], let inner = outer["annotations"] else {
        fail("\(path) has no annotations object")
    }
    let data = try JSONSerialization.data(withJSONObject: inner)
    return try JSONDecoder().decode([String: Annotation].self, from: data).compactMapValues(\.default)
}

let paths = Array(CommandLine.arguments.dropFirst())
guard paths.count == 4 else {
    fail("usage: gen-emoji.swift emoji-test.txt annotations.json annotationsDerived.json emoji-frequency.html")
}
let annotations = try loadAnnotations(paths[1]).merging(loadAnnotations(paths[2])) { base, _ in base }

func keywords(for value: String, name: String, extra: [String] = []) -> [String] {
    let found = annotations[value] ?? annotations[value.replacingOccurrences(of: "\u{FE0F}", with: "")] ?? []
    var seen: Set<String> = [name.lowercased()]
    return (extra + found).filter { seen.insert($0.lowercased()).inserted }
}

var records: [Record] = []
var group = ""
for line in try String(contentsOfFile: paths[0], encoding: .utf8).split(separator: "\n") {
    if line.hasPrefix("# group: ") {
        group = String(line.dropFirst("# group: ".count))
        continue
    }
    guard line.contains("; fully-qualified"), let hash = line.firstIndex(of: "#") else { continue }
    let comment = line[line.index(after: hash)...].trimmingCharacters(in: .whitespaces)
    let fields = comment.split(separator: " ", maxSplits: 2)
    guard fields.count == 3, let version = Double(fields[1].dropFirst()) else { fail("cannot parse: \(line)") }
    guard version <= maxEmojiVersion else { continue }
    let value = String(fields[0])
    let name = String(fields[2])
    records.append(Record(value: value, name: name, keywords: keywords(for: value, name: name), category: group))
}

var values = Set(records.map(\.value))
for row in symbolTable.split(separator: "\n") {
    let columns = row.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
    guard columns.count == 4 else { fail("bad symbol row: \(row)") }
    guard values.insert(columns[0]).inserted else { fail("symbol \(columns[0]) is already listed") }
    let extra = columns[3].split(separator: ",").map(String.init)
    let words = keywords(for: columns[0], name: columns[2], extra: extra)
    records.append(Record(value: columns[0], name: columns[2], keywords: words, category: columns[1]))
}

/// Emoji in the order of the frequency table: each `<td>` after the title holds a group number or a
/// space-separated run of emoji.
func loadFrequencyOrder(_ path: String) throws -> [String] {
    let page = try String(contentsOfFile: path, encoding: .utf8)
    guard let title = page.range(of: "Frequency of Emoji Use") else { fail("\(path) has no frequency table") }
    let cells = page[title.upperBound...].matches(of: #/<td[^>]*>([^<]*)</td>/#).map { String($0.output.1) }
    return cells.filter { Int($0) == nil }.flatMap { $0.split(separator: " ").map(String.init) }
}

let indexByValue = Dictionary(uniqueKeysWithValues: records.indices.map { (records[$0].value, $0) })
let frequencyOrder = try loadFrequencyOrder(paths[3])
guard frequencyOrder.count > 1_000 else { fail("only \(frequencyOrder.count) emoji in the frequency table") }
for (rank, value) in frequencyOrder.enumerated() {
    guard let index = indexByValue[value], records[index].rank == nil else { continue }
    records[index].rank = rank
}

let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
let lines = try records.map { record in
    guard let line = String(bytes: try encoder.encode(record), encoding: .utf8) else { fail("cannot encode \(record)") }
    return line
}
print("[\n" + lines.joined(separator: ",\n") + "\n]")
