import Foundation

/// The rules of each market, by symbol: every figure is worked out with the rules of its own market.
public typealias RulesByMarket = (_ symbol: String) -> TradingRules

/// The venue rules every calculation depends on.
///
/// Demo mode uses stated assumptions (`demo`). Live mode uses the venue's maintenance rule for each
/// market and its base taker fee (`live(margin:)`). Balances, orders and fills stay simulated in both.
public struct TradingRules: Hashable, Codable, Sendable {
    /// How the maintenance margin and the liquidation price are computed.
    public let liquidationModel: LiquidationModel
    /// Fee on the notional at each fill: the size on open, quantity times exit price on close.
    public let feeRate: Decimal
    /// Smallest margin, in dollars. Applies in size mode and to what remains after a partial close.
    public let minimumMargin: Decimal

    public init(liquidationModel: LiquidationModel, feeRate: Decimal, minimumMargin: Decimal) {
        self.liquidationModel = liquidationModel
        self.feeRate = feeRate
        self.minimumMargin = minimumMargin
    }

    /// Rules with a fixed maintenance margin on the entry notional.
    public init(maintenanceMarginRate: Decimal, feeRate: Decimal, minimumMargin: Decimal) {
        self.init(
            liquidationModel: .entryNotional(maintenanceMarginRate: maintenanceMarginRate),
            feeRate: feeRate,
            minimumMargin: minimumMargin
        )
    }

    /// Demo assumptions: 0.5 percent maintenance margin, 0.05 percent fee at each fill, $10 minimum margin.
    public static let demo = TradingRules(
        maintenanceMarginRate: .exact("0.005"),
        feeRate: .exact("0.0005"),
        minimumMargin: 10
    )

    /// The venue's base taker rate (tier 0): 0.045 percent at each simulated fill.
    public static let liveFeeRate = Decimal.exact("0.00045")

    /// Live mode for one market: the venue's maintenance rule and tiers, its base taker fee, $10 minimum margin.
    public static func live(margin: VenueMarginRule) -> TradingRules {
        TradingRules(liquidationModel: .venueIsolated(margin), feeRate: liveFeeRate, minimumMargin: 10)
    }

    /// The fixed rate in demo mode; the base tier's rate in live mode, where a large position can use another tier.
    public var maintenanceMarginRate: Decimal {
        switch liquidationModel {
        case .entryNotional(let rate): rate
        case .venueIsolated(let rule): rule.baseMaintenanceRate
        }
    }

    /// Price at which the position is closed and its margin lost. Fees are left out.
    public func liquidationPrice(direction: Direction, entryPrice: Decimal, margin: Decimal, size: Decimal) -> Decimal {
        switch liquidationModel {
        case .entryNotional(let rate):
            TradingMath.liquidationPrice(
                direction: direction,
                entryPrice: entryPrice,
                margin: margin,
                size: size,
                maintenanceMarginRate: rate
            )
        case .venueIsolated(let rule):
            rule.liquidation(direction: direction, entryPrice: entryPrice, margin: margin, size: size).price
        }
    }

    /// What the position can lose before liquidation, in dollars: the margin less the maintenance margin
    /// at the liquidation price. Demo `M − mmr × S`; live `M − (l × Q × Liq − D)`.
    public func largestLoss(direction: Direction, entryPrice: Decimal, margin: Decimal, size: Decimal) -> Decimal {
        switch liquidationModel {
        case .entryNotional(let rate):
            return TradingMath.largestLoss(margin: margin, size: size, maintenanceMarginRate: rate)
        case .venueIsolated(let rule):
            let liquidation = rule.liquidation(
                direction: direction, entryPrice: entryPrice, margin: margin, size: size
            )
            let value = TradingMath.quantity(size: size, price: entryPrice) * liquidation.price
            return margin - (liquidation.maintenanceRate * value - liquidation.deduction)
        }
    }

    /// Adverse move, as a fraction of the entry price, that liquidates a new position at `leverage`
    /// in the base tier. Demo `1/L − mmr` in both directions. Live, the smaller of the long move
    /// `(1/L − l) ÷ (1 − l)` and the short move `(1/L − l) ÷ (1 + l)`.
    public func moveToLiquidation(leverage: Int) -> Decimal {
        guard leverage > 0 else { return 0 }
        switch liquidationModel {
        case .entryNotional(let rate):
            return TradingMath.moveToLiquidation(leverage: leverage, maintenanceMarginRate: rate)
        case .venueIsolated(let rule):
            let rate = rule.baseMaintenanceRate
            return max(Decimal.settled((1 / Decimal(leverage) - rate) / (1 + rate)), 0)
        }
    }
}
