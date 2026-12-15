import Foundation

/// The venue rules every calculation depends on.
///
/// The app has no venue behind it yet, so `demo` holds stated assumptions.
/// A real venue replaces these values and nothing else changes.
public struct TradingRules: Hashable, Codable, Sendable {
    /// Share of the position size that must remain as margin before liquidation.
    public let maintenanceMarginRate: Decimal
    /// Fee charged on the position size when opening and when closing.
    public let takerFeeRate: Decimal
    /// Smallest position size that can be opened, in dollars.
    public let minimumPositionSize: Decimal

    public init(maintenanceMarginRate: Decimal, takerFeeRate: Decimal, minimumPositionSize: Decimal) {
        self.maintenanceMarginRate = maintenanceMarginRate
        self.takerFeeRate = takerFeeRate
        self.minimumPositionSize = minimumPositionSize
    }

    /// Demo assumptions: 0.5 percent maintenance margin, 0.05 percent taker fee, 10 dollar minimum.
    public static let demo = TradingRules(
        maintenanceMarginRate: .exact("0.005"),
        takerFeeRate: .exact("0.0005"),
        minimumPositionSize: 10
    )
}
