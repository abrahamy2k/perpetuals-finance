import TradingCore

/// Screens pushed over Home in the trade flow.
enum TradeRoute: Hashable {
    case market(String)
    case ticket(String, Direction)
    case position(String)
    /// A limit that waits for its price.
    case order(String)
    /// An order not confirmed yet, by the write's client order ID.
    case pending(String)
}
