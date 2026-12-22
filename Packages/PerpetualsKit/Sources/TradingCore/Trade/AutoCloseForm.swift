import Foundation

/// The Auto close sheet (T3, flows.md §6 and §8): each side takes a price or a return on margin, and
/// the two stay linked. Returns are fractions (+50% is 0.5); the stop loss return is negative.
public struct AutoCloseBasis: Hashable, Sendable {
    public let direction: Direction
    /// Mark for a market ticket, limit price for a limit ticket.
    public let referencePrice: Decimal
    public let leverage: Int
    public let liquidationPrice: Decimal
    /// Unknown until an amount is typed; the dollar results wait for it.
    public let size: Decimal?
    public let isLimit: Bool
    /// An open position's entry: returns and results are measured from it, while the rules check the mark.
    /// A ticket leaves it out, since its entry is the reference price.
    public let entryPrice: Decimal?
    /// An open position's margin now. Returns use it (S ÷ M, flows.md §7 v2.4), so a topped up position
    /// reads its return on the margin it has, not on the margin it opened with.
    public let margin: Decimal?

    public init(
        direction: Direction,
        referencePrice: Decimal,
        leverage: Int,
        liquidationPrice: Decimal,
        size: Decimal?,
        isLimit: Bool = false,
        entryPrice: Decimal? = nil,
        margin: Decimal? = nil
    ) {
        self.direction = direction
        self.referencePrice = referencePrice
        self.leverage = leverage
        self.liquidationPrice = liquidationPrice
        self.size = size
        self.isLimit = isLimit
        self.entryPrice = entryPrice
        self.margin = margin
    }

    /// Where returns are measured from: the entry for an open position, the reference price for a ticket.
    var returnBase: Decimal { entryPrice ?? referencePrice }

    /// S ÷ M with the margin now; at open it equals the leverage.
    var returnLeverage: Decimal {
        if let margin, let size, margin > 0, size > 0 { return size / margin }
        return Decimal(leverage)
    }
}

public enum AutoCloseForm {
    public static let takeProfitChips: [Decimal] = [.exact("0.1"), .exact("0.25"), .exact("0.5"), 1]
    public static let stopLossChips: [Decimal] = [.exact("-0.1"), .exact("-0.25"), .exact("-0.5")]

    /// The price for a return, at the decimals the price shows: +50% at 5X on $187.01 is $205.71.
    /// Long `P × (1 + r × M/S)`, short `P × (1 − r × M/S)`, with P the entry of an open position.
    public static func price(forReturn target: Decimal, _ basis: AutoCloseBasis) -> Decimal {
        let exact = exactPrice(forReturn: target, basis)
        return exact.rounded(scale: NumberFormat.priceScale(for: exact))
    }

    /// The return at a price: PnL at that price ÷ the margin now.
    public static func returnOnMargin(atPrice price: Decimal, _ basis: AutoCloseBasis) -> Decimal {
        guard basis.returnBase > 0 else { return 0 }
        let move = price / basis.returnBase - 1
        return (basis.direction == .long ? move : -move) * basis.returnLeverage
    }

    /// `Gain $35.00 before fees` or `Lose $17.50 before fees` at a price, once the size is known.
    public static func result(at price: Decimal, _ basis: AutoCloseBasis) -> String? {
        guard let pnl = resultValue(at: price, basis) else { return nil }
        return (pnl < 0 ? "Lose " : "Gain ") + NumberFormat.dollars(abs(pnl)) + " before fees"
    }

    /// The same estimate where there is little room: `+$35.00` or `−$17.50`.
    public static func signedResult(at price: Decimal, _ basis: AutoCloseBasis) -> String? {
        resultValue(at: price, basis).map { NumberFormat.signedDollars($0) }
    }

    /// The PnL before fees at a price, measured from the return base; `nil` until the size is known.
    public static func resultValue(at price: Decimal, _ basis: AutoCloseBasis) -> Decimal? {
        guard let size = basis.size, size > 0 else { return nil }
        return TradingMath.unrealisedPnL(
            direction: basis.direction, size: size, entryPrice: basis.returnBase, markPrice: price
        )
    }

    /// The exact price for a return, before rounding to the price's decimals.
    public static func exactPrice(forReturn target: Decimal, _ basis: AutoCloseBasis) -> Decimal {
        let move = target / basis.returnLeverage
        return basis.returnBase * (basis.direction == .long ? 1 + move : 1 - move)
    }

