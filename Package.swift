// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Helm",
    platforms: [.macOS("26.0")],
    products: [
        .library(name: "HelmCore", targets: ["HelmCore"]),
        .library(name: "NotesCore", targets: ["NotesCore"]),
        .library(name: "NotesUI", targets: ["NotesUI"]),
        .library(name: "ErrorReports", targets: ["ErrorReports"])
    ],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift.git", exact: "7.11.1"),
        .package(url: "https://github.com/ordo-one/FuzzyMatch.git", .upToNextMinor(from: "1.4.0")),
        .package(url: "https://github.com/swiftlang/swift-markdown.git", exact: "0.9.0")
    ],
    targets: [
        .target(name: "ErrorReports"),
        .testTarget(name: "ErrorReportsTests", dependencies: ["ErrorReports"]),
        .target(name: "HelmCore", dependencies: [
            "ErrorReports",
            .product(name: "GRDB", package: "GRDB.swift"),
            .product(name: "FuzzyMatch", package: "FuzzyMatch")
        ]),
        .testTarget(
            name: "HelmCoreTests",
            dependencies: ["HelmCore", "NotesCore", "ErrorReports"],
            exclude: ["AI/Fixtures"],
            resources: [.copy("Search/Fixtures")]
        ),
        .target(name: "HelmctlKit", path: "scripts/verify/HelmctlKit"),
        .testTarget(name: "HelmctlKitTests", dependencies: ["HelmctlKit"]),
        .target(name: "NotesCore", dependencies: [
            "ErrorReports",
            .product(name: "GRDB", package: "GRDB.swift"),
            .product(name: "Markdown", package: "swift-markdown")
        ]),
        .target(name: "NotesUI", dependencies: ["NotesCore", "ErrorReports"]),
        .testTarget(name: "NotesCoreTests", dependencies: ["NotesCore"]),
        .testTarget(name: "NotesUITests", dependencies: ["NotesUI"])
    ]
)
