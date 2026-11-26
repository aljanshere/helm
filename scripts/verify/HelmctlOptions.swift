/// The words and flags of one helmctl call.
struct Options {
    var words: [String] = []
    var bundleID = onDesktop ? desktopBundleID : "com.aljan.helm.verify"
    var dataDirectory: String?
    var seconds = 120.0
    var count = 50
    var aliases = 0
    var favorites = 0
    var seedCount = 0
    var into: String?
    var thenType: String?
    var gap = 0.0
    var moveDX = 0.0
    var script: String?
    var keys: String?
    var hotkey: String?
    var fallback = false
    var axis = "v"
    var continuous = false
    var blockMain = false
    var settingsJSON: String?
    /// `NAME=value` pairs `launch` passes to Helm, such as `HELM_AI_BASE_URL`.
    var environment: [String] = []

    init(_ arguments: [String]) {
        var rest = arguments[...]
        func value(of flag: String) -> String {
            guard let value = rest.popFirst() else { fail("\(flag) needs a value") }
            return value
        }
        func number(of flag: String) -> Double {
            guard let number = Double(value(of: flag)), number > 0 else { fail("\(flag) needs a positive number") }
            return number
        }
        let textFlags: [String: WritableKeyPath<Options, String?>] = [
            "--data": \.dataDirectory, "--into": \.into, "--type": \.thenType, "--script": \.script, "--key": \.keys,
            "--hotkey": \.hotkey, "--json": \.settingsJSON
        ]
        let countFlags: [String: WritableKeyPath<Options, Int>] = [
            "--aliases": \.aliases, "--favorites": \.favorites, "--count": \.seedCount
        ]
        let numberFlags: [String: WritableKeyPath<Options, Double>] = ["--seconds": \.seconds, "--move-dx": \.moveDX]
        while let word = rest.popFirst() {
            if let flag = textFlags[word] {
                self[keyPath: flag] = value(of: word)
                continue
            }
            if let flag = countFlags[word] {
                self[keyPath: flag] = Int(number(of: word))
                continue
            }
            if let flag = numberFlags[word] {
                self[keyPath: flag] = number(of: word)
                continue
            }
            switch word {
            case "--bundle-id": bundleID = value(of: word)
            case "--gap-ms": gap = number(of: word) / 1000
            case "--n": count = Int(number(of: word).rounded(.up))
            case "--env": environment.append(value(of: word))
            case "--axis": axis = value(of: word)
            default: words.append(word)
            }
        }
        fallback = words.contains("--fallback")
        continuous = words.contains("--continuous")
        blockMain = words.contains("--block-main")
        words.removeAll { ["--fallback", "--continuous", "--block-main"].contains($0) }
    }
}