    /// The issues of a take profit and stop loss against the reference and liquidation prices.
    public static func issues(_ autoClose: AutoClose, _ basis: AutoCloseBasis) -> [TicketIssue] {
        TicketValidator.autoCloseIssues(
            AutoCloseCheck(
                direction: basis.direction,
                referencePrice: basis.referencePrice,
                liquidationPrice: basis.liquidationPrice,
                autoClose: autoClose
            )
        )
    }

    /// The message for an Auto close issue (flows.md §8). `at` is the typed price. A limit ticket is
    /// checked against its limit price, so the message names that price instead of the current one.
    public static func message(for issue: TicketIssue, _ basis: AutoCloseBasis, at price: Decimal) -> String? {
        let long = basis.direction == .long
        let side = long ? "long" : "short"
        let reference =
            (basis.isLimit ? "the limit price, " : "the current price, ") + NumberFormat.price(basis.referencePrice)
        switch issue {
        case .stopLossBeyondLiquidation(let liquidation):
            let liq = NumberFormat.liquidationPrice(liquidation, direction: basis.direction)
            let side = long ? "above" : "below"
            return "This position is liquidated at \(liq), before this stop loss. Set it \(side) \(liq)."
        case .stopLossWrongSide:
            return "A stop loss on a \(side) must be \(long ? "below" : "above") \(reference). "
                + "At \(NumberFormat.price(price)) it would close at once."
        case .takeProfitWrongSide:
            return "A take profit on a \(side) must be \(long ? "above" : "below") \(reference)."
        default:
            return nil
        }
    }
}

extension TicketCopy {
    /// The notice under the line at Caution and Danger: `At 25X, a 3.5% drop closes this position.`
    public static func riskNotice(_ preview: OrderPreview) -> String? {
        guard preview.assessment.state != .safe else { return nil }
        let move = preview.direction == .long ? "drop" : "rise"
        let distance = NumberFormat.riskPercent(preview.distanceToLiquidation)
        let base = "At \(preview.leverage)X, a \(distance) \(move) liquidates this position."
        return preview.assessment.state == .danger ? base + " It opens in Danger." : base
    }

    /// The Review button: `Open long · $70`, or `Place limit long · $70`.
    public static func reviewButton(_ preview: OrderPreview) -> String {
        let side = preview.direction == .long ? "long" : "short"
        let margin = NumberFormat.wholeOrCents(preview.margin)
        if case .limit = preview.kind { return "Place limit \(side) \u{00B7} \(margin)" }
        return "Open \(side) \u{00B7} \(margin)"
    }

    /// The Review button of an order in Danger, and the question a tap turns it into.
    public static func holdButton(_ preview: OrderPreview, again: Bool) -> String {
        again ? "Hold to try again" : "Hold to " + lowercased(reviewButton(preview))
    }

    public static func confirmButton(_ preview: OrderPreview) -> String {
        "Confirm: " + lowercased(reviewButton(preview))
    }

    public static let holdHint = "Hold until it fills"
    public static let keepHolding = "Keep holding"

    private static func lowercased(_ text: String) -> String { text.prefix(1).lowercased() + text.dropFirst() }

    /// The Review risk line.
    public static func riskLine(_ preview: OrderPreview) -> String {
        "You can lose your full \(NumberFormat.dollars(preview.margin)) margin on this position, quickly. "
            + "Prices and funding change all the time."
    }

    /// The result title: `Long SOL opened`, `Limit long placed`, `Long SOL opened after a delay`.
    public static func resultTitle(_ outcome: OrderOutcome) -> String {
        if outcome.isLimit { return "Limit \(sideWord(outcome.preview).lowercased()) placed" }
        return switch outcome {
        case .positionOpened(let preview), .limitOrderPlaced(let preview):
            "\(sideWord(preview)) \(base(preview)) opened"
        case .openedAfterDelay(let preview):
            "\(sideWord(preview)) \(base(preview)) opened after a delay"
        }
    }

    private static func sideWord(_ preview: OrderPreview) -> String {
        preview.direction == .long ? "Long" : "Short"
    }

    private static func base(_ preview: OrderPreview) -> String {
        preview.marketSymbol.replacingOccurrences(of: "-USD", with: "")
    }
}
