import Foundation
import Observation
import TradingCore

/// Where a visit's prices come from. A visit has one source from its start to its end, and nothing moves it to another.
enum PriceSource {
    /// The fixed table of the tests, in a scripted state.
    case table(HomeOverview.Scenario)
    /// Example prices: one real answer of the venue, saved, then moved by a script.
    case saved
    /// The venue's prices, already started.
    case live(LiveFeed)
}

/// The prices of a visit as the screens read them, from any source: the markets, which of them are delayed, and their
/// charts. The account is valued on them elsewhere.
@MainActor
@Observable
final class PriceBoard {
    /// Observed, so a ticket, its Review and the positions follow every price.
    private(set) var markets: [LiveMarket]
    /// What lists are ordered by: on live prices, the markets as of the last minute.
    private(set) var ranking: [LiveMarket]
    private(set) var mode: FeedMode
    /// Markets with no price for 10 seconds, or on a lost connection. Scripted prices stop for every market at once.
    private(set) var delayed: Set<String> = []
    private var updates: [String: Date] = [:]
    private var lastUpdate: Date
    /// Scripted prices: the day before the visit, then every price since.
    private var histories: [String: PriceHistory] = [:]
    /// Live prices: the charts that were opened.
    private var charts: [String: MarketChart] = [:]

    /// Called after every change, to value the account on it.
    @ObservationIgnored var changed: () -> Void = {}

    let source: PriceSource
    private let session: DemoMarketData?
    /// Prices hold still, so a scripted state stays exactly as designed.
    private let holds: Bool
    /// `-chart loading|failed`: how every chart reads, to look at it.
    private let chartStatus: MarketChart.Status?

    init(
        source: PriceSource,
        holds: Bool,
        mode: FeedMode = .live,
        marks: [String: Decimal] = [:],
        chartStatus: MarketChart.Status? = nil
    ) {
        self.source = source
        self.holds = holds
        self.mode = mode
        self.chartStatus = chartStatus
        // A Stale feed opens as the case's scenario does: the last marks arrived 6 minutes ago.
        let start = mode == .stale ? Date().addingTimeInterval(-360) : Date()
        lastUpdate = start
        let opening: [LiveMarket] =
            switch source {
            case .table(let scenario): HomeOverview.demoMarkets(scenario)
            case .saved: SavedPrices.markets
            case .live(let feed): feed.markets
            }
        let markets = opening.map { market in
            marks[market.listing.baseAsset].map { market.moved(to: $0) } ?? market
        }
        self.markets = markets
        ranking = markets
        if case .live = source {
            session = nil
        } else {
            // One walk step every 3 s, so a normal review does not open on a moved price. Seed 7, shared with the web
            // demo (flows.md §7).
            session = DemoMarketData(seed: DemoData.seed, markets: markets, stepSeconds: 3)
            for market in opening {
                // The danger state's own mark comes after the day of the table, as a fixture's does.
                let day = Self.tableMarket(source, market.id) ?? market
                var history = PriceHistory(market: day.market, endingAt: start)
                if let now = markets.first(where: { $0.id == market.id }), now.markPrice != day.markPrice {
                    history.append(mark: now.markPrice, at: start)
                }
                histories[market.id] = history
            }
        }
    }

    private static func tableMarket(_ source: PriceSource, _ symbol: String) -> LiveMarket? {
        guard case .table = source else { return nil }
        return DemoData.market(symbol).map { LiveMarket(demo: $0) }
    }

    // MARK: Reading

    func market(_ symbol: String) -> LiveMarket? {
        markets.first { $0.id == symbol }
    }

    /// The rules of a market. Every market on screen has its own; the fallback is never drawn.
    func rules(_ symbol: String) -> TradingRules {
        market(symbol)?.rules ?? DemoData.rules
    }

    /// What is wrong with the prices of one market, if anything.
    func feed(of symbol: String) -> FeedMode {
        mode == .live && isDelayed(symbol) ? .stale : mode
    }

    func isDelayed(_ symbol: String) -> Bool {
        mode != .live || delayed.contains(symbol)
    }

    func lastUpdate(of symbol: String) -> Date {
        updates[symbol] ?? lastUpdate
    }

    /// Prices for what the account uses: delayed when any of these markets is, or when all are.
    func feed(using symbols: Set<String>) -> FeedMode {
        guard mode == .live else { return mode }
        let isDown = !markets.isEmpty && markets.allSatisfy { delayed.contains($0.id) }
        return isDown || !delayed.isDisjoint(with: symbols) ? .stale : .live
    }

    /// The oldest reading among these markets, or among all of them.
    func oldestUpdate(among symbols: Set<String>) -> Date {
        let used = symbols.isEmpty ? Array(updates.values) : symbols.compactMap { updates[$0] }
        return used.min() ?? lastUpdate
    }

    func chart(_ symbol: String) -> MarketChart {
        if let chartStatus { return MarketChart(status: chartStatus) }
        if case .live = source { return charts[symbol] ?? MarketChart(status: .loading) }
        let history = histories[symbol]
        // The table gives a 24h high for SOL alone; on the saved prices it is the chart's own.
        let high: Decimal? =
            if case .saved = source {
                history?.high
            } else {
                symbol == "SOL-USD" ? DemoData.solStats.high24h : nil
            }
        return MarketChart(status: .ready, history: history, high24h: high)
    }

    /// Says which chart is on screen, or none. On live prices this asks for its candles, and again after a failure.
    func openChart(_ symbol: String?) {
        if case .live(let feed) = source { feed.openChart(symbol) }
    }

    // MARK: Prices

    /// Follows the prices until the view goes away.
    func follow() async {
        if case .live(let feed) = source {
            feed.onView = { [weak self] in self?.show($0) }
            feed.show()
            return
        }
        guard let session, !holds, mode == .live else { return }
        for await event in session.events() {
            // Stale: the last marks stay, and so do the charts.
            guard mode == .live, case .price(let market, _) = event else { continue }
            place(market)
        }
    }

    private func show(_ view: LiveFeed.View) {
        markets = view.markets
        ranking = view.ranking
        delayed = view.stale
        updates = view.lastUpdate
        charts = view.charts
        changed()
    }

    private func place(_ market: LiveMarket) {
        guard let index = markets.firstIndex(where: { $0.id == market.id }) else { return }
        markets[index] = market
        ranking = markets
        lastUpdate = Date()
        histories[market.id]?.append(mark: market.markPrice, at: lastUpdate)
        changed()
    }

    /// One scripted mark, as the §7 fixtures do.
    func move(_ ticker: String, to price: Decimal) {
        guard let market = markets.first(where: { $0.listing.baseAsset == ticker }) else { return }
        place(market.moved(to: price))
    }

    /// Prices stop arriving: the last reading stays and writes stop.
    func goStale() {
        mode = .stale
        changed()
    }

    /// The feed never connected; Try again connects it.
    func retry() {
        mode = .live
        lastUpdate = Date()
        changed()
    }
}
