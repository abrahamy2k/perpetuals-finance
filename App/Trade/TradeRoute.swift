import TradingCore

/// Screens pushed over Home in the trade flow.
enum TradeRoute: Hashable {
    case market(String)
    case ticket(String, Direction)
    /// With its Add margin sheet up when that is what was asked for.
    case position(String, addsMargin: Bool = false)
    /// An order that is being checked, or a limit that waits.
    case order(OrderDetailView.Order)
}
