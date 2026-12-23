import Foundation

extension DemoAccount {
    static func base(_ symbol: String) -> String { symbol.replacingOccurrences(of: "-USD", with: "") }

    /// The result after fees of a close: the core's one definition, `CloseEstimate.resultAfterFees`.
    static func result(_ estimate: CloseEstimate, position: Position, rules: TradingRules) -> Decimal {
        estimate.resultAfterFees
    }

    /// A position the system closed: liquidation, or its stop loss or take profit at their own price. The Wallet row
    /// is the change in available (flows.md §8 v2.6).
    /// Prices came back and show that the mark reached the liquidation price while they were delayed. False when the
    /// position had already ended.
    @discardableResult
    public mutating func liquidate(positionID: String, price: Decimal, whileDelayedAt at: Date) -> Bool {
        guard let index = positions.firstIndex(where: { $0.id == positionID }) else { return false }
        applyTrigger(.liquidated(price: price), to: positions.remove(at: index), rules: .demo, at: at)
        closed[positionID]?.whileDelayed = true
        return true
    }

    mutating func applyTrigger(_ trigger: Trigger, to position: Position, rules: TradingRules, at: Date = Date()) {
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
                    title: "Liquidated", amount: 0, note: "Margin \(NumberFormat.dollars(position.margin)) lost"),
                at: at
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
