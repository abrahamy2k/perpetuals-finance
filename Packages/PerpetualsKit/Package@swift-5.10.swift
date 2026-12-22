// swift-tools-version: 5.10

// Compatibility manifest for Swift 5.10 toolchains, which cannot read the main manifest.
// It describes the same targets. The supported toolchain is Swift 6; see Package.swift.

import PackageDescription

let strictConcurrency: [SwiftSetting] = [.enableExperimentalFeature("StrictConcurrency")]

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
        .target(name: "TradingCore", resources: [.process("Resources")], swiftSettings: strictConcurrency),
        .target(
            name: "DesignSystem",
            resources: [.process("Resources")],
            swiftSettings: strictConcurrency
        ),
        .testTarget(
            name: "TradingCoreTests",
            dependencies: ["TradingCore"],
            exclude: ["SHA256SUMS"],
            resources: [.copy("Vectors/test-vectors.json"), .copy("Fixtures")],
            swiftSettings: strictConcurrency
        ),
        .testTarget(
            name: "DesignSystemTests",
            dependencies: ["DesignSystem"],
            swiftSettings: strictConcurrency
        ),
    ]
)
