// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "PerpetualsKit",
    platforms: [
        .iOS("26.0"),
        .macOS(.v14),
    ],
    products: [
        .library(name: "TradingCore", targets: ["TradingCore"]),
        .library(name: "DesignSystem", targets: ["DesignSystem"]),
    ],
    targets: [
        // Pure Swift on Foundation only, so it builds and tests on Linux as well as Apple platforms.
        // Its one resource is the venue's answer behind the example prices.
        .target(name: "TradingCore", resources: [.process("Resources")]),
        // Tokens and typography. Compiles to an empty module where SwiftUI is not available.
        .target(
            name: "DesignSystem",
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "TradingCoreTests",
            dependencies: ["TradingCore"],
            // Copies of shared/test-vectors.json and shared/fixtures, refreshed by scripts/sync-vectors.sh.
            // SHA256SUMS records their hashes; CI verifies them with scripts/sync-vectors.sh --check.
            exclude: ["SHA256SUMS"],
            resources: [.copy("Vectors/test-vectors.json"), .copy("Fixtures")]
        ),
        .testTarget(
            name: "DesignSystemTests",
            dependencies: ["DesignSystem"]
        ),
    ],
    swiftLanguageModes: [.v6]
)
