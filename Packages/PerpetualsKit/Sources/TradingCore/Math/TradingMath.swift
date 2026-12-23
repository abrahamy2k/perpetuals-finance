import Foundation

/// The formulas behind every figure on screen. Isolated margin, linear contracts,
/// maintenance margin on the entry notional.
///
/// Ratios are fractions everywhere: 0.195 means 19.5 percent. Results are exact;
/// rounding belongs to formatting.
public enum TradingMath {
    /// Position size in dollars: `S = M × L`.
    public static func size(margin: Decimal, leverage: Int) -> Decimal {
        margin * Decimal(leverage)
    }

    /// Margin when the size was typed last: `M = S ÷ L`, rounded up to the cent, since a balance moves in cents.
    public static func marginForSize(_ size: Decimal, leverage: Int) -> Decimal {
        guard leverage > 0 else { return 0 }
        return (size / Decimal(leverage)).rounded(scale: 2, toward: .up)
    }

    /// Quantity of the underlying asset: `Q = S ÷ P`.
    public static func quantity(size: Decimal, price: Decimal) -> Decimal {
        guard price > 0 else { return 0 }
        return size / price
    }

    /// Price at which the position is closed and its margin lost. Fees are left out.
    ///
    /// Long: `P × (1 − M/S + mmr)`. Short: `P × (1 + M/S − mmr)`. Margin and size are separate
    /// inputs because adding margin moves the liquidation price and leaves the size.
    public static func liquidationPrice(
        direction: Direction,
        entryPrice: Decimal,
        margin: Decimal,
        size: Decimal,
        maintenanceMarginRate: Decimal
    ) -> Decimal {
        guard size > 0 else { return 0 }
        let move = margin / size - maintenanceMarginRate
        switch direction {
        case .long: return (entryPrice * (1 - move)).settled
        case .short: return (entryPrice * (1 + move)).settled
        }
    }

    /// Adverse price move, as a fraction of the entry price, that liquidates a new position:
    /// `1/L − mmr`. At 25X with a 0.5 percent maintenance margin this is 3.5 percent.
    public static func moveToLiquidation(leverage: Int, maintenanceMarginRate: Decimal) -> Decimal {
        guard leverage > 0 else { return 0 }
        return (1 / Decimal(leverage) - maintenanceMarginRate).settled
    }

    /// Unrealised PnL from a quantity: long `Q × (K − P)`, short `Q × (P − K)`.
    public static func unrealisedPnL(
        direction: Direction,
        quantity: Decimal,
        entryPrice: Decimal,
        markPrice: Decimal
    ) -> Decimal {
        switch direction {
        case .long: quantity * (markPrice - entryPrice)
        case .short: quantity * (entryPrice - markPrice)
        }
    }

    /// Unrealised PnL from the size: long `S × (K − P) ÷ P`, short `S × (P − K) ÷ P`.
    ///
    /// Equal to `Q × (K − P)`, but multiplying before dividing keeps exact results exact:
    /// SOL from $182.40 to $153.90 loses exactly $54.6875, a return of exactly −78.125%.
    public static func unrealisedPnL(
        direction: Direction,
        size: Decimal,
        entryPrice: Decimal,
        markPrice: Decimal
    ) -> Decimal {
        guard entryPrice > 0 else { return 0 }
        switch direction {
        case .long: return size * (markPrice - entryPrice) / entryPrice
        case .short: return size * (entryPrice - markPrice) / entryPrice
        }
    }

    /// PnL divided by margin.
    public static func returnOnMargin(pnl: Decimal, margin: Decimal) -> Decimal {
        guard margin > 0 else { return 0 }
        return pnl / margin
    }

    /// Price at which a position reaches a given return on margin: long `P × (1 + r/L)`,
    /// short `P × (1 − r/L)`. A take profit of plus 50 percent is `0.5`; a stop loss of minus 25 percent is `-0.25`.
    public static func price(
        forReturnOnMargin target: Decimal,
        direction: Direction,
        entryPrice: Decimal,
        leverage: Int
    ) -> Decimal {
        guard leverage > 0 else { return entryPrice }
        let move = target / Decimal(leverage)
        switch direction {
        case .long: return entryPrice * (1 + move)
        case .short: return entryPrice * (1 - move)
        }
    }

    /// Return on margin a position has when the price reaches `price`. Inverse of `price(forReturnOnMargin:)`.
    public static func returnOnMargin(
        atPrice price: Decimal,
        direction: Direction,
        entryPrice: Decimal,
        leverage: Int
    ) -> Decimal {
        guard entryPrice > 0 else { return 0 }
        let move = price / entryPrice - 1
        switch direction {
        case .long: return move * Decimal(leverage)
        case .short: return -move * Decimal(leverage)
        }
    }

    /// Largest loss before liquidation, in dollars: `M − mmr × S`.
    public static func largestLoss(margin: Decimal, size: Decimal, maintenanceMarginRate: Decimal) -> Decimal {
        margin - maintenanceMarginRate * size
    }

    /// True while the mark is at or beyond the entry on the profitable side.
    public static func isInProfit(direction: Direction, entryPrice: Decimal, markPrice: Decimal) -> Bool {
        switch direction {
        case .long: markPrice >= entryPrice
        case .short: markPrice <= entryPrice
        }
    }

    /// True once the mark reaches or crosses the liquidation price.
    public static func isLiquidated(direction: Direction, markPrice: Decimal, liquidationPrice: Decimal) -> Bool {
        switch direction {
        case .long: markPrice <= liquidationPrice
        case .short: markPrice >= liquidationPrice
        }
    }

