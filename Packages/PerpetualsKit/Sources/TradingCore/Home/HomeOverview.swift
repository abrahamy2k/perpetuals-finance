import Foundation

/// Everything Home shows, as display ready values. Pure and deterministic, so each state
/// can be tested on any platform and rendered the same way in previews, UI tests and the app.
public struct HomeOverview: Hashable, Sendable {
    /// The states Home is designed for. Both show a balance; Home never opens empty.
    public enum Scenario: String, CaseIterable, Sendable {
        /// Every position Safe or Caution. Home shows no positions section.
        case standard
        /// A position in Danger. Home adds one compact safety line with Add margin.
        case danger
        /// Nothing available and no positions: only Add funds shows.
        case zeroBalance
    }

    public enum ActionKind: String, CaseIterable, Sendable {
        case addFunds
        case send
        case trade

        public var title: String {
            switch self {
            case .addFunds: "Add funds"
            case .send: "Send"
            case .trade: "Trade"
            }
        }
    }

    /// The one line Home shows for the riskiest position: Danger (triangle, colour, Add margin) or Caution
    /// (grey, no triangle, View). Nothing in Safe.
    public struct SafetyLine: Hashable, Sendable {
        public let positionID: String
        public let ticker: String
        /// For example `2.6% to liquidation`.
        public let distanceText: String
        public let state: RiskState
        public var direction: Direction = .long
        /// The full state label, `Caution · under 5% to liquidation` or `Danger`.
        public var label: String?
        public var actionTitle: String { state == .danger ? "Add margin" : "View" }

        /// The line as assistive tech reads it: the state first, because the triangle has no
        /// name. `Danger. DOGE long, 1.5% to liquidation.` or `Caution, under 5% to liquidation. DOGE long, …`.
        public func accessibilityLabel(delayedFor lastUpdated: String? = nil) -> String {
            let state =
                self.state == .danger
                ? "Danger."
                : (label ?? "Caution").replacingOccurrences(of: " \u{00B7}", with: ",") + "."
            let delay = lastUpdated.map { " Prices delayed, \($0.prefix(1).lowercased() + $0.dropFirst())" } ?? ""
            return "\(state) \(ticker) \(direction.rawValue), \(distanceText).\(delay)"
        }

        /// The action button's name: `Add margin to DOGE` or `View DOGE`.
        public var actionAccessibilityLabel: String {
            state == .danger ? "Add margin to \(ticker)" : "View \(ticker)"
        }
    }

    public struct Mover: Identifiable, Hashable, Sendable {
        public let ticker: String
        public let changeText: String
        public let isGain: Bool
        public var id: String { ticker }
    }

    public struct MarketRow: Identifiable, Hashable, Sendable {
        public let ticker: String
        public let name: String
        public let leverageText: String
        public let priceText: String
        public let changeText: String
        /// `nil` when the change rounds to zero: neither colour.
        public let isGain: Bool?
        public var id: String { ticker }
    }

    public struct Reward: Identifiable, Hashable, Sendable {
        public let ticker: String
        public let amountText: String
        public let isPaid: Bool
        /// What earns it: `Trade XRP`.
        public var condition: String { "Trade \(ticker)" }
        /// The condition, or `Paid` once the reward has been credited. The card stays either way.
        public var title: String { isPaid ? "Paid" : condition }
        public var id: String { ticker }
        /// `+5 USDC, Trade XRP`, or `+5 USDC, XRP, Paid`: a paid card keeps its market for VoiceOver.
        public var accessibilityLabel: String {
            isPaid ? "\(amountText), \(ticker), \(title)" : "\(amountText), \(title)"
        }
    }

    public struct Banner: Hashable, Sendable {
        public let ticker: String
        public let title: String
        public let body: String
    }

    public let equity: Decimal
    /// `Total equity (USDC)` figure, for example `$2,291.75`.
    public let equityText: String
    /// Dollars free to trade or send.
    public let available: Decimal
    /// `$1,950.14 available` under the equity, `$0.00 available` too; `nil` only when total equity is zero.
    public var availableText: String? { equity > 0 ? NumberFormat.dollars(available) + " available" : nil }
    public let actions: [ActionKind]
    public let safetyLine: SafetyLine?
    public let rewards: [Reward]
    public let banner: Banner
    public let gainers: [Mover]
    public let losers: [Mover]
    public let markets: [MarketRow]

    /// Home's market list, in the order of the design.
    public static let marketOrder = ["BTC", "ETH", "XRP", "SOL", "DOGE", "TRX", "LTC"]

    /// Rewards offered on Home: the amount in USDC and the market to trade for it.
    public static let rewardOffers: [(ticker: String, amount: Int)] = [
        ("XRP", 5), ("JUP", 10), ("ETH", 15), ("DOT", 10),
    ]

    /// What the first position in a market pays, or `nil` when it has no card.
    public static func rewardAmount(for symbol: String) -> Decimal? {
        rewardOffers.first { "\($0.ticker)-USD" == symbol }.map { Decimal($0.amount) }
    }

