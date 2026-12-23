import Foundation
import TradingCore

/// What the app opens to, read from launch arguments so previews, UI tests and the case's scenarios
/// can open a fixed state. With none of them the app opens on live prices. Any of them keeps the app on the fixed
/// table, away from the network, unless `-prices` says otherwise.
struct LaunchConfiguration {
    enum Prices: String {
        case live
        /// The venue's saved answer: the example prices. With `-home-state` they hold still.
        case snapshot
        case table
    }

    /// `-live-start waiting` or `-live-start failed`: the splash while live prices are asked for, and after they did
    /// not answer. Neither asks anyone for anything.
    enum StartFixture: String {
        case waiting
        case failed
    }

    /// `-prices live|snapshot|table`.
    var prices = Prices.table
    var startFixture: StartFixture?
    /// `-chart loading|failed`: every chart in that state.
    var chartStatus: MarketChart.Status?
    /// `-late-liquidation DOGE`: the position in this market is found liquidated when delayed prices return, 5 s in or
    /// `-fixture-after N` seconds in.
    var lateLiquidation: String?
    /// `-late-liquidation-after N`: at its own time, when another fixture plays too.
    var lateLiquidationAfter: Int?

    /// Scripted Home state. Set means prices hold still, so the state stays exactly as designed.
    var scenario: HomeOverview.Scenario?
    /// Forces the Increase Contrast treatment on top of the system setting.
    var increaseContrast = false
    /// Forces the Reduce Transparency treatment on top of the system setting.
    var reduceTransparency = false
    /// Forces Reduce Motion on top of the system setting.
    var reduceMotion = false
    /// The outcome a send produces, to show each result. Sent by default.
    var sendOutcome = SendOutcome.sent
    /// How the simulated venue answers the next confirmed order. Filled by default.
    var orderAnswer = OrderAnswer.filled
    /// The first Add funds fails, to show the Failed state.
    var addFundsFails = false
    /// `-add-funds-unknown`: Add funds gets no answer and becomes a Pending item in Wallet.
    var addFundsUnknown = false
    /// `-resolve filled|rejected|notSent|stuck` and `-resolve-after N` (2 to 120 s, default 12): how an unknown
    /// write resolves in the demo. Stuck never resolves and reads Still checking at 20 s.
    var resolveOutcome: PendingOutcome? = .filled
    var resolveAfter = 12
    /// `-while-away`: the launch marks are applied as if they arrived while the app was closed, so what ended shows
    /// on the While you were away card (with `-mark DOGE=0.2100`, the liquidation).
    var whileAway = false
    /// `-feed stale` or `-feed error`: the demo's Stale and feed error states.
    var feed = FeedMode.live
    /// `-mark SOL=201`: a market's mark at launch, to show a trigger or a fill.
    var marks: [String: Decimal] = [:]
    /// `-stale-after 4`: prices go Stale after this many seconds, to show open sheets turning read only.
    var staleAfter: Int?
    /// `-fixture-move SOL=188.00`: one scripted mark after launch (the price moved fixture), 10 s in, or
    /// `-fixture-after N` seconds in (2 to 120).
    var fixtureMove: (ticker: String, price: Decimal)?
    var fixtureAfter = 10

    /// The app opens on the splash. A scripted state opens straight on it; `-splash` shows it there too, and
    /// `-splash-hold` keeps it, to look at it.
    var showsSplash = false
    var holdsSplash = false

    init(scenario: HomeOverview.Scenario? = nil, increaseContrast: Bool = false, reduceTransparency: Bool = false) {
        self.scenario = scenario
        self.increaseContrast = increaseContrast
        self.reduceTransparency = reduceTransparency
    }

    /// Every argument of the app starts a scripted visit.
    private static let own = [
        "-home-state", "-splash", "-splash-hold", "-increase-contrast", "-reduce-transparency", "-reduce-motion",
        "-send-outcome", "-add-funds-fails", "-add-funds-unknown", "-while-away", "-resolve", "-resolve-after", "-feed",
        "-stale-after", "-fixture-move", "-fixture-after", "-mark", "-order-answer", "-chart", "-late-liquidation",
    ]

