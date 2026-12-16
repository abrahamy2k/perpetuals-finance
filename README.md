# Perpetuals Finance for iOS

A native iOS app for trading perpetual futures: markets, long and short positions, leverage, take profit and stop loss, and a review step before every order. It is built in Swift and SwiftUI for iOS 26 and later.

The product follows one principle: **always know where the line is**. Wherever the app shows leverage, it shows the liquidation price and the distance to it: before you commit, while you hold, when you exit.

Designed and built by Abraham Toro Gómez.

## Status

| Layer | State |
|---|---|
| Stack: Swift package, app target, tooling, CI | In place |
| Core logic: models, trading maths, risk rule, formatting, input, validation, order flow, price feed, demo data | In place, with unit tests and the shared test vectors |
| Design tokens and typography | In place, mirrored from Figma |
| Interface: screens and components | **Not started.** It is built only after the design passes review |

The app target exists so the project, its dependencies and CI can be proven. It launches to an empty window.

### What has been verified

* `TradingCore` and its tests were built and run on Linux with a Swift 5.10 toolchain through the compatibility manifest: 170 tests, 0 failures, including all 466 shared test vectors.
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
│   │   │   ├── Live/             Venue models, live market list, feed states, Stale gap check, read only client
│   │   │   └── DemoData/         Demo dataset
│   │   └── DesignSystem/         Colour, spacing and radius tokens; Archivo typography
│   └── Tests/
│       ├── TradingCoreTests/
│       │   └── Vectors/          Copy of the shared test vectors and the runner that reads them
│       └── DesignSystemTests/    Apple platforms only
├── Resources/CoinIcons/          Market coin marks (MIT, see LICENSE and SOURCES.md there); not wired into the app yet
├── scripts/sync-vectors.sh       Refreshes or checks the vectors and fixtures copies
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

CI runs three jobs on every push and pull request: SwiftLint; the core on Linux (format check, vectors copy check, build with warnings as errors, tests); and on macOS, the package tests, the app build and every test on an iOS Simulator.

## Shared test vectors

The Swift core and the TypeScript core of the case page read the same file of expectations, `test-vectors.json` (version 2, 466 cases). It is generated from the product specification by the script that verifies every figure in it, so neither core can drift from the spec unnoticed. `SharedVectorsTests` runs every case and fails if any case has no check or the count differs.

This repository stands alone, so it carries a copy of the file. `scripts/sync-vectors.sh` refreshes it from `../shared/test-vectors.json`; with `--check` it exits with an error when the copy is stale. The same comparison runs as a test whenever the shared file sits next to the repository.

## Why XcodeGen

The app target is declared in `project.yml` and the Xcode project is generated, never committed.

* **A committed `.xcodeproj`** was rejected: its diffs are unreadable and it conflicts on almost every merge.
* **Tuist** was rejected for now: more than a single thin target needs, and it brings its own toolchain and versioning to maintain.
* **Swift Package Manager alone** cannot produce an iOS app bundle.

XcodeGen keeps the project as one short, reviewable file. All code that matters lives in the Swift package, so the app target stays thin.

## Core logic

