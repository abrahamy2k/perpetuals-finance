import Foundation
import Observation
import TradingCore

/// The order ticket (T1) in market mode: the typed margin, the leverage and what they mean.
@MainActor
@Observable
final class TicketModel {
    let market: Market
    let direction: Direction
    let available: Decimal
    private(set) var input = AmountInput()
    var leverage: Int

    init(market: Market, direction: Direction, available: Decimal, lastLeverage: Int?) {
        self.market = market
        self.direction = direction
        self.available = available
        leverage = OrderTicket.rememberedLeverage(
            last: lastLeverage, rules: DemoData.rules, maximum: market.maxLeverage
        )
    }

    var ticket: OrderTicket {
        OrderTicket(market: market, direction: direction, amount: input.value, leverage: leverage)
    }

    var state: TicketState {
        TicketValidator.evaluate(ticket, available: available, rules: DemoData.rules)
    }

    var reading: LeverageReading {
        LeverageReading(
            market: market, direction: direction, leverage: leverage, margin: input.value, rules: DemoData.rules
        )
    }

    /// The line under the amount: the liquidation line, the empty prompt, or the first error.
    var line: String {
        if case .empty = state { return TicketCopy.enterAmount }
        if let issue = state.issues.first { return TicketCopy.message(for: issue) }
        return reading.ticketLine
    }

    var hasIssue: Bool { !state.issues.isEmpty }

    var canReview: Bool {
        if case .valid = state { return true }
        return false
    }

    func press(_ key: AmountInput.Key) {
        input.press(key)
    }
}
