// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Helm",
    platforms: [.macOS("26.0")],
    products: [
        .library(name: "HelmCore", targets: ["HelmCore"])
    ],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift.git", exact: "7.11.1"),
        .package(url: "https://github.com/ordo-one/FuzzyMatch.git", .upToNextMinor(from: "1.4.0"))
    ],
    targets: [
        .target(name: "HelmCore", dependencies: [
            .product(name: "GRDB", package: "GRDB.swift"),
            .product(name: "FuzzyMatch", package: "FuzzyMatch")
        ]),
        .testTarget(
            name: "HelmCoreTests", dependencies: ["HelmCore"],
            exclude: ["AI/Fixtures"], resources: [.copy("Search/Fixtures")]
        ),
        .target(name: "HelmctlKit", path: "scripts/verify/HelmctlKit"),
        .testTarget(name: "HelmctlKitTests", dependencies: ["HelmctlKit"])
    ]
)
