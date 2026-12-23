import Foundation

/// The Auto close sheet: each side takes a price, typed or set by a line, or a return on margin, by a chip, and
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
    /// An open position's margin now. Returns use it (S ÷ M), so a topped up position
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

    /// What stands under a price: `+35.00%` and `+$52.50 before fees`, the second once the size is known. They are
    /// apart so a line breaks between them and never after a sign.
    public static func figures(at price: Decimal, return target: Decimal, _ basis: AutoCloseBasis) -> [String] {
        [NumberFormat.signedPercent(target)] + (signedResult(at: price, basis).map { ["\($0) before fees"] } ?? [])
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

    /// What to do about an Auto close issue: `Set it above $150.55, where it is liquidated.` A limit ticket is checked
    /// against its limit price, so the line names that price instead of the current one.
    ///
    /// - Parameter isNamed: away from its own field "it" points at nothing, so the line names the take profit or the
    ///   stop loss.
    public static func message(for issue: TicketIssue, _ basis: AutoCloseBasis, isNamed: Bool = false) -> String? {
        let long = basis.direction == .long
        let reference = "the \(basis.isLimit ? "limit" : "current") price, \(NumberFormat.price(basis.referencePrice))."
        switch issue {
        case .stopLossBeyondLiquidation(let liquidation):
            let price = NumberFormat.liquidationPrice(liquidation, direction: basis.direction)
            return "Set \(isNamed ? "the stop loss" : "it") \(long ? "above" : "below") \(price), "
                + "where \(isNamed ? "the position" : "it") is liquidated."
        case .stopLossWrongSide:
            return "Set \(isNamed ? "the stop loss" : "it") \(long ? "below" : "above") " + reference
        case .takeProfitWrongSide:
            return "Set \(isNamed ? "the take profit" : "it") \(long ? "above" : "below") " + reference
        default: return nil
        }
    }
}

extension TicketCopy {
    /// An auto close that may not be sent, said away from its own field:
    /// `Set the take profit above the current price, $57.20. Edit Auto close.`
    public static func autoCloseNotice(_ issue: TicketIssue, _ basis: AutoCloseBasis) -> String? {
        AutoCloseForm.message(for: issue, basis, isNamed: true).map { $0 + " Edit Auto close." }
    }

    /// The notice under the line: `Caution · under 5%`, or `Opens in Danger. A 1.2% drop liquidates it.`
    public static func riskNotice(_ preview: OrderPreview) -> String? {
        guard preview.assessment.state == .danger else { return preview.assessment.rowLabel }
        let move = preview.direction == .long ? "drop" : "rise"
        let distance = NumberFormat.distancePercent(
            preview.distanceToLiquidation, liquidation: preview.liquidationPrice)
        return "Opens in Danger. A \(distance) \(move) liquidates it."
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

    /// `You can lose the full $70, quickly.`, the amount as the headline shows it.
    public static func riskLine(_ preview: OrderPreview) -> String {
        "You can lose the full \(NumberFormat.wholeOrCents(preview.margin)), quickly."
    }

    /// `ETH moved to $1,480.00. Liquidation now at $1,359.19.`
    public static func priceMoved(_ current: OrderPreview, ticker: String) -> String {
        let moved = "\(ticker) moved to \(NumberFormat.price(current.entryPrice))."
        guard current.liquidationPrice > 0 else { return moved }
        let liquidation = NumberFormat.liquidationPrice(current.liquidationPrice, direction: current.direction)
        return moved + " Liquidation now at \(liquidation)."
    }

    /// The result title: `Long SOL opened`, `SOL limit long placed`, `Long SOL opened after a delay`.
    public static func resultTitle(_ outcome: OrderOutcome) -> String {
        if outcome.isLimit { return "\(base(outcome.preview)) limit \(outcome.preview.direction.rawValue) placed" }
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
