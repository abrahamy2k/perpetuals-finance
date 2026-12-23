import Foundation

/// A long at 1X, or one whose margin has grown to its size, can only be liquidated at zero: it has no liquidation
/// price, and all of the price between the two.
extension NumberFormat {
    public static func hasLiquidationPrice(_ liquidation: Decimal) -> Bool { liquidation > 0 }

    /// The distance, as every reading of a position shows it.
    public static func distance(_ distance: Decimal, liquidation: Decimal) -> String {
        hasLiquidationPrice(liquidation) ? riskPercent(distance) : "100%"
    }

    /// A liquidation price in a row of its own: `$150.55` or `None`.
    public static func liquidationRow(_ liquidation: Decimal, direction: Direction) -> String {
        hasLiquidationPrice(liquidation) ? liquidationPrice(liquidation, direction: direction) : "None"
    }

    /// The price beside a distance: `at $150.55`, or nothing.
    public static func liquidationAt(_ liquidation: Decimal, direction: Direction) -> String {
        hasLiquidationPrice(liquidation) ? "at " + liquidationPrice(liquidation, direction: direction) : ""
    }

    /// `Liquidation at $150.55` or `No liquidation price`.
    public static func liquidationSentence(_ liquidation: Decimal, direction: Direction) -> String {
        hasLiquidationPrice(liquidation)
            ? "Liquidation at " + liquidationPrice(liquidation, direction: direction) : "No liquidation price"
    }

    /// One phrase where both share a line: `19.5% to liquidation at $150.55`.
    public static func distanceLine(_ distance: Decimal, liquidation: Decimal, direction: Direction) -> String {
        let at = liquidationAt(liquidation, direction: direction)
        return Self.distance(distance, liquidation: liquidation) + " to liquidation" + (at.isEmpty ? "" : " " + at)
    }
}