    init(arguments: [String]) {
        readPrices(arguments)
        if let index = arguments.lastIndex(of: "-home-state"), arguments.indices.contains(index + 1) {
            scenario = HomeOverview.Scenario(rawValue: arguments[index + 1])
        }
        holdsSplash = arguments.contains("-splash-hold")
        showsSplash = scenario == nil || holdsSplash || arguments.contains("-splash")
        increaseContrast = arguments.contains("-increase-contrast")
        reduceTransparency = arguments.contains("-reduce-transparency")
        reduceMotion = arguments.contains("-reduce-motion")
        if let index = arguments.firstIndex(of: "-send-outcome"), arguments.indices.contains(index + 1) {
            sendOutcome = SendOutcome(rawValue: arguments[index + 1]) ?? .sent
        }
        addFundsFails = arguments.contains("-add-funds-fails")
        readPending(arguments)
        if let index = arguments.firstIndex(of: "-feed"), arguments.indices.contains(index + 1) {
            feed = FeedMode(rawValue: arguments[index + 1]) ?? .live
        }
        if let index = arguments.firstIndex(of: "-stale-after"), arguments.indices.contains(index + 1) {
            staleAfter = Int(arguments[index + 1])
        }
        if let index = arguments.firstIndex(of: "-fixture-move"), arguments.indices.contains(index + 1) {
            let parts = arguments[index + 1].split(separator: "=")
            if parts.count == 2,
                let value = Decimal(string: String(parts[1]), locale: Locale(identifier: "en_US_POSIX"))
            {
                fixtureMove = (String(parts[0]), value)
            }
        }
        if let index = arguments.firstIndex(of: "-fixture-after"), arguments.indices.contains(index + 1),
            let seconds = Int(arguments[index + 1])
        {
            fixtureAfter = min(max(seconds, 2), 120)
        }
        for (index, argument) in arguments.enumerated()
        where argument == "-mark" && arguments.indices.contains(index + 1) {
            let parts = arguments[index + 1].split(separator: "=")
            if parts.count == 2,
                let value = Decimal(string: String(parts[1]), locale: Locale(identifier: "en_US_POSIX"))
            {
                marks[String(parts[0])] = value
            }
        }
        if let index = arguments.firstIndex(of: "-order-answer"), arguments.indices.contains(index + 1) {
            orderAnswer = OrderAnswer(rawValue: arguments[index + 1]) ?? .filled
        }
    }

    /// Where prices come from, and the states only live prices have.
    private mutating func readPrices(_ arguments: [String]) {
        func value(_ name: String) -> String? {
            guard let index = arguments.lastIndex(of: name), arguments.indices.contains(index + 1) else { return nil }
            return arguments[index + 1]
        }
        startFixture = value("-live-start").flatMap { StartFixture(rawValue: $0) }
        let isScripted = Self.own.contains { arguments.contains($0) }
        prices = startFixture == nil && isScripted ? .table : .live
        if let choice = value("-prices").flatMap({ Prices(rawValue: $0) }) { prices = choice }
        chartStatus = ["loading": MarketChart.Status.loading, "failed": .failed][value("-chart") ?? ""]
        lateLiquidation = value("-late-liquidation")
        lateLiquidationAfter = value("-late-liquidation-after").flatMap { Int($0) }.map { min(max($0, 2), 120) }
    }

    /// The pending write fixtures.
    private mutating func readPending(_ arguments: [String]) {
        addFundsUnknown = arguments.contains("-add-funds-unknown")
        whileAway = arguments.contains("-while-away")
        if let index = arguments.firstIndex(of: "-resolve"), arguments.indices.contains(index + 1) {
            let value = arguments[index + 1]
            resolveOutcome = value == "stuck" ? nil : (PendingOutcome(rawValue: value) ?? .filled)
        }
        if let index = arguments.firstIndex(of: "-resolve-after"), arguments.indices.contains(index + 1),
            let seconds = Int(arguments[index + 1])
        {
            resolveAfter = min(max(seconds, 2), 120)
        }
    }
}
