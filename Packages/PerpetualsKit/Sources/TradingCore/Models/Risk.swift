import Foundation

public enum RiskLevel: Int, CaseIterable, Comparable, Codable, Sendable {
    case safe
    case caution
    case danger

    public static func < (lhs: RiskLevel, rhs: RiskLevel) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

/// The two ways the product can read how close a position is to liquidation.
public struct RiskReading: Hashable, Sendable {
    /// Gap between the mark price and the liquidation price, as a fraction of the mark price.
    public let distanceToLiquidation: Decimal
    /// Share of the loss allowance not yet used, as a fraction. 1 while in profit.
    public let bufferLeft: Decimal

    public init(distanceToLiquidation: Decimal, bufferLeft: Decimal) {
        self.distanceToLiquidation = distanceToLiquidation
        self.bufferLeft = bufferLeft
    }
}

public enum RiskMeasure: String, CaseIterable, Codable, Sendable {
    case distanceToLiquidation
    case bufferLeft
}

/// Which reading decides the risk level, and where the levels change.
///
/// The measure and its thresholds are a product decision still open, so they are
/// injected rather than fixed. A reading above `cautionAtOrBelow` is safe, a reading
/// below `dangerBelow` is danger, and anything between, both ends included, is caution.
/// This follows the specification: "Safe above 50%, Caution 20 to 50%, Danger below 20%".
public struct RiskPolicy: Hashable, Codable, Sendable {
    public let measure: RiskMeasure
    public let cautionAtOrBelow: Decimal
    public let dangerBelow: Decimal

    public init(measure: RiskMeasure, cautionAtOrBelow: Decimal, dangerBelow: Decimal) {
        precondition(dangerBelow <= cautionAtOrBelow, "The danger threshold cannot sit above the caution threshold")
        self.measure = measure
        self.cautionAtOrBelow = cautionAtOrBelow
        self.dangerBelow = dangerBelow
    }

    /// Distance to liquidation: caution at 10 percent, danger under 3 percent.
    public static let distanceToLiquidation = RiskPolicy(
        measure: .distanceToLiquidation,
        cautionAtOrBelow: .exact("0.10"),
        dangerBelow: .exact("0.03")
    )

    /// Buffer left: caution at 50 percent, danger under 20 percent.
    public static let bufferLeft = RiskPolicy(
        measure: .bufferLeft,
        cautionAtOrBelow: .exact("0.50"),
        dangerBelow: .exact("0.20")
    )

    public func value(of reading: RiskReading) -> Decimal {
        switch measure {
        case .distanceToLiquidation: reading.distanceToLiquidation
        case .bufferLeft: reading.bufferLeft
        }
    }

    public func level(for reading: RiskReading) -> RiskLevel {
        let value = value(of: reading)
        if value < dangerBelow { return .danger }
        if value <= cautionAtOrBelow { return .caution }
        return .safe
    }
}

extension Sequence where Element == PositionSnapshot {
    /// Positions ordered so the one that needs attention first comes first.
    ///
    /// Ties on the chosen measure (every position in profit has a buffer of 100 percent)
    /// fall back to the distance to liquidation, then to the identifier, so the order is stable.
    public func sortedByRisk(using policy: RiskPolicy) -> [PositionSnapshot] {
        sorted { lhs, rhs in
            let left = policy.value(of: lhs.risk)
            let right = policy.value(of: rhs.risk)
            if left != right { return left < right }
            if lhs.risk.distanceToLiquidation != rhs.risk.distanceToLiquidation {
                return lhs.risk.distanceToLiquidation < rhs.risk.distanceToLiquidation
            }
            return lhs.position.id < rhs.position.id
        }
    }
}
