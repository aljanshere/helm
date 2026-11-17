import Foundation

public enum DataDirectory {
    public static func resolve(environment: [String: String], bundleIdentifier: String) throws -> URL {
        let url: URL
        if let override = environment["HELM_DATA_DIR"], !override.isEmpty {
            url = URL(fileURLWithPath: override, isDirectory: true)
        } else {
            let home = environment["HOME"].map { URL(fileURLWithPath: $0, isDirectory: true) }
                ?? FileManager.default.homeDirectoryForCurrentUser
            url = home.appending(path: "Library/Application Support/\(bundleIdentifier)", directoryHint: .isDirectory)
        }
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
