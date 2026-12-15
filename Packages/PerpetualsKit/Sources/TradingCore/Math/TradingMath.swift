import Foundation

/// The formulas behind every figure on screen. Isolated margin, linear contracts.
///
/// Ratios are fractions everywhere: 0.195 means 19.5 percent. Results are exact;
/// rounding belongs to formatting.
public enum TradingMath {
    /// Position size in dollars: margin times leverage.
    public static func size(margin: Decimal, leverage: Int) -> Decimal {
        margin * Decimal(leverage)
    }

    /// Quantity of the underlying asset: size divided by price.
    public static func quantity(size: Decimal, price: Decimal) -> Decimal {
        guard price > 0 else { return 0 }
        return size / price
    }

    /// Price at which the position is closed and its margin lost.
    ///
    /// Long: `entry × (1 − 1/leverage + mmr)`. Short: `entry × (1 + 1/leverage − mmr)`.
    /// Fees are left out of the liquidation price.
    public static func liquidationPrice(
        direction: Direction,
        entryPrice: Decimal,
        leverage: Int,
        maintenanceMarginRate: Decimal
    ) -> Decimal {
        let move = moveToLiquidation(leverage: leverage, maintenanceMarginRate: maintenanceMarginRate)
        switch direction {
        case .long: return entryPrice * (1 - move)
        case .short: return entryPrice * (1 + move)
        }
    }

    /// Adverse price move, as a fraction of the entry price, that liquidates a new position.
    /// At 25X with a 0.5 percent maintenance margin this is 3.5 percent.
    public static func moveToLiquidation(leverage: Int, maintenanceMarginRate: Decimal) -> Decimal {
        guard leverage > 0 else { return 0 }
        return 1 / Decimal(leverage) - maintenanceMarginRate
    }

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

    /// PnL divided by margin.
    public static func returnOnMargin(pnl: Decimal, margin: Decimal) -> Decimal {
        guard margin > 0 else { return 0 }
        return pnl / margin
    }

    /// Price at which a position reaches a given return on margin.
    /// A take profit of plus 50 percent is `0.5`; a stop loss of minus 25 percent is `-0.25`.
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

    /// Largest share of the margin that can be lost before liquidation: `1 − mmr × leverage`.
    public static func largestLossShare(leverage: Int, maintenanceMarginRate: Decimal) -> Decimal {
        1 - maintenanceMarginRate * Decimal(leverage)
    }

    /// Share of the loss allowance not yet used. 1 while the position is in profit, never below 0.
    public static func bufferLeft(
        pnl: Decimal,
        margin: Decimal,
        leverage: Int,
        maintenanceMarginRate: Decimal
    ) -> Decimal {
        guard pnl < 0 else { return 1 }
        let allowance = largestLossShare(leverage: leverage, maintenanceMarginRate: maintenanceMarginRate) * margin
        guard allowance > 0 else { return 0 }
        return max(0, 1 - (-pnl / allowance))
    }

    /// Gap between the mark price and the liquidation price, as a fraction of the mark price.
    ///
    /// Measured toward the side where the position is liquidated: below the mark for a long,
    /// above it for a short. Zero once the mark price reaches or crosses the liquidation price,
    /// so a liquidated position never reads as far from liquidation.
    public static func distanceToLiquidation(
        direction: Direction,
        markPrice: Decimal,
        liquidationPrice: Decimal
    ) -> Decimal {
        guard markPrice > 0 else { return 0 }
        let gap: Decimal
        switch direction {
        case .long: gap = markPrice - liquidationPrice
        case .short: gap = liquidationPrice - markPrice
        }
        return max(0, gap / markPrice)
    }

    /// Fee on a trade of the given size.
    public static func fee(size: Decimal, rate: Decimal) -> Decimal {
        size * rate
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

    /// Result of a closed trade after the opening and closing fees.
    ///
    /// Both fees are the taker rate on the position size (margin times leverage), as the
    /// specification states: "0.05% of size on open and on close".
    public static func realisedPnL(_ trade: ClosedTrade, feeRate: Decimal) -> Decimal {
        let openSize = size(margin: trade.margin, leverage: trade.leverage)
        let units = quantity(size: openSize, price: trade.entryPrice)
        let gross = unrealisedPnL(
            direction: trade.direction, quantity: units, entryPrice: trade.entryPrice, markPrice: trade.exitPrice
        )
        return gross - 2 * fee(size: openSize, rate: feeRate)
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
