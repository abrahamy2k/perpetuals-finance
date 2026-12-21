import Foundation

extension DemoAccount {
    static func base(_ symbol: String) -> String { symbol.replacingOccurrences(of: "-USD", with: "") }

    /// The result after fees of a close: gross − close fee − the open fee of the closed share, each in cents.
    static func result(_ estimate: CloseEstimate, position: Position, rules: TradingRules) -> Decimal {
        let openFee = (TradingMath.fee(notional: position.size, rate: rules.feeRate) * estimate.share).cents
        return estimate.grossPnL.cents - estimate.feeCents - openFee
    }

    /// A position the system closed: liquidation, or its stop loss or take profit at their own price. The Wallet row
    /// is the change in available (flows.md §8 v2.6).
    mutating func applyTrigger(_ trigger: Trigger, to position: Position, rules: TradingRules) {
        switch trigger {
        case .liquidated(let price):
            closed[position.id] = ClosedSummary(
                kind: .liquidated, marketSymbol: position.marketSymbol, direction: position.direction,
                result: -position.margin, returned: 0, price: price, margin: position.margin
            )
            record(
                .liquidated(direction: position.direction, leverage: position.leverage),
                symbol: position.marketSymbol, amount: -position.margin, positionID: position.id,
                cash: CashMove(
                    title: "Liquidated", amount: 0, note: "Margin \(NumberFormat.dollars(position.margin)) lost")
            )
        case .stopLoss(let price, let estimate), .takeProfit(let price, let estimate):
            let takeProfit: Bool = if case .takeProfit = trigger { true } else { false }
            let returned = estimate.cashBack
            let result = Self.result(estimate, position: position, rules: rules)
            available += returned
            closed[position.id] = ClosedSummary(
                kind: takeProfit ? .takeProfit : .stopLoss, marketSymbol: position.marketSymbol,
                direction: position.direction, result: result, returned: returned, price: price,
                margin: position.margin
            )
            record(
                .autoClosed(
                    takeProfit: takeProfit, direction: position.direction, leverage: position.leverage,
                    margin: position.margin
                ),
                symbol: position.marketSymbol, amount: result, positionID: position.id,
                cash: CashMove(
                    title: takeProfit ? "Take profit" : "Stop loss", amount: returned,
                    note: CashMove.after(estimate.feeCents))
            )
        }
    }
}
