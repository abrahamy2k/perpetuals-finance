import Foundation
import Observation
import TradingCore

/// The order ticket (T1): market or limit, the typed margin or size, the leverage, Auto close,
/// and what they mean.
@MainActor
@Observable
final class TicketModel {
    private struct Typed {
        let mode: AmountMode
        let input: AmountInput
        let written: AmountInput
        let leverage: Int
    }

    enum Target: Hashable {
        case amount
        case limitPrice
    }

    /// The market at its latest price: the ticket and its Review follow the demo tick.
    private(set) var market: Market
    /// Review is open: a limit price that follows the market holds still under it.
    var isReviewing = false
    /// Long or Short, switchable on the ticket.
    private(set) var direction: Direction
    /// `Auto close cleared. Set it again for this short.` after a side switch cleared it.
    private(set) var sideNotice: String?
    /// The same order pending (blocked) or another in this market and side pending (warned), flows.md §6.
    var duplicate: PendingDuplicate?
    /// Follows the account, so funds added from the ticket clear its error (flow H).
    var available: Decimal
    private(set) var input = AmountInput()
    private(set) var limitInput = AmountInput(maxIntegerDigits: 7, maxFractionDigits: 6)
    private(set) var isLimit = false
    /// Which field the keypad types into.
    var target = Target.amount
    private(set) var mode = AmountMode.margin
    var leverage: Int
    /// What was typed before the last switch between margin and size, and what the switch wrote.
    private var typed: Typed?
    var autoClose = AutoClose.none
    /// Set while the limit price follows the market and the side: the first digit replaces it (flows.md §5 C).
    private(set) var prefillSelected = false
    /// `You already have a SOL long. This opens a second position.`, when one is open.
    var secondPosition: String?

    init(market: Market, direction: Direction, available: Decimal, lastLeverage: Int?) {
        self.market = market
        self.direction = direction
        self.available = available
        leverage = OrderTicket.rememberedLeverage(
            last: lastLeverage, rules: market.rules, maximum: market.maxLeverage
        )
    }

    var kind: OrderKind {
        isLimit ? .limit(price: limitInput.value ?? 0) : .market
    }

    var referencePrice: Decimal {
        if isLimit, let price = limitInput.value, price > 0 { return price }
        return market.price
    }

    var ticket: OrderTicket {
        OrderTicket(
            market: market, direction: direction, kind: kind, amount: input.value, amountMode: mode,
            leverage: leverage, autoClose: autoClose
        )
    }

    var state: TicketState {
        TicketValidator.evaluate(ticket, available: available, rules: market.rules)
    }

    /// Margin and size for what is typed, zero while nothing is.
    var figures: (margin: Decimal, size: Decimal) {
        guard let value = input.value, value > 0 else { return (0, 0) }
        return ticket.marginAndSize(for: value)
    }

    var reading: LeverageReading {
        let kind: OrderKind = isLimit && (limitInput.value ?? 0) > 0 ? kind : .market
        return LeverageReading(
            market: market, direction: direction, kind: kind, leverage: leverage,
            margin: figures.margin > 0 ? figures.margin : nil, rules: market.rules
        )
    }

    /// The line under the amount: the prompt until an amount exists, then the liquidation line.
    var line: String {
        // Before an amount: what is available (web reference, flows.md §4 T1).
        if case .empty = state { return NumberFormat.dollars(available) + " available" }
        return reading.ticketLine
    }

    /// One note at a time, the most pressing first (flows.md §8).
    var note: (text: String, isDanger: Bool)? {
        if let duplicate { return (duplicate.text, false) }
        let issues = state.issues
        if issues.contains(.limitPriceMissing) { return ("Enter a limit price.", false) }
        if let issue = issues.first(where: \.needsFunds) {
            return (TicketCopy.message(for: issue), false)
        }
        if let issue = issues.first(where: { if case .belowMinimum = $0 { true } else { false } }) {
            return (TicketCopy.message(for: issue), false)
        }
        if let message = autoCloseMessage { return (message + " Edit Auto close.", false) }
        if let preview = state.preview, let notice = TicketCopy.riskNotice(preview) {
            return (notice, preview.assessment.state == .danger)
        }
        return sideNotice.map { ($0, false) }
    }

