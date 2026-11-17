// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Helm",
    platforms: [.macOS("26.0")],
    products: [
        .library(name: "HelmCore", targets: ["HelmCore"])
    ],
    targets: [
        .target(name: "HelmCore"),
        .testTarget(name: "HelmCoreTests", dependencies: ["HelmCore"]),
        .target(name: "HelmctlKit", path: "scripts/verify/HelmctlKit"),
        .testTarget(name: "HelmctlKitTests", dependencies: ["HelmctlKit"])
    ]
)
