import TradingCore

/// Screens pushed over Home in the trade flow.
enum TradeRoute: Hashable {
    case market(String)
    case ticket(String, Direction)
    case position(String)
    /// Pending order, by the write's client order ID.
    case pending(String)
}
