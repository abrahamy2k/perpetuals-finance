import Foundation
import TradingCore

/// What the screens look up in the session.
extension HomeModel {
    /// Every market at the price of now, in the order the lists keep.
    var allMarkets: [LiveMarket] { markets }

    /// What lists are ordered by: on live prices the markets as of the last minute, so rows do not jump.
    var ranking: [LiveMarket] { live == nil ? markets : liveView.ranking }

    /// The rules a market trades under: the venue's own on live prices.
    func rules(_ symbol: String) -> TradingRules { market(symbol: symbol)?.rules ?? .demo }

    /// The rules a pending write is resolved with: those of the market it acts on.
    func rules(writing id: String) -> TradingRules {
        guard let write = account.pending.first(where: { $0.id == id }) else { return .demo }
        let position = account.positions.first { $0.id == write.positionID }
        return position.map { rules($0.marketSymbol) } ?? .demo
    }

    // MARK: Freshness

    /// Writes on a market stop while its price is not live.
    func isStale(_ symbol: String) -> Bool { feed != .live || liveView.stale.contains(symbol) }

    /// Whether the venue's answer can fill now: never at a delayed price.
    func canFill(_ symbol: String) -> Bool {
        PriceFreshness.canFill(isStale: isStale(symbol), lastUpdate: liveView.lastUpdate[symbol], now: Date())
    }

    /// What Positions and Wallet say: their figures stand on the markets of the open positions.
    var accountFeed: FeedMode { feedMode(over: account.positions.map(\.marketSymbol)) }

    /// What Markets says: any market.
    var marketsFeed: FeedMode { feedMode(over: markets.map(\.id)) }

    /// What Home says: every market the account uses, those of its resting orders too.
    var homeFeed: FeedMode { feedMode(over: Array(HomeDelayed.usedSymbols(account))) }

    private func feedMode(over symbols: [String]) -> FeedMode {
        guard feed == .live else { return feed }
        return symbols.contains(where: isStale) ? .stale : .live
    }

    func lastUpdate(of symbol: String) -> Date { liveView.lastUpdate[symbol] ?? lastUpdate }

    /// The oldest reading among the delayed markets, for the line on Markets.
    var marketsUpdate: Date {
        markets.map(\.id).filter(isStale).map(lastUpdate(of:)).min() ?? lastUpdate
    }

    /// The oldest reading the account stands on.
    var oldestUpdate: Date { HomeDelayed.usedSymbols(account).map(lastUpdate(of:)).min() ?? lastUpdate }

    // MARK: Charts

    /// A market's chart. On live prices it loads once its screen asks for it (`showChart`).
    func chart(_ symbol: String) -> ChartSeries {
        if live != nil { return liveView.charts[symbol] ?? ChartSeries(status: .loading) }
        guard let history = priceHistory[symbol] else { return ChartSeries(status: .failed) }
        // The demo table gives a 24h high for SOL alone; on the saved prices it is the chart's own.
        guard rules(symbol) != .demo else {
            return ChartSeries(
                status: .ready(history), high24h: symbol == "SOL-USD" ? DemoData.solStats.high24h : nil)
        }
        let high = history.points(in: .oneDay, now: .now).max { $0.price < $1.price }
        return ChartSeries(status: .ready(history), high24h: high?.amount)
    }

    /// Says which chart is on screen, or none. After an error this asks again.
    func showChart(_ symbol: String?) { live?.open(chart: symbol) }

    func market(_ ticker: String) -> LiveMarket? {
        markets.first { $0.listing.baseAsset == ticker }
    }

    func market(symbol: String) -> LiveMarket? {
        markets.first { $0.listing.symbol == symbol }
    }

    /// The day's move of a market, for under a meter that carries no warning: `SOL down 4.80% in 24h`.
    func dayMove(symbol: String) -> String? {
        market(symbol: symbol).flatMap { TicketCopy.dayMove(asset: $0.listing.baseAsset, change24h: $0.change24h) }
    }

    /// The leverage last chosen on a market, or that of its open position: what the ticket starts from.
    func lastLeverage(on symbol: String) -> Int? {
        memory.leverage[symbol] ?? account.positions.first { $0.marketSymbol == symbol }?.leverage
    }

    var history: [ActivityEntry] { account.history }

    /// Open positions at the latest marks, riskiest first.
    var snapshots: [PositionSnapshot] {
        account.positions.compactMap { position in
            market(symbol: position.marketSymbol).map {
                position.snapshot(markPrice: $0.markPrice, rules: $0.rules)
            }
        }
        .sortedByRisk()
    }

    func snapshot(_ positionID: String) -> PositionSnapshot? {
        snapshots.first { $0.position.id == positionID }
    }
}
