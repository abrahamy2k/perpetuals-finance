import Foundation
import TradingCore

/// Where a visit's prices come from.
enum PriceSource: String {
    /// The venue's public prices.
    case live
    /// The venue's saved answer, moved by a script.
    case example
    /// The fixed table of the scripted states.
    case table
    /// Live prices that do not answer, to show the choice.
    case failed
}

/// What the app opens to, read from launch arguments so previews, UI tests and the case's scenarios
/// can open a fixed state. With no arguments the app opens on live prices.
struct LaunchConfiguration {
    /// Scripted Home state. Set means prices hold still, so the state stays exactly as designed.
    var scenario: HomeOverview.Scenario?
    /// `-prices live|example|table|failed`. Live by default; a scripted state or price is on the table.
    var prices = PriceSource.table
    /// The splash plays on a normal opening. A fixed state opens on its screen, or with `-splash`.
    var showsSplash = false
    /// Forces the Increase Contrast treatment on top of the system setting.
    var increaseContrast = false
    /// Forces the Reduce Transparency treatment on top of the system setting.
    var reduceTransparency = false
    /// The outcome a send produces, the demo scenario setting of flows.md §6. Sent by default.
    var sendOutcome = SendOutcome.sent
    /// How the simulated venue answers the next confirmed order. Filled by default.
    var orderAnswer = OrderAnswer.filled
    /// The first Add funds fails, to show the Failed state.
    /// `-add-funds-unknown`: Add funds gets no answer and becomes a Pending item in Wallet.
    var addFundsAnswer = OrderAnswer.filled
    /// `-resolve filled|rejected|notSent|stuck` and `-resolve-after N` (2 to 120 s, default 12): how an unknown
    /// write resolves in the demo (flows.md §6 v2.5). Stuck never resolves and reads Still checking at 20 s.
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
    /// `-fixture-move SOL=188.00`: one scripted mark after launch (the §7 price moved fixture), 10 s in, or
    /// `-fixture-after N` seconds in (2 to 120).
    var fixtureMove: (ticker: String, price: Decimal)?
    var fixtureAfter = 10

    init(scenario: HomeOverview.Scenario? = nil, increaseContrast: Bool = false, reduceTransparency: Bool = false) {
        self.scenario = scenario
        self.increaseContrast = increaseContrast
        self.reduceTransparency = reduceTransparency
    }

    init(arguments: [String]) {
        if let index = arguments.lastIndex(of: "-home-state"), arguments.indices.contains(index + 1) {
            scenario = HomeOverview.Scenario(rawValue: arguments[index + 1])
        }
        showsSplash = scenario == nil || arguments.contains("-splash")
        increaseContrast = arguments.contains("-increase-contrast")
        reduceTransparency = arguments.contains("-reduce-transparency")
        if let index = arguments.firstIndex(of: "-send-outcome"), arguments.indices.contains(index + 1) {
            sendOutcome = SendOutcome(rawValue: arguments[index + 1]) ?? .sent
        }
        readPrices(arguments)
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

    private mutating func readPrices(_ arguments: [String]) {
        let scripted = ["-feed", "-stale-after", "-fixture-move", "-mark", "-while-away"]
        prices = scenario != nil || arguments.contains(where: scripted.contains) ? .table : .live
        if let index = arguments.firstIndex(of: "-prices"), arguments.indices.contains(index + 1) {
            prices = PriceSource(rawValue: arguments[index + 1]) ?? prices
        }
    }

    /// The pending write fixtures (flows.md §6 v2.5).
    private mutating func readPending(_ arguments: [String]) {
        if arguments.contains("-add-funds-fails") { addFundsAnswer = .rejected }
        if arguments.contains("-add-funds-unknown") { addFundsAnswer = .unknown }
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
