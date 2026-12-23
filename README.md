# Perpetuals Finance for iOS

A native iOS app for trading perpetual futures: markets, long and short positions, leverage, take profit and stop loss, and a review step before every order, built in Swift and SwiftUI for iOS 26 and later. Prices, 24 hour change and leverage limits come from Hyperliquid's public data. Money, orders and positions are simulated, and the three open positions are examples placed around the current price.

Wherever the app shows leverage, it shows the liquidation price and the distance to it: before you commit, while you hold, when you exit.

Designed and built by Abraham Toro Gómez.

The case study, with its decisions and trade-offs, is not published yet. It will be at [abrahamux.com](https://abrahamux.com).

## Status

| Layer | State |
|---|---|
| Stack: Swift package, app target, tooling, CI | In place |
| Core logic: models, trading maths, risk rule, formatting, input, validation, order flow, price feed, demo data | In place, with unit tests and the shared test vectors |
| Design tokens and typography | In place, mirrored from Figma |
| Interface: Home (Default, Danger, $0) with rewards that pay and links to every market it names, Send USDC, Trade, market detail, a price chart with five ranges, 1m to 1d, that reads point by point under a finger, the order ticket (market and limit, size switch), Leverage sheet, Auto close, Review, held in Danger, and a result that draws the new position's distance, Positions (list with Orders, detail, Close, Add margin, and take profit and stop loss dragged on the chart), Markets, Wallet and Add funds | In place. The UI tests of this version have not run yet (see What has been verified) |
| Live Activity, risk alerts, Search screen | Not built yet |

The app opens on the splash, asks for live prices and goes on to Home by itself. **Opening it connects the device to Hyperliquid's public API**, read only and with no key; this project has no link with Hyperliquid. If the prices do not answer within 6 seconds, the splash says so and offers two ways on: try again, or open with example prices, which are one real answer of 22 December 2026 moved by a script. A visit never goes from one to the other by itself, and nothing is kept between visits.

Any of these launch arguments starts a scripted visit for previews, UI tests and the case's scenarios, on a fixed table of invented prices and away from the network. `-prices` changes the prices under it:

| Argument | Effect |
|---|---|
| `-prices live`, `snapshot` or `table` | Live prices, the saved answer of the venue, or the fixed table. With `-home-state` the saved prices hold still |
| `-live-start waiting` or `failed` | The splash while live prices are asked for, and after they did not answer, with no request made |
| `-chart loading` or `failed` | Every chart in that state |
| `-late-liquidation DOGE` | The position in that market is found liquidated when delayed prices return, after `-fixture-after` seconds |
| `-late-liquidation-after N` | The same at its own time, when another fixture plays too |
| `-home-state standard`, `danger` or `zeroBalance` | Home in that state, prices held still |
| `-send-outcome sent`, `notSent`, `rejected` or `unknown` | The outcome the demo send produces |
| `-order-answer filled`, `rejected`, `notSent` or `unknown` | How the simulated venue answers the next order (a retry fills) |
| `-add-funds-fails` | The first Add funds fails, to show Failed |
| `-add-funds-unknown` | Add funds gets no answer and shows in Wallet as Pending |
| `-resolve filled`, `rejected`, `notSent` or `stuck` | How a write with no answer resolves; `stuck` never does and reads Still checking after 20 s |
| `-resolve-after 30` | Seconds until it resolves, 2 to 120 (12 by default) |
| `-while-away` | The launch marks count as prices that moved while the app was closed, to show While you were away (with `-mark DOGE=0.2100`) |
| `-splash` | The splash before a scripted state. A visit on live prices always opens on it |
| `-splash-hold` | The splash stays, to look at it |
| `-hold-drawn 60` | Debug builds only: the button of Review in Danger, drawn as 60% into a hold. It sends nothing |
| `-reduce-motion` | Reduce Motion, on top of the system setting |
| `-increase-contrast` | The Increase Contrast treatment, on top of the system setting |
| `-reduce-transparency` | The Reduce Transparency treatment (opaque dock and sheets), on top of the system setting |
| `-feed stale` or `-feed error` | The Stale and feed error states, writes off |
| `-stale-after 10` | Prices go Stale after 10 s, to show open sheets turning read only. Send keeps working: it does not depend on prices |
| `-mark SOL=201` | A market's mark at launch, to show a trigger or a fill |
| `-fixture-move SOL=188.00` | One scripted mark 10 s after launch (the price moved fixture) |
| `-fixture-after 20` | Seconds until that mark, 2 to 120 (10 by default). In a debug build a UI test can call it sooner (`App/Shell/ScriptedMoment.swift`) |

### What has been verified

* **On every push, on Linux:** `TradingCore` and its 425 tests. Every one of the 708 shared test vectors is asserted, and the coverage test fails if a case is skipped or compares nothing. Also SwiftLint and swift-format in strict mode, the hashes of the vectors and the coin marks.
* **On macOS, by hand:** the app build and the UI tests on the iPhone 17 Pro Simulator, with a screenshot of each state. There are 130 UI tests, and five more that only record films.
  * The last commit that compiled and ran there is `989e452`: 119 of its 128 UI tests passed.
  * What came after it has only been checked on Linux, where the app itself does not compile. The nine that failed are corrected and have not run again.
  * The last green run of everything was on `637bd0f`, the version in `main`, with 82 UI tests.
* **Not verified on a device:** haptics, Liquid Glass on hardware, VoiceOver and performance.
* iOS 26 draws a partial-detent sheet, such as Leverage, as floating glass inset from the screen edges, so its content appears at about 0.96 scale on a 402 pt screen. This is platform behaviour and the app keeps it. The UI tests measure sheet layout in the sheet's own points.
* The accessibility audit fails CI on hit areas, labels and traits. Its contrast check is **report only**: Xcode's heuristic misreads text on glass and Archivo, and every flag so far measured above 4.5:1 on the composited captures. Each flag is printed in the `A11Y-CONTRAST` section of the test log, marked reviewed with its measured ratio or new. A new flag is measured, and anything under 4.5:1 is fixed.

## Structure

```
.
├── project.yml                   App target, defined for XcodeGen
├── App/
│   ├── PerpetualsApp.swift       Entry point
│   ├── Shell/                    Root view, tabs, launch arguments, display preferences
│   ├── Markets/                  Markets list with filters
│   ├── Wallet/                   Wallet and Add funds
│   ├── Positions/                Positions list, position detail, Close and Add margin sheets
│   ├── Trade/                    Market picker, market detail, order ticket, Leverage sheet and ruler
│   ├── Send/                     Send USDC sheet, AddressField, SendResultView, model
│   ├── Home/                     Home screen, its sections, model and previews
│   ├── Components/               The fixed field and the glass cards over it, buttons, press response, keypad, dock, Liquid Glass modifier, top scroll edge, coin mark
│   └── Assets.xcassets           App icon (default, dark, tinted), coin marks (copies of Resources/CoinIcons), Home images
├── UITests/                      The flows and their main states, with screenshots kept in the test results
├── Packages/PerpetualsKit/
│   ├── Package.swift             Swift 6 manifest
│   ├── Package@swift-5.10.swift  Same targets, for Swift 5.10 toolchains
│   ├── Sources/
│   │   ├── TradingCore/          Foundation only; builds on Linux
│   │   │   ├── Account/          Demo account, ledger, orders with no answer, triggers, position rows
│   │   │   ├── Home/             What Home shows, the splash's timeline
│   │   │   ├── Trade/            Auto close, chart scale and touch, price history, the opening moment
│   │   │   ├── Send/             Send flow and its checks
│   │   │   ├── Interaction/      Press response, the end of a position
│   │   │   ├── Resources/        The saved answer of the venue
│   │   │   ├── Models/           Market, Position, Order, Account, Activity, Risk, TradingRules
│   │   │   ├── Math/             TradingMath, exact Decimal helpers
│   │   │   ├── Formatting/       NumberFormat
│   │   │   ├── Input/            AmountInput (keypad state machine)
│   │   │   ├── Ticket/           OrderTicket, TicketValidator, OrderFlow, HoldToSend
│   │   │   ├── Feed/             PriceFeed protocol, seeded DemoPriceFeed
│   │   │   ├── Live/             Venue client, live and scripted sessions, the start of a visit, example positions, gap check
│   │   │   └── DemoData/         Demo dataset
│   │   └── DesignSystem/         Colour, spacing and radius tokens; Archivo typography
│   └── Tests/
│       ├── TradingCoreTests/
│       │   ├── Vectors/          Copy of the shared test vectors and the runner that reads them
│       │   ├── Fixtures/         Venue responses written from its public docs (doc derived)
│       │   └── Live/             Client and session tests on scripted fake sockets
│       └── DesignSystemTests/    Apple platforms only
├── Resources/Info.plist          The launch screen; Xcode generates the rest
├── Resources/CoinIcons/          Market coin marks (MIT, see LICENSE and SOURCES.md there), copied into the asset catalog; retired ones in archive/
├── Resources/UIIcons/            LICENSE and SOURCES.md of the interface icons (Tabler, MIT) in the asset catalog
├── scripts/sync-vectors.sh       Refreshes or checks the vectors and fixtures copies
├── scripts/check-danger-colour.sh  Checks that Danger has one colour
├── scripts/check-ui-tests-offline.sh  Checks that no UI test can use the network
├── scripts/ui-tests.py           The UI tests in groups, the most useful first
├── scripts/mac-checks.sh         Every check and test, on your own Mac
├── scripts/record-films.sh       Records the films of the app, one UI test per shot
├── scripts/check-coin-assets.sh  Checks the catalog's coin marks against Resources/CoinIcons
├── .github/workflows/ci.yml
├── .swiftlint.yml
├── .swift-format
└── LICENSE                       All rights reserved, except the third-party assets noted in it
```

## Requirements

* Xcode 26.6 or later with the iOS 26 SDK (the version CI builds with), on macOS Tahoe 26 or later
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
swift format lint --strict --recursive App UITests Packages/PerpetualsKit/Sources Packages/PerpetualsKit/Tests
```

The workflow has three jobs. The first two run on every push, and on a pull request only when it comes from a fork, so no commit is checked twice. The macOS job starts only by hand, because a macOS runner costs about ten times a Linux one: no push and no pull request starts it. *Run workflow* asks for one of three passes: `build` compiles the app and every test in a few minutes and lists all the errors it finds; `full` compiles, runs the UI tests on the Simulator and then records the films if there is time; `film` records the shots of `FilmTests` and runs nothing else. It waits for the other two jobs to pass.
* **Lint:** SwiftLint, from an image pinned by digest, and a check that no UI test is left out of the groups of `scripts/ui-tests.py`.
* **Core on Linux** (Swift 6.2):
  * the swift-format check;
  * the SHA-256 of the vectors and fixtures copies, against `Tests/TradingCoreTests/SHA256SUMS`;
  * the asset catalog's coin marks, against their licensed sources;
  * a build of the package and its tests with warnings as errors;
  * the tests.
* **macOS** (Xcode 26.6): the app build, then the UI tests on an iOS Simulator (iPhone 17 Pro, 402 × 874 pt, the size of the Figma frames). The core is not tested again here.
  * The job never goes over 40 minutes, or 38 if asked. A build that fails ends it at once.
  * The UI tests run in seven groups, the captures that are looked at first in the first one. A failure in one does not stop the next. Each uploads its results, log and captures as it ends (`ui-tests-look`, `ui-tests-screens` and so on).
  * Four minutes before that no more tests run. What was left out is listed by name in the summary, and the run is not green: green means that every test ran and passed.

## Running everything on a Mac

`scripts/mac-checks.sh` runs every check and test of CI, on Xcode 26.6 with XcodeGen 2.49.1, and writes
everything to `mac-checks/`:

```sh
brew install xcodegen swiftlint     # once; check xcodegen --version reads 2.49.1
scripts/mac-checks.sh          # checks, project, core tests, build, unit and UI tests, audit, captures
scripts/mac-checks.sh audit    # the accessibility audit only (AccessibilityAuditTests)
```

What it does, in order:
1. The checks: vectors against their SHA-256, coin marks against their sources, one Danger colour, SwiftLint and
   swift-format in strict mode.
2. `xcodegen generate`, then `swift test` on the package.
3. Picks the iPhone 17 Pro Simulator (402 × 874 pt, the Figma frame size) or the first iPhone, and sets the status
   bar to 9:41 with full bars.
4. `xcodebuild build`, then `xcodebuild test` with a result bundle: the unit tests, every UI test and the system
   accessibility audit (`AccessibilityAuditTests.testAuditEveryMainScreen` and `testVoiceOverOrderOnHome`).
5. Exports every kept screenshot from the result bundle to `mac-checks/captures/` and lists them in
   `captures.txt`.

The same commands by hand:

```sh
xcodegen generate
swift test --package-path Packages/PerpetualsKit --parallel
xcodebuild build -project Perpetuals.xcodeproj -scheme Perpetuals \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' CODE_SIGNING_ALLOWED=NO
xcodebuild test -project Perpetuals.xcodeproj -scheme Perpetuals \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -resultBundlePath mac-checks/Tests.xcresult \
  CODE_SIGNING_ALLOWED=NO
xcodebuild test -project Perpetuals.xcodeproj -scheme Perpetuals \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -only-testing:PerpetualsUITests/AccessibilityAuditTests CODE_SIGNING_ALLOWED=NO
xcrun xcresulttool export attachments --path mac-checks/Tests.xcresult --output-path mac-checks/captures
```

The captures the UI tests keep (189): `autoclose-at-liquidation`, `autoclose-ax5`, `autoclose-danger`, `autoclose-lines`, `autoclose-lines-close`, `autoclose-short-nothing-set`, `autoclose-typing`, `chart-ax5`, `chart-failed`, `chart-loading`, `chart-market-1d`, `chart-market-1h`, `chart-position-1h`, `chart-reading-ax5`, `chart-reading-market`, `chart-reading-position`, `chart-stale`, `ending-liquidated`, `ending-stop-loss`, `ending-take-profit`, `home-after-splash-reduce-motion`, `home-away-ax5`, `home-away-liquidated`, `home-caution-ax5`, `home-caution-line`, `home-danger`, `home-danger-ax5`, `home-danger-ax5-scrolled`, `home-default`, `home-default-increase-contrast`, `home-default-markets`, `home-default-reduce-transparency`, `home-delayed-ax5`, `home-example-prices`, `home-field-rewards-swiped`, `home-field-scrolled`, `home-movers-banner`, `home-nothing-available`, `home-reward-paid`, `home-stale`, `home-while-away-ended`, `home-zero-balance`, `market-detail-example-prices`, `market-detail-open-position`, `market-detail-pengu`, `market-detail-scrolled`, `markets-1-list`, `markets-detail-stale`, `markets-example-prices`, `markets-feed-error`, `markets-filtered-empty`, `markets-gainers`, `markets-pengu`, `markets-row-under-title`, `markets-scrolled`, `nav-home-to-position-back`, `opened-ax5`, `opened-caution`, `opened-danger`, `opened-done-positions`, `opened-reduce-motion`, `opened-turns-liquidated`, `opened-turns-stop-loss`, `opened-turns-take-profit`, `opened-under-a-notice`, `opened-view-position`, `position-add-margin-above-size`, `position-add-margin-added`, `position-add-margin-danger-chips`, `position-add-margin-leave-danger`, `position-add-margin-needs-funds`, `position-add-margin-safe-added`, `position-closed-part-banner`, `position-closed-summary`, `position-detail-ax5`, `position-detail-scrolled`, `position-liquidated-while-delayed`, `position-margin-ended-first`, `positions-1-list`, `positions-2-detail-sol`, `positions-3-close-50`, `positions-add-margin-50`, `positions-add-margin-added-result`, `positions-add-margin-reach-safe`, `positions-add-margin-rejected`, `positions-after-close`, `positions-ax5`, `positions-cancel-dialog`, `positions-card-in-band`, `positions-close-back-to-available`, `positions-close-typed`, `positions-close-unknown`, `positions-closed-by-take-profit`, `positions-danger-card`, `positions-detail-caution-label`, `positions-detail-doge-caution`, `positions-detail-new-eth-short`, `positions-detail-stale`, `positions-empty`, `positions-history-ax5`, `positions-limit-filled`, `positions-liquidated`, `positions-order-cancelled-banner`, `positions-order-detail`, `positions-pending-order`, `positions-reward-history`, `positions-row-short-label`, `positions-scrolled`, `positions-stale`, `positions-with-orders`, `review-danger`, `review-danger-confirm`, `review-danger-holding`, `review-liquidation-over`, `review-liquidation-over-ax5`, `review-opened-grain`, `send-1-amount`, `send-2-address-empty`, `send-3-address-invalid`, `send-4-address-valid`, `send-5-review`, `send-6-sent`, `send-7-home-after`, `send-address-xxxl`, `send-amount-above-available`, `send-amount-ax5`, `send-amount-max`, `send-event-over-the-sheet`, `send-liquidation-over`, `send-nothing-available`, `send-result-rejected`, `send-result-unknown`, `send-review-ax5`, `send-review-xxxl`, `send-sent-after-fill`, `splash`, `splash-failed`, `splash-failed-ax5`, `splash-slow`, `stale-add-margin`, `stale-auto-close`, `stale-close`, `stale-review`, `title-markets`, `title-positions`, `title-wallet`, `trade-1-picker`, `trade-3-ticket-empty`, `trade-4-ticket-amount`, `trade-5-leverage-5x`, `trade-6-leverage-25x-caution`, `trade-7-ticket-25x`, `trade-8-review`, `trade-9-result`, `trade-autoclose-error`, `trade-autoclose-filled`, `trade-leverage-25x-expanded`, `trade-leverage-ax-stepper`, `trade-leverage-ax5`, `trade-leverage-btc-80x-danger`, `trade-picker-search`, `trade-result-limit`, `trade-review-ax5`, `trade-review-price-moved`, `trade-review-rejected`, `trade-review-take-profit-passed`, `trade-ticket-above-available`, `trade-ticket-after-add-funds`, `trade-ticket-autoclose`, `trade-ticket-ax5`, `trade-ticket-fee-above-available`, `trade-ticket-limit`, `trade-ticket-limit-wrong-side`, `trade-ticket-second-position`, `trade-ticket-short`, `trade-ticket-size-mode`, `trade-ticket-third-position`, `wallet-1-overview`, `wallet-2-add-funds`, `wallet-3-after-add`, `wallet-activity-ax5`, `wallet-add-funds-failed`, `wallet-addfunds-banner`, `wallet-ax5`, `wallet-hidden`, `wallet-pending-add-funds`, `wallet-reserved-for-orders`, `wallet-reward-paid`, `wallet-scrolled`.

## Shared test vectors

The Swift core here and the TypeScript core of the web demo carry the same file of expectations, `test-vectors.json` (version 2, 708 cases), so neither can drift from the other unnoticed. It is generated from the product specification, whose figures a script checks. The `source` block names the specification, that script and the generator with their SHA-256; they are not published. `SharedVectorsTests` runs every case and fails if any case makes no comparison or if the count differs.

This repository stands alone, so it carries a copy of the file and of the venue fixtures.
* `scripts/sync-vectors.sh` copies both from `../shared` and records their SHA-256 in `Tests/TradingCoreTests/SHA256SUMS`.
* `scripts/sync-vectors.sh --check` never skips. It verifies every copied file against the recorded hashes, and when `../shared` sits next to the repository it also checks that the copies match it.
* CI runs the check without `../shared`, so the recorded hashes are what CI enforces.
* The recorded hash of the vectors changes only when the file is regenerated.

## Why XcodeGen

The app target is declared in `project.yml` and the Xcode project is generated, never committed.

* **A committed `.xcodeproj`** was rejected: its diffs are unreadable and it conflicts on almost every merge.
* **Tuist** was rejected for now: more than a single thin target needs, and it brings its own toolchain and versioning to maintain.
* **Swift Package Manager alone** cannot produce an iOS app bundle.

XcodeGen keeps the project as one short, reviewable file. All code that matters lives in the Swift package, so the app target stays thin.

## Core logic

Comments say the rule the code follows. A number such as `Figma 1495:2372` is the frame a screen was built from.

* **Money is `Decimal`**, created from text (`.exact("187.01")`), never from floating point literals. Rounding happens only at display.
* **Trading maths** for isolated margin and linear contracts, with the maintenance margin on the entry notional: size and margin from each other, quantity, liquidation price from margin and size (so adding margin moves it), unrealised and realised PnL, return on margin, take profit and stop loss price from a target return and back, largest loss before liquidation, buffer left, distance to liquidation, fees, funding, effective leverage, price move and slippage limit.
* **Venue rules are injected** through `TradingRules`. The demo assumptions are a maintenance margin rate of 0.5%, a fee of 0.05% of the notional at each fill (the size on open, quantity times exit price on close), fees left out of the liquidation price, and a $10.00 minimum margin.
* **Risk rule** (`RiskRule`): the state is the worse of the buffer reading (above 50% Safe, 20 to 50% Caution, below 20% Danger) and the distance floor (under 5% at least Caution, under 2% Danger), on unrounded values, with the reason line that set it. A worse state is entered at once; a better one only through a band of 5 points of buffer and 0.5 points of distance, and a user action reads fresh. The Distance meter maps 0 to 20% of the mark price onto its track. The thresholds are injected because they are not validated with people yet.
* **Number formatting** in one place: two decimals for dollars, price decimals by magnitude (2, 4 or 6), the sign before the currency symbol with a true minus sign, no sign on zero, K, M, B and T only for market statistics. Two figures round toward danger: the liquidation price rounds toward the mark, and distance and buffer round down. A band of decimals or a unit is always chosen from the value after the rounding used to show it: 0.99999 reads `$1.00`, a long liquidation price of 0.99994 reads `$1.00`, 999.995 reads `$1.00K` and 999,999 reads `$1.00M`. The demo walk stores each price at the decimals it is shown with. Separators follow the region passed in; the currency is always dollars.
* **Amount input** is a small state machine that keeps exactly what was typed (`$70`, `$70.`, `$70.5`), refuses keys that would make an invalid amount, and reads pasted text with the region's separators.
* **Order ticket** in margin or size mode (the field typed last holds when leverage changes), validated with every issue at once and the figure its message needs: above available, below the minimum margin, leverage out of range, missing limit price, limit on the wrong side of the current price, take profit or stop loss on the wrong side of the reference price, stop loss beyond liquidation. On an open position, auto close is checked against the mark and adds notices when a stop keeps a profit or a take profit closes at a loss.
* **Position actions**: close estimates for a share of a position, the minimum left after a partial close, and adding margin with the readings before and after.
* **Order flow** from review to result: reviewing, price moved (from 0.50%, or a change of state; must be accepted), submitting with a slippage limit, then filled, rejected, not sent or unknown, with lookup until the order is found, confirmed absent or still checking. Only a rejection or a request that never left says nothing was charged.
* **Price feed** behind a protocol returning an `AsyncStream`. The demo feed is a seeded random walk, so tests, previews and recordings replay the same session.
* **Rewards**: the first position opened in XRP, JUP, ETH or DOT pays that market's card once, inside the same core path that every fill takes (a market order, a resting limit, an unknown order that resolves to filled). The reward is its own ledger row after the open, so the open's figures never change.
* **Live prices** come from Hyperliquid's public, read only data; funds, orders and fills stay simulated.
  * A visit starts (`LiveFeed.start`) only when the answer with every market and one price from the socket have both arrived, so a network that blocks one of them never opens an app that would freeze.
  * The three example positions (`ExamplePositions`) are placed around the prices of that moment: SOL and ETH with a gain, and DOGE solved backwards so it always opens 4.35% from liquidation, in Caution. Every other figure comes from the core.
  * The screens get a new view at most twice a second. Movers and filtered lists change order once a minute, with the refresh.
  * A chart asks for one minute candles of the last hour and five minute candles of the last 24 hours, once per visit and again after a gap or an error. Live prices extend it.
  * A session is `LiveMarketData` or `DemoMarketData` (the seeded walk), behind one `MarketData` interface; one source per session, never mixed.
  * `LiveMarketData` is one session per app process. It runs one `HyperliquidClient`, so there is one socket however many screens listen. A listener that joins late first gets the current state, and the session stops when the last listener leaves.
  * It shows only the spec's markets that the venue lists, from each snapshot, and never shows a demo price.
  * A market with no valid mark for 10 seconds, or with a closed connection, goes Stale. It keeps its last reading, and writes and fills are off.
  * When prices return, the session sends `restored`, then the gap check (`StaleGapCheck`) of each open position, then the price. A market with open positions stays Stale while the gap's candles load, for at most 5 seconds. A market without positions needs no candles and is never held, and other markets keep flowing.
  * A snapshot counts as of the time it was requested: a newer socket price stays, while the venue's leverage and tiers from the snapshot apply.
  * The client takes a `metaAndAssetCtxs` snapshot, then subscribes to `activeAssetCtx` for each market.
  * An attempt to connect has 15 seconds for its request and its socket, and so has the refresh of every minute.
  * A price 10 seconds or more after the last one ends a gap, also when the clock slept with the app in the background.
  * It reconnects after 1, 2, 4, 8 and 16 seconds, then every 30. The backoff resets only once a connection holds: it delivered a valid mark and stayed open for 30 seconds.
  * It pings every 50 seconds and replaces a socket exactly 100 seconds after its last frame of any kind. A failed refresh keeps the socket.
  * Stopping closes the socket and cancels any request in flight.
  * Every venue number is read as an exact decimal from its string.
  * The liquidation price follows the venue's rule for isolated margin, with its margin tiers and maintenance deduction (`LiquidationModel.venueIsolated`), and live fills pay 0.045%.
  * The demo walk is never mixed with live prices.
  * The parsing tests run on fixtures written from the venue's public docs, labelled as such, and on the saved answer. No test uses the network.

## Demo data

Every balance, position, order and result is **simulated**, on any prices. Every price in `DemoData` is invented, for the tests and the scripted states. The example prices (`Resources/snapshot-2026-12-22.json`) are one real answer of the venue, cut to these 22 markets; from there a script moves them, so what follows is not real either. Both run on `DemoMarketData`, never touch the network and never mix with live prices.

The 22 markets are real tickers. On the fixed table each market's maximum leverage, the 0.05% fee and the 0.5% maintenance margin are figures chosen for this product. On live and example prices they are the venue's: its limits, its maintenance rule and its 0.045% base fee. BTC, ETH, XRP, SOL, LTC, UNI, ADA, TRX, DOGE, PENGU, JUP, DOT, BNB, LINK, ARB, SUSHI, SUI, AVAX, NEAR, RENDER, LDO and TIA.

## Licence

* **This repository's own code and documentation:** all rights reserved, copyright 2026 Abraham Toro Gómez (`LICENSE`). You may read it; reuse needs written permission.
* **The Archivo typeface:** SIL Open Font License 1.1, with its licence beside the font files.
* **The coin marks in `Resources/CoinIcons/`:** MIT, with their licence and sources beside them.
* **The interface icons:** [Tabler Icons](https://tabler.io/icons), MIT, with their licence and sources in `Resources/UIIcons/`.
* **The images bg1, bg2, render-eth, reward-xrp and reward-jup, the app icon and the splash:** not covered by the repository licence. They may not be reused.

## Typography and third-party assets

The interface typeface is [Archivo](https://github.com/Omnibus-Type/Archivo), a variable font with weight (100 to 900) and width (62 to 125) axes, by the Archivo Project Authors. It ships in `Packages/PerpetualsKit/Sources/DesignSystem/Resources/Fonts/` with its licence, the SIL Open Font License 1.1 (`OFL.txt`), and is bundled with the app under that licence.

The market coin marks in `Resources/CoinIcons/` are unmodified copies from [web3icons](https://github.com/0xa3k5/web3icons) (`@web3icons/core` 4.0.62), MIT, "Copyright (c) 2024 0xa3k5". The licence travels with them in `LICENSE`, and `SOURCES.md` records the origin and SHA-256 of each file. PENGU has no openly licensed mark, so the app shows its initial in neutral text.

Design tokens are mirrored from the Figma file, which is their source of truth. Their values change in Figma first.
