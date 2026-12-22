import Foundation
import Observation
import TradingCore

/// The order ticket (T1): market or limit, the typed margin or size, the leverage, Auto close,
/// and what they mean.
@MainActor
@Observable
final class TicketModel {
    enum Target: Hashable {
        case amount
        case limitPrice
    }

    /// The market at its latest price: the ticket and its Review follow the demo tick.
    private(set) var market: Market
    /// The rules of that market.
    private(set) var rules: TradingRules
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
    private(set) var target = Target.amount
    private(set) var mode = AmountMode.margin
    var leverage: Int
    var autoClose = AutoClose.none
    /// Set while the limit price still holds its starting price: the first digit replaces it (flows.md §5 C).
    private(set) var prefillSelected = false
    /// Typed by the person. Until then the limit price starts 0.5% from the market and follows it.
    private var isLimitEdited = false
    private var limitFollows = false
    /// `You already have a SOL long. This opens a second position.`, when one is open.
    var secondPosition: String?

    init(market: Market, rules: TradingRules, direction: Direction, available: Decimal, lastLeverage: Int?) {
        self.market = market
        self.rules = rules
        self.direction = direction
        self.available = available
        leverage = OrderTicket.rememberedLeverage(
            last: lastLeverage, rules: rules, maximum: market.maxLeverage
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
        TicketValidator.evaluate(ticket, available: available, rules: rules)
    }

    /// Margin and size for what is typed, zero while nothing is.
    var figures: (margin: Decimal, size: Decimal) {
        guard let value = input.value, value > 0 else { return (0, 0) }
        return ticket.marginAndSize(for: value)
    }

    var reading: LeverageReading { reading(at: leverage) }

    /// What a leverage would mean here, for the ruler's steps.
    func reading(at leverage: Int) -> LeverageReading {
        let kind: OrderKind = isLimit && (limitInput.value ?? 0) > 0 ? kind : .market
        return LeverageReading(
            market: market, direction: direction, kind: kind, leverage: leverage,
            margin: figures.margin > 0 ? figures.margin : nil, rules: rules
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
        if let issue = issues.first(where: \.isAboutTheLimitPrice) { return (TicketCopy.message(for: issue), false) }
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
        for issue in AutoCloseForm.issues(autoClose, basis) {
            let at: Decimal? =
                switch issue {
                case .takeProfitWrongSide: autoClose.takeProfit
                default: autoClose.stopLoss
                }
            if let at, let message = AutoCloseForm.message(for: issue, basis, at: at) { return message }
        }
        return nil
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
        if isLimit, !isLimitEdited { startLimit() }
    }

    /// `Opens if SOL reaches $180.00` under the limit price.
    var limitCaption: String {
        guard let price = limitInput.value, price > 0 else { return "Enter the price this order opens at." }
        return "Opens if \(market.baseAsset) reaches \(NumberFormat.price(price))"
    }

    func press(_ key: AmountInput.Key) {
        switch target {
        case .amount: input.press(key)
        case .limitPrice:
            if prefillSelected, key != .delete { limitInput.clear() }
            prefillSelected = false
            isLimitEdited = true
            limitInput.press(key)
        }
    }

    /// The field the keypad types into. A limit price left empty goes back to where it starts.
    func select(_ field: Target) {
        if field == .amount, isLimit, limitInput.isEmpty { startLimit() }
        target = field
    }

    /// The order goes to Review: its limit price stays as it was read.
    func stopFollowing() { limitFollows = false }

    /// Market or Limit. Limit opens with its starting price, selected.
    func choose(limit: Bool) {
        isLimit = limit
        if limit, limitInput.isEmpty || !isLimitEdited { startLimit() }
        target = limit ? .limitPrice : .amount
    }

    private func startLimit() {
        let price = OrderTicket.startingLimit(price: market.price, direction: direction)
        limitInput.clear()
        limitInput.paste(NumberFormat.fixedPlain(price, scale: NumberFormat.priceScale(for: price)))
        prefillSelected = true
        isLimitEdited = false
        limitFollows = true
    }

    /// The market at its latest price. A limit price nobody has edited follows it, at its distance.
    func update(_ market: Market, rules: TradingRules) {
        self.market = market
        self.rules = rules
        if isLimit, limitFollows, !isLimitEdited { startLimit() }
    }

    /// The Size row's switch: the other figure becomes what is typed, so the order does not change.
    func switchMode() {
        let carried = mode == .margin ? figures.size : figures.margin
        mode = mode == .margin ? .size : .margin
        input.clear()
        if carried > 0 {
            let text = NumberFormat.fixedPlain(carried.rounded(scale: 2), scale: 2)
            input.paste(text.hasSuffix(".00") ? String(text.dropLast(3)) : text)
        }
        target = .amount
    }
}
