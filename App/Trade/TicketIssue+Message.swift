import TradingCore

extension TicketIssue {
    /// The short line the ticket shows under the amount.
    var message: String {
        switch self {
        case .aboveAvailable(let available):
            "Above your \(NumberFormat.dollars(available)) available."
        case .belowMinimum(let minimum):
            "Margin starts at \(NumberFormat.dollars(minimum))."
        case .leverageOutOfRange(let maximum):
            "Leverage goes up to \(NumberFormat.leverage(maximum)) here."
        case .limitPriceMissing:
            "Enter a limit price."
        case .takeProfitWrongSide(let price):
            "Take profit must be past the price, \(NumberFormat.price(price))."
        case .stopLossWrongSide(let price):
            "Stop loss must be before the price, \(NumberFormat.price(price))."
        case .stopLossBeyondLiquidation(let price):
            "Liquidation comes first, at \(NumberFormat.price(price))."
        case .stopLossKeepsProfit, .takeProfitAtLoss:
            "Check your auto close prices."
        }
    }
}