* **Money is `Decimal`**, created from text (`.exact("187.01")`), never from floating point literals. Rounding happens only at display.
* **Trading maths** for isolated margin and linear contracts, with the maintenance margin on the entry notional: size and margin from each other, quantity, liquidation price from margin and size (so adding margin moves it), unrealised and realised PnL, return on margin, take profit and stop loss price from a target return and back, largest loss before liquidation, buffer left, distance to liquidation, fees, funding, effective leverage, price move and slippage limit.
* **Venue rules are injected** through `TradingRules`. The demo assumptions are a maintenance margin rate of 0.5%, a fee of 0.05% of the notional at each fill (the size on open, quantity times exit price on close), fees left out of the liquidation price, and a $10.00 minimum margin.
* **Risk rule** (`RiskRule`): the state is the worse of the buffer reading (above 50% Safe, 20 to 50% Caution, below 20% Danger) and the distance floor (under 5% at least Caution, under 2% Danger), on unrounded values, with the reason line that set it. A worse state is entered at once; a better one only through a band of 5 points of buffer and 0.5 points of distance, and a user action reads fresh. The Distance meter maps 0 to 20% of the mark price onto its track. The thresholds are injected because they are not validated with people yet.
* **Number formatting** in one place: two decimals for dollars, price decimals by magnitude (2, 4 or 6), the sign before the currency symbol with a true minus sign, no sign on zero, K, M, B and T only for market statistics. Two figures round toward danger: the liquidation price rounds toward the mark, and distance and buffer round down. A band of decimals or a unit is always chosen from the value after the rounding used to show it: 0.99999 reads `$1.00`, a long liquidation price of 0.99994 reads `$1.00`, 999.995 reads `$1.00K` and 999,999 reads `$1.00M`. The demo walk stores each price at the decimals it is shown with. Separators follow the region passed in; the currency is always dollars.
* **Amount input** is a small state machine that keeps exactly what was typed (`$70`, `$70.`, `$70.5`), refuses keys that would make an invalid amount, and reads pasted text with the region's separators.
* **Order ticket** in margin or size mode (the field typed last holds when leverage changes), validated with every issue at once and the figure its message needs: above available, below the minimum margin, leverage out of range, missing limit price, take profit or stop loss on the wrong side of the reference price, stop loss beyond liquidation. On an open position, auto close is checked against the mark and adds notices when a stop keeps a profit or a take profit closes at a loss.
* **Position actions**: close estimates for a share of a position, the minimum left after a partial close, and adding margin with the readings before and after.
* **Order flow** from review to result: reviewing, price moved (from 0.10%, or a change of state; must be accepted), submitting with a slippage limit, then filled, rejected, not sent or unknown, with lookup until the order is found, confirmed absent or still checking. Only a rejection or a request that never left says nothing was charged.
* **Price feed** behind a protocol returning an `AsyncStream`. The demo feed is a seeded random walk, so tests, previews and recordings replay the same session.
* **Live mode** (logic only, no screens yet): prices come from Hyperliquid's public, read only data; funds, orders and fills stay simulated.
  * `LiveMarketData` is one session per app process. It runs one `HyperliquidClient`, so there is one socket however many screens listen.
  * It shows only the spec's markets that the venue lists, from each snapshot, and never shows a demo price.
  * A market with no valid mark for 10 seconds, or with a closed connection, goes Stale. It keeps its last reading, and writes and fills are off.
  * When prices return, the session reads the gap's candles and runs `StaleGapCheck` on every open position in that market.
  * The client takes a `metaAndAssetCtxs` snapshot, then subscribes to `activeAssetCtx` for each market.
  * It reconnects after 1, 2, 4, 8 and 16 seconds, then every 30. The backoff resets only after the connection delivers a valid mark.
  * It pings every 50 seconds and replaces a socket that sends no frame for 100 seconds. A failed refresh keeps the socket.
  * Stopping closes the socket and cancels any request in flight.
  * Every venue number is read as an exact decimal from its string.
  * The liquidation price follows the venue's rule for isolated margin, with its margin tiers and maintenance deduction (`LiquidationModel.venueIsolated`), and live fills pay 0.045%.
  * The demo walk is never mixed with live prices.
  * The parsing tests run on fixtures written from the venue's public docs and labelled as such: the venue has not been reached from the build environment yet.

## Demo data

Every price, balance, position and result in `DemoData` and `DemoPriceFeed` is **demo data**. None of it is a real price, a real account or a real result, and nothing here connects to a venue or to the network. The interface will label demo data and simulated funds wherever they appear.

## Typography and licences

The interface typeface is [Archivo](https://github.com/Omnibus-Type/Archivo), a variable font with weight (100 to 900) and width (62 to 125) axes, by the Archivo Project Authors. It ships in `Packages/PerpetualsKit/Sources/DesignSystem/Resources/Fonts/` with its licence, the SIL Open Font License 1.1 (`OFL.txt`), and is bundled with the app under that licence.

The market coin marks in `Resources/CoinIcons/` are unmodified copies from [web3icons](https://github.com/0xa3k5/web3icons) (`@web3icons/core` 4.0.62), MIT, "Copyright (c) 2024 0xa3k5". The licence travels with them in `LICENSE`, and `SOURCES.md` records the origin and SHA-256 of each file. PENGU has no openly licensed mark, so it gets a neutral lettered monogram instead.

Design tokens are mirrored from the Figma file, which is their source of truth. Their values change in Figma first.
