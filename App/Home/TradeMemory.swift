import TradingCore

/// What the visit remembers of the person's trades.
struct TradeMemory {
    /// The markets last traded, newest first: what Search and the picker show before anything is typed.
    private(set) var recent = TradeDemo.recent
    /// The leverage last kept with Done in each market, by symbol.
    var leverage: [String: Int] = [:]

    mutating func traded(_ ticker: String) {
        recent = Array(([ticker] + recent.filter { $0 != ticker }).prefix(2))
    }
}
