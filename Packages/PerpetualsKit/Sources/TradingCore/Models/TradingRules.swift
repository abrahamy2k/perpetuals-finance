import Foundation

/// The venue rules every calculation depends on.
///
/// The app has no venue behind it yet, so `demo` holds stated assumptions.
/// A real venue replaces these values and nothing else changes.
public struct TradingRules: Hashable, Codable, Sendable {
    /// Share of the entry notional (the size) that must remain as margin before liquidation.
    public let maintenanceMarginRate: Decimal
    /// Fee on the notional at each fill: the size on open, quantity times exit price on close.
    public let feeRate: Decimal
    /// Smallest margin, in dollars. Applies in size mode and to what remains after a partial close.
    public let minimumMargin: Decimal

    public init(maintenanceMarginRate: Decimal, feeRate: Decimal, minimumMargin: Decimal) {
        self.maintenanceMarginRate = maintenanceMarginRate
        self.feeRate = feeRate
        self.minimumMargin = minimumMargin
    }

    /// Demo assumptions: 0.5 percent maintenance margin, 0.05 percent fee at each fill, $10 minimum margin.
    public static let demo = TradingRules(
        maintenanceMarginRate: .exact("0.005"),
        feeRate: .exact("0.0005"),
        minimumMargin: 10
    )
}
