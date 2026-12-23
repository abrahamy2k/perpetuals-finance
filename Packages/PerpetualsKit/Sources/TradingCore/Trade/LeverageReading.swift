import Foundation

/// What the ticket and the Leverage sheet show for a market, a side and a leverage.
///
/// The distance to liquidation and the liquidation price depend only on the entry price and the
/// leverage, so the reading exists before any amount is typed. The size needs the margin.
public struct LeverageReading: Hashable, Sendable {
    public let leverage: Int
    public let maximum: Int
    public let liquidationPrice: Decimal
    public let distance: Decimal
    public let assessment: RiskAssessment
    public let size: Decimal

    public init(
        market: Market,
        direction: Direction,
        kind: OrderKind = .market,
        leverage: Int,
        margin: Decimal?,
        rules: TradingRules,
        riskRule: RiskRule = .standard
    ) {
        let leverage = min(max(leverage, 1), max(market.maxLeverage, 1))
        // Any margin gives the same liquidation price and distance; one dollar stands in before an amount exists.
        let basis = margin.flatMap { $0 > 0 ? $0 : nil } ?? 1
        let ticket = OrderTicket(market: market, direction: direction, kind: kind, leverage: leverage)
        let preview = OrderPreview(ticket: ticket, amount: basis, rules: rules, riskRule: riskRule)
        self.leverage = leverage
        maximum = market.maxLeverage
        liquidationPrice = preview.liquidationPrice
        distance = preview.distanceToLiquidation
        assessment = preview.assessment
        size = TradingMath.size(margin: margin ?? 0, leverage: leverage)
        self.direction = direction
    }

    /// The reading of an order as it stands, whatever the market does meanwhile.
    public init(_ order: OrderPreview, maximum: Int) {
        leverage = order.leverage
        self.maximum = maximum
        liquidationPrice = order.liquidationPrice
        distance = order.distanceToLiquidation
        assessment = order.assessment
        size = order.size
        direction = order.direction
    }

    public let direction: Direction

    public var state: RiskState { assessment.state }

    /// `19.5%`, rounded toward danger.
    public var distanceText: String { NumberFormat.distancePercent(distance, liquidation: liquidationPrice) }

    /// `Liquidation at $150.55`; nothing for a long at 1X, which has no such price.
    public var liquidationText: String? {
        NumberFormat.liquidationLine(liquidationPrice, direction: direction)
    }

    /// The ticket's line, one phrase so it stays one line at every demo price:
    /// `19.5% to liquidation at $150.55`.
    public var ticketLine: String {
        let line = "\(distanceText) to liquidation"
        guard liquidationPrice > 0 else { return line }
        return line + " at " + NumberFormat.liquidationPrice(liquidationPrice, direction: direction)
    }

    /// `Safe`, `Caution` or `Danger`.
    public var stateWord: String {
        switch state {
        case .safe: "Safe"
        case .caution: "Caution"
        case .danger: "Danger"
        }
    }

    /// The reason line, Caution and Danger only.
    public var reasonText: String? {
        switch assessment.reason {
        case nil: nil
        case .distanceUnder5?: "Under 5% from liquidation."
        case .distanceUnder2?: "Under 2% from liquidation."
        case .bufferUnder50?: "It has lost more than half of what it can lose before liquidation."
        case .bufferUnder20?: "It has lost more than 80% of what it can lose before liquidation."
        }
    }

    /// `Size $350.00`.
    public var sizeText: String { "Size " + NumberFormat.dollars(size) }

    public var meter: MeterPosition { MeterPosition(gap: distance) }

    /// The slider's spoken value: `25X. Liquidation price $180.47, 3.5% below. Caution.`
    public var accessibilityValue: String {
        guard liquidationPrice > 0 else { return "\(leverage)X. No liquidation price." }
        let side = direction == .long ? "below" : "above"
        let price = NumberFormat.liquidationPrice(liquidationPrice, direction: direction)
        let word = state == .safe ? "" : " \(stateWord)."
        return "\(leverage)X. Liquidation price \(price), \(distanceText) \(side).\(word)"
    }

    /// The chips under the ruler: Min, then 2X, 5X and 10X when the market allows more, then Max.
    public static func chips(maximum: Int) -> [LeverageChip] {
        [LeverageChip(title: "Min", leverage: 1)]
            + [2, 5, 10].filter { $0 < maximum }.map { LeverageChip(title: "\($0)X", leverage: $0) }
            + [LeverageChip(title: "Max", leverage: maximum)]
    }
}

/// A shortcut under the leverage ruler.
public struct LeverageChip: Hashable, Sendable, Identifiable {
    public let title: String
    public let leverage: Int
    public var id: String { title }
}

