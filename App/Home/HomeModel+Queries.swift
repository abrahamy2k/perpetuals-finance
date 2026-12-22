import Foundation
import TradingCore

/// Read-only questions the screens ask the session.
extension HomeModel {
    var allMarkets: [LiveMarket] { prices.markets }

    func market(_ ticker: String) -> LiveMarket? { prices.market("\(ticker)-USD") }

    func market(symbol: String) -> LiveMarket? { prices.market(symbol) }

    /// The leverage of the open position on a market, the ticket's remembered leverage.
    func lastLeverage(on symbol: String) -> Int? {
        account.positions.first { $0.marketSymbol == symbol }?.leverage
    }

    /// The markets the account is valued on.
    private var used: Set<String> { HomeDelayed.usedSymbols(account) }

    /// Prices for the account as a whole: delayed when a market it uses is.
    var feed: FeedMode { prices.feed(using: used) }
    var isStale: Bool { feed != .live }

    /// When those prices last arrived, for "Last updated 6 min ago."
    var lastUpdate: Date { prices.oldestUpdate(among: used) }

    /// Whether a market and side already has an open position (the second position notice).
    /// The count aware notice for a ticket (v2.4): one open reads "a second position", two or more
    /// "You already have 2 SOL longs. This opens another position."; nothing when none is open.
    func secondPositionNotice(_ market: Market, _ direction: Direction) -> String? {
        let open = account.openCount(symbol: market.symbol, direction: direction)
        return open == 0 ? nil : TicketCopy.secondPosition(base: market.baseAsset, direction: direction, count: open)
    }

    func hasPosition(symbol: String, direction: Direction) -> Bool {
        account.openCount(symbol: symbol, direction: direction) > 0
    }

    /// Positions that share a market and side with another, which their rows tell apart by entry and time.
    func sharesMarket(_ position: Position) -> Bool {
        account.positions.filter { $0.marketSymbol == position.marketSymbol && $0.direction == position.direction }
            .count > 1
    }

    /// The pending write on a position (a close or margin), which pauses its writes.
    func pendingWrite(onPosition id: String) -> PendingWrite? {
        account.pending.first { $0.positionID == id }
    }

    /// While prices are delayed for the account, Home's line says so and its action becomes a chevron.
    var isDelayed: Bool {
        feed == .error || (feed == .stale && !(account.positions.isEmpty && account.orders.isEmpty))
    }

    func isCancelPending(_ orderID: String) -> Bool {
        account.pending.contains { if case .cancel(let order) = $0.kind { order.id == orderID } else { false } }
    }
}
