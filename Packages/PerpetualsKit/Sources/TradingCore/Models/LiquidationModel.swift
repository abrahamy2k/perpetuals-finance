import Foundation

/// How the maintenance margin, and so the liquidation price, is computed.
public enum LiquidationModel: Hashable, Codable, Sendable {
    /// Demo mode: a fixed rate on the entry notional. Long `P × (1 − M/S + mmr)`, short `P × (1 + M/S − mmr)`.
    case entryNotional(maintenanceMarginRate: Decimal)
    /// Live mode: the venue's rule for isolated margin, charged on the notional at the liquidation price,
    /// with the market's margin tiers.
    case venueIsolated(VenueMarginRule)
}

/// One tier of a venue margin table: from `lowerBound` dollars of position value, at most `maxLeverage`.
public struct MarginTier: Hashable, Codable, Sendable {
    public let lowerBound: Decimal
    public let maxLeverage: Int

    public init(lowerBound: Decimal, maxLeverage: Int) {
        self.lowerBound = lowerBound
        self.maxLeverage = max(maxLeverage, 1)
    }

    /// Half the initial margin at the tier's maximum leverage: `1 ÷ (2 × maxLeverage)`.
    public var maintenanceRate: Decimal {
        1 / (2 * Decimal(maxLeverage))
    }
}

/// The venue's maintenance rule for one market.
///
/// Per tier, `maintenance = l × value − deduction`, where `value` is the position value at the
/// liquidation price and the deduction keeps the maintenance margin continuous across tiers:
/// `deduction(0) = 0`, `deduction(n) = deduction(n − 1) + lowerBound(n) × (l(n) − l(n − 1))`.
/// Solved for isolated margin, with `D` the deduction:
/// long `P × (1 − (M + D)/S) ÷ (1 − l)`, short `P × (1 + (M + D)/S) ÷ (1 + l)`.
public struct VenueMarginRule: Hashable, Codable, Sendable {
    /// The market's base maximum leverage.
    public let maxLeverage: Int
    /// Tiers in ascending order of lower bound. Always holds at least one tier.
    public let tiers: [MarginTier]

    /// - Parameter tiers: the market's margin table. Empty means one tier at `maxLeverage`.
    public init(maxLeverage: Int, tiers: [MarginTier] = []) {
        self.maxLeverage = max(maxLeverage, 1)
        let sorted = tiers.sorted { $0.lowerBound < $1.lowerBound }
        self.tiers = sorted.isEmpty ? [MarginTier(lowerBound: 0, maxLeverage: maxLeverage)] : sorted
    }

    /// Maintenance rate of the base tier.
    public var baseMaintenanceRate: Decimal {
        tiers[0].maintenanceRate
    }

    /// Deduction of each tier, in the order of `tiers`.
    public var deductions: [Decimal] {
        var result: [Decimal] = []
        for (index, tier) in tiers.enumerated() {
            guard index > 0 else {
                result.append(0)
                continue
            }
            let step = tier.lowerBound * (tier.maintenanceRate - tiers[index - 1].maintenanceRate)
            result.append(result[index - 1] + step)
        }
        return result
    }

    /// Index of the tier whose range holds a position value: the highest lower bound at or below it.
    public func tierIndex(atValue value: Decimal) -> Int {
        tiers.lastIndex { value >= $0.lowerBound } ?? 0
    }

    /// Maintenance margin at a position value, in dollars: `value × l − deduction` in the matching tier.
    public func maintenanceMargin(atValue value: Decimal) -> Decimal {
        let index = tierIndex(atValue: value)
        return value * tiers[index].maintenanceRate - deductions[index]
    }

    /// The venue's liquidation of an isolated position, with the tier that applies at that price.
    public func liquidation(
        direction: Direction,
        entryPrice: Decimal,
        margin: Decimal,
        size: Decimal
    ) -> VenueLiquidation {
        guard size > 0, entryPrice > 0 else {
            return VenueLiquidation(price: 0, tierIndex: 0, maintenanceRate: baseMaintenanceRate, deduction: 0)
        }
        let quantity = size / entryPrice
        let deductions = deductions
        var candidates: [VenueLiquidation] = []
        for (index, tier) in tiers.enumerated() {
            let rate = tier.maintenanceRate
            let deduction = deductions[index]
            let cushion = (margin + deduction) / size
            let price: Decimal
            switch direction {
            case .long: price = max(Decimal.settled(entryPrice * (1 - cushion) / (1 - rate)), 0)
            case .short: price = Decimal.settled(entryPrice * (1 + cushion) / (1 + rate))
            }
            let candidate = VenueLiquidation(
                price: price, tierIndex: index, maintenanceRate: rate, deduction: deduction
            )
            candidates.append(candidate)
            let value = quantity * price
            let isLast = index == tiers.count - 1
            if value >= tier.lowerBound, isLast || value < tiers[index + 1].lowerBound {
                return candidate
            }
        }
        // The maintenance margin is continuous, so one tier always matches; keep the base tier otherwise.
        return candidates[0]
    }
}

/// A liquidation price by the venue's rule, with what produced it.
public struct VenueLiquidation: Hashable, Sendable {
    public let price: Decimal
    /// Index in `VenueMarginRule.tiers` of the tier matching the position value at `price`.
    public let tierIndex: Int
    public let maintenanceRate: Decimal
    public let deduction: Decimal
}
