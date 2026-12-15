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
    ],
    targets: [
        .target(name: "TradingCore", swiftSettings: strictConcurrency),
        .testTarget(
            name: "TradingCoreTests",
            dependencies: ["TradingCore"],
            swiftSettings: strictConcurrency
        ),
    ]
)
