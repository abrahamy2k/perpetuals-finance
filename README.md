# Perpetuals Finance for iOS

A native iOS app for trading perpetual futures: markets, long and short positions, leverage, take profit and stop loss, and a review step before every order. It is built in Swift and SwiftUI for iOS 26 and later.

The product follows one principle: **no leverage without its edge**. Wherever the app shows leverage, it also shows the price where that leverage ends (the liquidation price) and how far away it is.

Designed and built by Abraham Toro Gómez.

## Status

| Layer | State |
|---|---|
| Stack: Swift package, app target, tooling, CI | In place |
| Core logic: models, trading maths, formatting, input, validation, order flow, price feed, demo data | In place, with unit tests |
| Design tokens and typography | In place, mirrored from Figma |
| Interface: screens and components | **Not started.** It is built only after the design passes review |

The app target exists so the project, its dependencies and CI can be proven. It launches to an empty window.

### What has been verified

* `TradingCore` and its tests were built and run on Linux with a Swift 5.10 toolchain through the compatibility manifest: 101 tests, 0 failures.
* The project targets Swift 6 and Xcode 27. The Swift 6 language mode, the `DesignSystem` target, its tests and the app target have not been compiled yet. The macOS job in CI is the first place they build.

## Structure

```
.
├── project.yml                   App target, defined for XcodeGen
├── App/
│   └── PerpetualsApp.swift       Entry point only
├── Packages/PerpetualsKit/
│   ├── Package.swift             Swift 6 manifest
│   ├── Package@swift-5.10.swift  Same targets, for Swift 5.10 toolchains
│   ├── Sources/
│   │   ├── TradingCore/          Foundation only; builds on Linux
│   │   │   ├── Models/           Market, Position, Order, Account, Activity, Risk, TradingRules
│   │   │   ├── Math/             TradingMath, exact Decimal helpers
│   │   │   ├── Formatting/       NumberFormat
│   │   │   ├── Input/            AmountInput (keypad state machine)
│   │   │   ├── Ticket/           OrderTicket, TicketValidator, OrderFlow
│   │   │   ├── Feed/             PriceFeed protocol, seeded DemoPriceFeed
│   │   │   └── DemoData/         Demo dataset
│   │   └── DesignSystem/         Colour, spacing and radius tokens; Archivo typography
│   └── Tests/
│       ├── TradingCoreTests/
│       └── DesignSystemTests/    Apple platforms only
├── .github/workflows/ci.yml
├── .swiftlint.yml
└── .swift-format
```

## Requirements