    /// Gap between the mark price and the liquidation price, as a fraction of the mark: `|K − Liq| ÷ K`.
    ///
    /// Zero once the mark reaches or crosses the liquidation price, so a liquidated
    /// position never reads as far from liquidation.
    public static func distanceToLiquidation(
        direction: Direction,
        markPrice: Decimal,
        liquidationPrice: Decimal
    ) -> Decimal {
        guard markPrice > 0,
            !isLiquidated(direction: direction, markPrice: markPrice, liquidationPrice: liquidationPrice)
        else { return 0 }
        return (abs(markPrice - liquidationPrice) / markPrice).settled
    }

    /// Share of the loss allowance not yet used: `|K − Liq| ÷ |P − Liq|`.
    /// 1 while the position is in profit, 0 at or beyond the liquidation price.
    public static func bufferLeft(
        direction: Direction,
        entryPrice: Decimal,
        markPrice: Decimal,
        liquidationPrice: Decimal
    ) -> Decimal {
        if isInProfit(direction: direction, entryPrice: entryPrice, markPrice: markPrice) { return 1 }
        let allowance = abs(entryPrice - liquidationPrice)
        guard allowance > 0,
            !isLiquidated(direction: direction, markPrice: markPrice, liquidationPrice: liquidationPrice)
        else { return 0 }
        return min(1, (abs(markPrice - liquidationPrice) / allowance).settled)
    }

    /// Fee on a fill: `f × notional`. The notional is the size on open, quantity times exit price on close.
    public static func fee(notional: Decimal, rate: Decimal) -> Decimal {
        notional * rate
    }

    /// Funding for one hour, seen from the position: negative when the position pays.
    /// Longs pay when the rate is positive, shorts pay when it is negative.
    public static func fundingPerHour(direction: Direction, size: Decimal, ratePerHour: Decimal) -> Decimal {
        let amount = size * ratePerHour
        switch direction {
        case .long: return -amount
        case .short: return amount
        }
    }

    /// A closed trade's legs in cents (flows.md §7 v2.6): the gross result, the open fee and the close fee, each
    /// rounded on its own, as each moved available. The result after fees is their sum: XRP +$34.27, TRX −$5.65.
    public static func cashLegs(_ trade: ClosedTrade, feeRate: Decimal) -> CashLegs {
        let openSize = size(margin: trade.margin, leverage: trade.leverage)
        let units = quantity(size: openSize, price: trade.entryPrice)
        let gross = unrealisedPnL(
            direction: trade.direction, quantity: units, entryPrice: trade.entryPrice, markPrice: trade.exitPrice)
        return CashLegs(
            gross: gross.cents, openFee: fee(notional: openSize, rate: feeRate).cents,
            closeFee: fee(notional: units * trade.exitPrice, rate: feeRate).cents
        )
    }

    /// The result after both fees, from the legs in cents.
    public static func realisedResult(_ trade: ClosedTrade, feeRate: Decimal) -> Decimal {
        let legs = cashLegs(trade, feeRate: feeRate)
        return legs.gross - legs.openFee - legs.closeFee
    }

    /// Result of a closed trade after both fees, exact: `f × S` on open, `f × Q × exit` on close.
    public static func realisedPnL(_ trade: ClosedTrade, feeRate: Decimal) -> Decimal {
        let openSize = size(margin: trade.margin, leverage: trade.leverage)
        let units = quantity(size: openSize, price: trade.entryPrice)
        let gross = unrealisedPnL(
            direction: trade.direction, quantity: units, entryPrice: trade.entryPrice, markPrice: trade.exitPrice
        )
        return gross - fee(notional: openSize, rate: feeRate) - fee(notional: units * trade.exitPrice, rate: feeRate)
    }

    /// Leverage once margin has been added: `S ÷ M'`.
    public static func effectiveLeverage(size: Decimal, margin: Decimal) -> Decimal {
        guard margin > 0 else { return 0 }
        return size / margin
    }

    /// Relative move between the price a review opened with and the current one: `|K − R| ÷ R`.
    public static func priceMove(from reviewedPrice: Decimal, to currentPrice: Decimal) -> Decimal {
        guard reviewedPrice > 0 else { return 0 }
        return (abs(currentPrice - reviewedPrice) / reviewedPrice).settled
    }

    /// Worst fill an order accepts, from the accepted price: above it for a long, below it for a short.
    public static func slippageLimit(direction: Direction, acceptedPrice: Decimal, tolerance: Decimal) -> Decimal {
        switch direction {
        case .long: return acceptedPrice * (1 + tolerance)
        case .short: return acceptedPrice * (1 - tolerance)
        }
    }
}

/// A position from open to close, as the input to its realised result.
public struct ClosedTrade: Hashable, Sendable {
    public let direction: Direction
    public let margin: Decimal
    public let leverage: Int
    public let entryPrice: Decimal
    public let exitPrice: Decimal

    public init(direction: Direction, margin: Decimal, leverage: Int, entryPrice: Decimal, exitPrice: Decimal) {
        self.direction = direction
        self.margin = margin
        self.leverage = leverage
        self.entryPrice = entryPrice
        self.exitPrice = exitPrice
    }
}

/// A closed trade's legs in cents: the gross result, the open fee and the close fee.
public struct CashLegs: Hashable, Sendable {
    public let gross: Decimal
    public let openFee: Decimal
    public let closeFee: Decimal
}
