// swift-tools-version: 6.0
import PackageDescription

/// Upstream JavaScript and Python manifests add `scanner.c` only when built in their own folder, so these targets
/// list their C files themselves. `grammars.pins` holds the pins, and `scripts/fetch-grammars.sh` fetches them.
struct CGrammar {
    let target: String
    var src = "src"
    var headers = "bindings/swift"
    var hasScanner = true
}

let grammars = [
    CGrammar(target: "TreeSitterJSON", hasScanner: false),
    CGrammar(target: "TreeSitterBash"),
    CGrammar(target: "TreeSitterSwift"),
    CGrammar(target: "TreeSitterJavaScript"),
    CGrammar(target: "TreeSitterTypeScript", src: "typescript/src", headers: "bindings/swift/typescript"),
    CGrammar(target: "TreeSitterPython"),
    CGrammar(target: "TreeSitterSQL"),
    CGrammar(target: "TreeSitterHTML")
]

let package = Package(
    name: "Grammars",
    platforms: [.macOS("26.0")],
    products: [
        .library(name: "Grammars", targets: ["Grammars"])
    ],
    dependencies: [
        .package(url: "https://github.com/tree-sitter/swift-tree-sitter.git", exact: "0.25.0")
    ],
    targets: grammars.map { grammar in
        .target(
            name: grammar.target,
            sources: ["\(grammar.src)/parser.c"] + (grammar.hasScanner ? ["\(grammar.src)/scanner.c"] : []),
            publicHeadersPath: grammar.headers,
            cSettings: [.headerSearchPath(grammar.src)]
        )
    } + [
        .target(
            name: "Grammars",
            dependencies: [.product(name: "SwiftTreeSitter", package: "swift-tree-sitter")]
                + grammars.map { .target(name: $0.target) },
            resources: [.copy("Queries")]
        ),
        .testTarget(name: "GrammarsTests", dependencies: ["Grammars"])
    ]
)