    var basis: AutoCloseBasis {
        AutoCloseBasis(
            direction: direction,
            referencePrice: referencePrice,
            leverage: leverage,
            liquidationPrice: reading.liquidationPrice,
            size: figures.size > 0 ? figures.size : nil,
            isLimit: isLimit
        )
    }

    private var autoCloseMessage: String? {
        let basis = basis
        return AutoCloseForm.issues(autoClose, basis).lazy.compactMap { AutoCloseForm.notice(for: $0, basis) }.first
    }

    /// The margin, or the margin with its fee, is above available: Review becomes Add funds.
    var needsFunds: Bool { state.issues.contains(where: \.needsFunds) }

    var canReview: Bool {
        if duplicate?.isBlocked == true { return false }
        if case .valid = state { return true }
        return false
    }

    /// Switching side keeps the amount, leverage and order type and recomputes; Auto close is cleared with a
    /// notice, because its prices sit on the wrong side for the other direction (flows.md §5 B, v2.5).
    func switchSide(_ side: Direction) {
        guard side != direction else { return }
        let switched = TicketSide.switched(ticket, to: side)
        direction = side
        autoClose = switched.ticket.autoClose
        sideNotice = switched.notice
        if prefillSelected { startLimit() }
    }

    /// A new mark. A limit price nobody has touched keeps its distance from it.
    func follow(_ market: Market) {
        self.market = market
        if isLimit, prefillSelected, !isReviewing { startLimit() }
    }

    private func startLimit() {
        let start = LimitPrice.starting(direction: direction, market: market.price)
        limitInput.clear()
        limitInput.paste(NumberFormat.fixedPlain(start, scale: NumberFormat.priceScale(for: start)))
        prefillSelected = true
    }

    /// The market is already past the typed limit: said under the field, before any amount.
    private var limitPassed: String? {
        guard isLimit, let price = limitInput.value, price > 0,
            LimitPrice.isPassed(direction: direction, limit: price, market: market.price)
        else { return nil }
        return LimitPrice.passedText(asset: market.baseAsset, direction: direction, limit: price)
    }

    /// Why the order cannot go now, for Review and its answer.
    var problem: String? {
        if let limitPassed { return limitPassed }
        guard let issue = state.issues.first else { return nil }
        return autoCloseMessage ?? TicketCopy.message(for: issue)
    }

    /// `Opens if SOL reaches $180.00` under the limit price.
    var limitCaption: String {
        guard let price = limitInput.value, price > 0 else { return "Enter the price this order opens at." }
        if let limitPassed { return limitPassed }
        return "Opens if \(market.baseAsset) reaches \(NumberFormat.price(price))"
    }

    func press(_ key: AmountInput.Key) {
        switch target {
        case .amount: input.press(key)
        case .limitPrice:
            if prefillSelected, key != .delete { limitInput.clear() }
            prefillSelected = false
            limitInput.press(key)
        }
    }

    /// Market or Limit. Limit opens 0.5% from the market, on the side it waits on.
    func choose(limit: Bool) {
        isLimit = limit
        if limit, limitInput.isEmpty || prefillSelected { startLimit() }
        target = limit ? .limitPrice : .amount
    }

    /// The Size row's switch: the other figure becomes what is typed, so the order does not change. Back again with
    /// nothing touched, it is the figure that was typed, not its rounding.
    func switchMode() {
        let other = mode == .margin ? AmountMode.size : .margin
        target = .amount
        if let typed, typed.mode == other, typed.written == input, typed.leverage == leverage {
            input = typed.input
            mode = other
            self.typed = nil
            return
        }
        var next = input
        next.clear()
        let carried = mode == .margin ? figures.size : figures.margin
        if carried > 0 {
            let text = NumberFormat.fixedPlain(carried.rounded(scale: 2), scale: 2)
            // A figure too long for the field is not carried over, and neither is the switch.
            guard next.paste(text.hasSuffix(".00") ? String(text.dropLast(3)) : text) else { return }
        }
        typed = Typed(mode: mode, input: input, written: next, leverage: leverage)
        input = next
        mode = other
    }
}