/// The ticket's lines for a typed amount.
public enum TicketCopy {
    public static let enterAmount = "Enter an amount to see the liquidation price."

    /// The error line for the first issue.
    public static func message(for issue: TicketIssue) -> String {
        switch issue {
        case .aboveAvailable(let available):
            "You have \(NumberFormat.dollars(available)) available."
        case .aboveAvailableWithFee(let available, let needed):
            "You have \(NumberFormat.dollars(available)) available. "
                + "This order needs \(NumberFormat.dollars(needed)) with its fee."
        case .belowMinimum(let minimum):
            "The smallest margin is \(NumberFormat.dollars(minimum))."
        case .leverageOutOfRange(let maximum):
            "This market allows up to \(NumberFormat.leverage(maximum))."
        case .limitPriceMissing:
            "Enter a limit price."
        case .limitWrongSide(let price, let direction, let ticker):
            alreadyPast(price, direction, ticker)
                + " Set a \(direction == .long ? "lower" : "higher") price or use Market."
        case .takeProfitWrongSide(let reference):
            "A take profit must be beyond the current price, \(NumberFormat.price(reference))."
        case .stopLossWrongSide(let reference):
            "A stop loss must be on the losing side of the current price, \(NumberFormat.price(reference))."
        case .stopLossBeyondLiquidation(let liquidation):
            "This position is liquidated at \(NumberFormat.price(liquidation)), before this stop loss."
        }
    }

    /// The line of a reviewed order that may not be sent now. An auto close price is edited on the ticket.
    public static func reviewMessage(_ issue: TicketIssue, _ preview: OrderPreview) -> String {
        let reference: Decimal
        switch issue {
        case .takeProfitWrongSide(let current), .stopLossWrongSide(let current): reference = current
        case .stopLossBeyondLiquidation: reference = preview.entryPrice
        default: return message(for: issue)
        }
        let isLimit: Bool = if case .limit = preview.kind { true } else { false }
        let basis = AutoCloseBasis(
            direction: preview.direction, referencePrice: reference, leverage: preview.leverage,
            liquidationPrice: preview.liquidationPrice, size: preview.size, isLimit: isLimit)
        return autoCloseNotice(issue, basis) ?? message(for: issue)
    }

    /// `SOL is already below $190.00.`
    private static func alreadyPast(_ price: Decimal, _ direction: Direction, _ ticker: String) -> String {
        "\(ticker) is already \(direction == .long ? "below" : "above") \(NumberFormat.price(price))."
    }

    /// A limit that was refused when it was sent: `Not placed. Nothing was charged. SOL is already below $190.00.`
    public static func limitNotPlaced(_ issue: TicketIssue) -> String? {
        guard case .limitWrongSide(let price, let direction, let ticker) = issue else { return nil }
        return "Not placed. Nothing was charged. " + alreadyPast(price, direction, ticker)
    }

    /// `Long · $187.01` under the ticker in the ticket's toolbar.
    public static func subtitle(direction: Direction, price: Decimal) -> String {
        (direction == .long ? "Long" : "Short") + " \u{00B7} " + NumberFormat.price(price)
    }
}

/// Demo content of the trade entry points. Demo data, not real prices.
public enum TradeDemo {
    /// The market picker's Recent list.
    public static let recent = ["SOL", "ETH"]
    /// How many markets the picker's Top movers list shows.
    public static let moversCount = 4

    /// The picker's Top movers: the markets that moved most in 24 hours either way, largest absolute
    /// change first, ties in listing order, leaving out the recent ones and markets with no change. Web shares it.
    public static func topMovers(
        _ markets: [(ticker: String, change: Decimal?)], excluding recent: [String], count: Int = moversCount
    ) -> [String] {
        typealias Ranked = (index: Int, market: (ticker: String, size: Decimal))
        let ranked: [Ranked] = markets.enumerated().compactMap { item -> Ranked? in
            guard let change = item.element.change, !recent.contains(item.element.ticker) else { return nil }
            return (item.offset, (item.element.ticker, abs(change)))
        }
        let sorted = ranked.sorted { lhs, rhs in
            lhs.market.size != rhs.market.size ? lhs.market.size > rhs.market.size : lhs.index < rhs.index
        }
        return sorted.prefix(count).map(\.market.ticker)
    }
}

extension String {
    /// The last two words in one piece, so neither is left alone on a line of its own.
    public var keepingLastWordsTogether: String {
        guard let space = lastIndex(of: " ") else { return self }
        return replacingCharacters(in: space...space, with: "\u{00A0}")
    }
}
