import Foundation

/// An open position with isolated margin.
public struct Position: Identifiable, Hashable, Codable, Sendable {
    public let id: String
    public let marketSymbol: String
    public let direction: Direction
    public let leverage: Int
    public var margin: Decimal
    public let entryPrice: Decimal
    public var autoClose: AutoClose

    public init(
        id: String,
        marketSymbol: String,
        direction: Direction,
        leverage: Int,
        margin: Decimal,
        entryPrice: Decimal,
        autoClose: AutoClose = .none
    ) {
        self.id = id
        self.marketSymbol = marketSymbol
        self.direction = direction
        self.leverage = leverage
        self.margin = margin
        self.entryPrice = entryPrice
        self.autoClose = autoClose
    }

    public var size: Decimal {
        TradingMath.size(margin: margin, leverage: leverage)
    }

    public var quantity: Decimal {
        TradingMath.quantity(size: size, price: entryPrice)
    }

    /// Everything the interface shows about this position at a given mark price.
    public func snapshot(markPrice: Decimal, rules: TradingRules) -> PositionSnapshot {
        PositionSnapshot(position: self, markPrice: markPrice, rules: rules)
    }
}

/// A position valued at one mark price. Values are exact; rounding happens at display.
public struct PositionSnapshot: Hashable, Sendable {
    public let position: Position
    public let markPrice: Decimal
    public let liquidationPrice: Decimal
    public let unrealisedPnL: Decimal
    /// Unrealised PnL divided by margin, as a fraction.
    public let returnOnMargin: Decimal
    public let risk: RiskReading
    public let isLiquidated: Bool

    public init(position: Position, markPrice: Decimal, rules: TradingRules) {
        let liquidationPrice = TradingMath.liquidationPrice(
            direction: position.direction,
            entryPrice: position.entryPrice,
            leverage: position.leverage,
            maintenanceMarginRate: rules.maintenanceMarginRate
        )
        let pnl = TradingMath.unrealisedPnL(
            direction: position.direction,
            quantity: position.quantity,
            entryPrice: position.entryPrice,
            markPrice: markPrice
        )
        self.position = position
        self.markPrice = markPrice
        self.liquidationPrice = liquidationPrice
        self.unrealisedPnL = pnl
        self.returnOnMargin = TradingMath.returnOnMargin(pnl: pnl, margin: position.margin)
        self.risk = RiskReading(
            distanceToLiquidation: TradingMath.distanceToLiquidation(
                direction: position.direction,
                markPrice: markPrice,
                liquidationPrice: liquidationPrice
            ),
            bufferLeft: TradingMath.bufferLeft(
                pnl: pnl,
                margin: position.margin,
                leverage: position.leverage,
                maintenanceMarginRate: rules.maintenanceMarginRate
            )
        )
        switch position.direction {
        case .long: self.isLiquidated = markPrice <= liquidationPrice
        case .short: self.isLiquidated = markPrice >= liquidationPrice
        }
    }

    /// Estimated result of closing part or all of the position at the current mark price.
    ///
    /// - Parameter share: fraction of the position to close, from 0 to 1. Values outside are clamped.
    public func closeEstimate(share: Decimal, rules: TradingRules) -> CloseEstimate {
        let share = min(max(share, 0), 1)
        return CloseEstimate(
            share: share,
            pnl: unrealisedPnL * share,
            fee: TradingMath.fee(size: position.size * share, rate: rules.takerFeeRate)
        )
    }
}

/// What closing a share of a position is expected to return, before it is sent.
public struct CloseEstimate: Hashable, Sendable {
    public let share: Decimal
    /// Unrealised PnL on the closed share, before the closing fee.
    public let pnl: Decimal
    /// Taker fee on the closed share of the position size.
    public let fee: Decimal

    public init(share: Decimal, pnl: Decimal, fee: Decimal) {
        self.share = share
        self.pnl = pnl
        self.fee = fee
    }

    /// Result after the closing fee.
    public var net: Decimal {
        pnl - fee
    }
}
