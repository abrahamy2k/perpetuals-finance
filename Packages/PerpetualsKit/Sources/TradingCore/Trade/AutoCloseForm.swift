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

    public init(
        direction: Direction,
        referencePrice: Decimal,
        leverage: Int,
        liquidationPrice: Decimal,
        size: Decimal?,
        isLimit: Bool = false
    ) {
        self.direction = direction
        self.referencePrice = referencePrice
        self.leverage = leverage
        self.liquidationPrice = liquidationPrice
        self.size = size
        self.isLimit = isLimit
    }
}

public enum AutoCloseForm {
    public static let takeProfitChips: [Decimal] = [.exact("0.1"), .exact("0.25"), .exact("0.5"), 1]
    public static let stopLossChips: [Decimal] = [.exact("-0.1"), .exact("-0.25"), .exact("-0.5")]

    /// The price for a return, at the decimals the price shows: +50% at 5X on $187.01 is $205.71.
    public static func price(forReturn target: Decimal, _ basis: AutoCloseBasis) -> Decimal {
        let exact = TradingMath.price(
            forReturnOnMargin: target, direction: basis.direction, entryPrice: basis.referencePrice,
            leverage: basis.leverage
        )
        return exact.rounded(scale: NumberFormat.priceScale(for: exact))
    }

    public static func returnOnMargin(atPrice price: Decimal, _ basis: AutoCloseBasis) -> Decimal {
        TradingMath.returnOnMargin(
            atPrice: price, direction: basis.direction, entryPrice: basis.referencePrice, leverage: basis.leverage
        )
    }

    /// `Gain $35.00 before fees` or `Lose $17.50 before fees` at a price, once the size is known.
    public static func result(at price: Decimal, _ basis: AutoCloseBasis) -> String? {
        guard let size = basis.size, size > 0 else { return nil }
        let pnl = TradingMath.unrealisedPnL(
            direction: basis.direction, size: size, entryPrice: basis.referencePrice, markPrice: price
        )
        return (pnl < 0 ? "Lose " : "Gain ") + NumberFormat.dollars(abs(pnl)) + " before fees"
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

    /// The Review risk line.
    public static func riskLine(_ preview: OrderPreview) -> String {
        "You can lose your full \(NumberFormat.dollars(preview.margin)) margin on this position, quickly. "
            + "Prices and funding change all the time."
    }

    /// The result title: `Long SOL opened`, `Limit long placed`, `Long SOL opened after a delay`.
    public static func resultTitle(_ outcome: OrderOutcome) -> String {
        switch outcome {
        case .positionOpened(let preview):
            "\(sideWord(preview)) \(base(preview)) opened"
        case .limitOrderPlaced(let preview):
            "Limit \(sideWord(preview).lowercased()) placed"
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