    /// - Parameter ranking: the markets as of the last minute on live prices, so the lists change order at most once a
    ///   minute. The markets themselves otherwise.
    public init(
        account: Account,
        positions: [Position],
        markets: [LiveMarket],
        ranking: [LiveMarket]? = nil,
        reserved: Decimal = 0,
        paidRewards: Set<String> = [],
        riskRule: RiskRule = .standard
    ) {
        let bySymbol = Dictionary(markets.map { ($0.listing.symbol, $0) }, uniquingKeysWith: { first, _ in first })
        let snapshots = positions.compactMap { position in
            bySymbol[position.marketSymbol].map {
                position.snapshot(markPrice: $0.markPrice, rules: $0.rules, riskRule: riskRule)
            }
        }
        let summary = account.summary(of: snapshots)
        equity = summary.equity + reserved
        equityText = NumberFormat.dollars(summary.equity + reserved)
        available = account.available
        // With no equity there is nothing to send or trade: Add funds only. Nothing available keeps all three.
        actions = equity > 0 ? ActionKind.allCases : [.addFunds]

        safetyLine = snapshots.sortedByRisk(rule: riskRule)
            .first { riskRule.assess($0.risk).state != .safe }
            .map { snapshot in
                SafetyLine(
                    positionID: snapshot.position.id,
                    ticker: bySymbol[snapshot.position.marketSymbol]?.listing.baseAsset
                        ?? snapshot.position.marketSymbol,
                    distanceText: NumberFormat.distancePercent(
                        snapshot.risk.distanceToLiquidation, liquidation: snapshot.liquidationPrice)
                        + " to liquidation",
                    state: riskRule.assess(snapshot.risk).state,
                    direction: snapshot.position.direction,
                    label: riskRule.assess(snapshot.risk).label
                )
            }

        rewards = Self.rewardOffers.map { offer in
            Reward(
                ticker: offer.ticker, amountText: "+\(offer.amount) USDC",
                isPaid: paidRewards.contains("\(offer.ticker)-USD"))
        }
        banner = Banner(
            ticker: "ETH",
            title: "Trade ETH perpetuals",
            body: "Long or short ETH-USD from \(Self.wholeDollars(TradingRules.demo.minimumMargin)) of margin."
        )

        // Who is in the lists, and in what order, comes from `ranking`; what they read is the figure now.
        let movers = LiveMarkets.gainersAndLosers(ranking ?? markets)
        gainers = movers.gainers.map { Self.mover(bySymbol[$0.id] ?? $0) }
        losers = movers.losers.map { Self.mover(bySymbol[$0.id] ?? $0) }

        self.markets = Self.marketOrder.compactMap { ticker in
            bySymbol["\(ticker)-USD"].map(Self.row(for:))
        }
    }

    /// A market list row: ticker, name, maximum leverage, price and the 24 hour change.
    public static func row(for market: LiveMarket) -> MarketRow {
        let change = market.change24h ?? 0
        let rounded = (change * 100).rounded(scale: 2)
        return MarketRow(
            ticker: market.listing.baseAsset,
            name: market.listing.name,
            leverageText: NumberFormat.leverage(market.maxLeverage),
            priceText: NumberFormat.price(market.markPrice),
            changeText: NumberFormat.signedPercent(change),
            isGain: rounded == 0 ? nil : rounded > 0
        )
    }

    private static func mover(_ market: LiveMarket) -> Mover {
        let change = market.change24h ?? 0
        return Mover(
            ticker: market.listing.baseAsset,
            changeText: NumberFormat.signedPercent(change),
            isGain: change > 0
        )
    }

    /// `$10` for a whole amount, `$10.50` otherwise.
    private static func wholeDollars(_ amount: Decimal) -> String {
        let text = NumberFormat.dollars(amount)
        return text.hasSuffix(".00") ? String(text.dropLast(3)) : text
    }
}

// MARK: - Demo

extension HomeOverview {
    /// DOGE's mark in the Danger state: the long opened at $0.2340 is 1.5% from liquidation ($0.2118).
    public static let dangerDOGEMark = Decimal.exact("0.2150")

    /// Home for a scenario, on the demo account, positions and the 22 demo markets at their opening prices.
    public static func demo(_ scenario: Scenario) -> HomeOverview {
        HomeOverview(
            account: demoAccount(scenario),
            positions: demoPositions(scenario),
            markets: demoMarkets(scenario)
        )
    }

    public static func demoAccount(_ scenario: Scenario) -> Account {
        scenario == .zeroBalance ? Account(available: 0) : DemoData.account
    }

    /// The demo positions for a scenario. Danger keeps every seeded position as it is, SOL's $173.28 stop
    /// loss included: the scenario moves DOGE instead.
    public static func demoPositions(_ scenario: Scenario) -> [Position] {
        scenario == .zeroBalance ? [] : DemoData.positions
    }

    /// The demo markets for a scenario. Danger moves DOGE to `dangerDOGEMark`, as web's fixture
    /// `move=DOGE-USD:0.2150` does, keeping the same previous day price, so its 24 hour change follows the move.
    public static func demoMarkets(_ scenario: Scenario) -> [LiveMarket] {
        DemoData.specMarkets.map { market in
            guard scenario == .danger, market.baseAsset == "DOGE" else { return LiveMarket(demo: market) }
            var moved = market
            let previousDay = market.price / (1 + market.change24h)
            moved.price = dangerDOGEMark
            moved.change24h = LiveMarkets.change24h(mark: dangerDOGEMark, previousDay: previousDay) ?? 0
            return LiveMarket(demo: moved)
        }
    }
}

extension LiveMarket {
    /// A demo market as the demo session serves it, under the demo trading rules.
    public init(demo market: Market) {
        self.init(
            listing: MarketListing(baseAsset: market.baseAsset, name: market.name),
            markPrice: market.price,
            change24h: market.change24h,
            maxLeverage: market.maxLeverage,
            margin: VenueMarginRule(maxLeverage: market.maxLeverage),
            // The dataset has these figures for SOL alone.
            fundingRatePerHour: market.baseAsset == "SOL" ? DemoData.solStats.fundingRatePerHour : nil,
            openInterest: market.baseAsset == "SOL" ? DemoData.solStats.openInterest : nil,
            volume24h: market.baseAsset == "SOL" ? DemoData.solStats.volume24h : nil,
            rules: DemoData.rules
        )
    }
}
