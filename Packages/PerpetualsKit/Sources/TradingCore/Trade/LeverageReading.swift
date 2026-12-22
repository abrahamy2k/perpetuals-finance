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

    public let direction: Direction

    public var state: RiskState { assessment.state }

    /// `19.5%`, rounded toward danger.
    public var distanceText: String { NumberFormat.riskPercent(distance) }

    /// `Liquidation at $150.55`.
    public var liquidationText: String {
        "Liquidation at " + NumberFormat.liquidationPrice(liquidationPrice, direction: direction)
    }

    /// The ticket's line, one phrase so it stays one line at every demo price (flows.md v2.3):
    /// `19.5% to liquidation at $150.55`.
    public var ticketLine: String {
        "\(distanceText) to liquidation at " + NumberFormat.liquidationPrice(liquidationPrice, direction: direction)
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
        let side = direction == .long ? "below" : "above"
        let price = NumberFormat.liquidationPrice(liquidationPrice, direction: direction)
        let word = state == .safe ? "" : " \(stateWord)."
        return "\(leverage)X. Liquidation price \(price), \(distanceText) \(side).\(word)"
    }

    /// The chips under the ruler: Min, 2X, 5X, 10X and Max, each clamped to the market.
    public static func chips(maximum: Int) -> [LeverageChip] {
        [
            LeverageChip(title: "Min", leverage: 1),
            LeverageChip(title: "2X", leverage: min(2, maximum)),
            LeverageChip(title: "5X", leverage: min(5, maximum)),
            LeverageChip(title: "10X", leverage: min(10, maximum)),
            LeverageChip(title: "Max", leverage: maximum),
        ]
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

    /// The error line for the first issue, as flows.md §8 words it.
    public static func message(for issue: TicketIssue) -> String {
        switch issue {
        case .aboveAvailable(let available):
            "You have \(NumberFormat.dollars(available)) available. Add funds or lower the amount."
        case .aboveAvailableWithFee(let available, let needed):
            "You have \(NumberFormat.dollars(available)) available. "
                + "This order needs \(NumberFormat.dollars(needed)) with its fee. Add funds or lower the amount."
        case .belowMinimum(let minimum):
            "The smallest margin is \(NumberFormat.dollars(minimum))."
        case .leverageOutOfRange(let maximum):
            "This market allows up to \(NumberFormat.leverage(maximum))."
        case .limitPriceMissing:
            "Enter a limit price."
        case .takeProfitWrongSide(let reference):
            "A take profit must be beyond the current price, \(NumberFormat.price(reference))."
        case .stopLossWrongSide(let reference):
            "A stop loss must be on the losing side of the current price, \(NumberFormat.price(reference))."
        case .stopLossBeyondLiquidation(let liquidation):
            "This position is liquidated at \(NumberFormat.price(liquidation)), before this stop loss."
        }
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

    /// The picker's Top movers (flows.md §2): the markets that moved most in 24 hours either way, largest absolute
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

    /// A deterministic price path for a market's chart: from the previous day price to the mark,
    /// with a small seeded walk between. The last point is always the mark.
    public static func chart(for market: Market, points: Int = 48) -> [Double] {
        guard points > 1 else { return [NSDecimalNumber(decimal: market.price).doubleValue] }
        let end = NSDecimalNumber(decimal: market.price).doubleValue
        let start = end / (1 + NSDecimalNumber(decimal: market.change24h).doubleValue)
        var generator = SeededGenerator(seed: UInt64(truncatingIfNeeded: market.symbol.hashValueStable))
        let noise = abs(end - start) * 0.12 + end * 0.0008
        return (0..<points).map { index in
            let t = Double(index) / Double(points - 1)
            let base = start + (end - start) * t
            guard index > 0, index < points - 1 else { return base }
            let random = Double(generator.next() % 10_000) / 10_000 - 0.5
            return base + random * noise
        }
    }
}

extension String {
    /// FNV-1a over the UTF-8 bytes: stable across launches and platforms, unlike `hashValue`.
    fileprivate var hashValueStable: UInt64 {
        utf8.reduce(0xcbf2_9ce4_8422_2325) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }
    }
}