* Xcode 27 with the iOS 26 SDK or later, on macOS Tahoe 26.6 or later
* [XcodeGen](https://github.com/yonaskolb/XcodeGen) to generate the Xcode project
* For the core on Linux: a Swift 6 toolchain

## Build and test

Generate the project and open it:

```sh
xcodegen generate
open Perpetuals.xcodeproj
```

Run every test on an iOS Simulator (the `Perpetuals` scheme includes the package test targets):

```sh
xcodebuild test -project Perpetuals.xcodeproj -scheme Perpetuals \
  -destination 'platform=iOS Simulator,name=iPhone 17' CODE_SIGNING_ALLOWED=NO
```

Run the package tests on macOS or Linux, no Xcode project needed:

```sh
swift test --package-path Packages/PerpetualsKit
```

Lint and format:

```sh
swiftlint lint --strict
swift format lint --strict --recursive App Packages/PerpetualsKit/Sources Packages/PerpetualsKit/Tests
```

CI runs three jobs on every push and pull request: SwiftLint; the core on Linux (format check, build with warnings as errors, tests); and on macOS, the package tests, the app build and every test on an iOS Simulator.

## Why XcodeGen

The app target is declared in `project.yml` and the Xcode project is generated, never committed.

* **A committed `.xcodeproj`** was rejected: its diffs are unreadable and it conflicts on almost every merge.
* **Tuist** was rejected for now: more than a single thin target needs, and it brings its own toolchain and versioning to maintain.
* **Swift Package Manager alone** cannot produce an iOS app bundle.

XcodeGen keeps the project as one short, reviewable file. All code that matters lives in the Swift package, so the app target stays thin.

## Core logic

* **Money is `Decimal`**, created from text (`.exact("187.01")`), never from floating point literals. Rounding happens only at display, halves away from zero.
* **Trading maths** for isolated margin and linear contracts: size, quantity, liquidation price, unrealised and realised PnL, return on margin, take profit and stop loss price from a target return and back, largest loss before liquidation, buffer left, distance to liquidation, fees and funding.
* **Venue rules are injected** through `TradingRules`. The demo assumptions are a maintenance margin rate of 0.5%, a taker fee of 0.05% of size on open and on close, fees left out of the liquidation price, and a $10.00 minimum position size.
* **Risk measure** is an open product decision, so both are supported through `RiskPolicy` with injected thresholds: distance to liquidation as a share of the mark price (caution at 10% or less, danger under 3%) and buffer left (caution at 50% or less, danger under 20%). A value exactly on the caution threshold reads as caution, as in the specification ("Caution 20 to 50%"). Past the liquidation price the distance is zero, so a liquidated position always reads as danger.
* **Number formatting** in one place and independent of the device locale: two decimals for dollars, price decimals by magnitude (2, 4 or 6), the sign before the currency symbol with a true minus sign, no sign on zero, K, M and B only for market statistics.
* **Amount input** is a small state machine that keeps exactly what was typed (`$70`, `$70.`, `$70.5`), refuses keys that would make an invalid amount, and reads pasted text in common formats.
* **Order ticket validation** returns every issue at once with the figure its message needs: above available, below minimum, leverage out of range, missing limit price, take profit or stop loss on the wrong side, stop loss beyond liquidation.
* **Order flow** from review to result: reviewing, price moved (must be accepted), submitting, completed, failed (retry or edit).
* **Price feed** behind a protocol returning an `AsyncStream`. The demo feed is a seeded random walk, so tests, previews and recordings replay the same session.

## Specification reconciliation

Every worked example and demo dataset row in the product specification is asserted by a test. Where a figure does not reproduce, the code follows the stated formula and the difference is recorded here and in the tests.

| Item | Specification | Code | Note |
|---|---|---|---|
| Closed long XRP-USD 10X, $3.40 to $3.52 | +$34.28 | +$34.29 | With the stated fee rule (0.05% of size on open and on close). +$34.28 only reproduces if the closing fee is charged on the exit value instead of the size |
| Buffer left, DOGE position and SOL danger scenario | 43% and 11% | 43.3% and 11.2% | The tables round to whole percents; the formatting rule asks for one decimal |
| Account unrealised PnL | −$78.39 | −$78.39 | The total is the sum of the rows as displayed. The exact sum would round to −$78.40 |

Inputs the specification does not give, chosen as the round figures that reproduce its results and marked as assumptions in the demo data: a $100 margin on the closed XRP trade, a $50 margin on the TRX stop loss, and an ETH funding rate of −0.0041% per hour (the ETH short pays $0.06 an hour, which needs a negative rate).

## Demo data

Every price, balance, position and result in `DemoData` and `DemoPriceFeed` is **demo data**. None of it is a real price, a real account or a real result, and nothing here connects to a venue or to the network. The interface will label demo data and simulated funds wherever they appear.

## Typography and licences

The interface typeface is [Archivo](https://github.com/Omnibus-Type/Archivo), a variable font with weight (100 to 900) and width (62 to 125) axes, by the Archivo Project Authors. It ships in `Packages/PerpetualsKit/Sources/DesignSystem/Resources/Fonts/` with its licence, the SIL Open Font License 1.1 (`OFL.txt`), and is bundled with the app under that licence.

Design tokens are mirrored from the Figma file, which is their source of truth. Their values change in Figma first.
