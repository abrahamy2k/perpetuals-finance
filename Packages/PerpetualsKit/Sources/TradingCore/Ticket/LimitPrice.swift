import Foundation

/// Where a limit price can stand, and where it starts.
public enum LimitPrice {
    /// How far from the price shown a limit starts, on the side it waits on: room for an ordinary move.
    private static let start = Decimal.exact("0.005")

    /// Whether the market is already past a limit: a long waits for the price to come down to it, a short for it to
    /// come up. Both prices are read as they are shown, so a limit at the price on screen is allowed.
    public static func isPassed(direction: Direction, limit: Decimal, market: Decimal) -> Bool {
        let limit = shown(limit)
        let market = shown(market)
        return direction == .long ? limit > market : limit < market
    }

    /// 0.5% under the price shown for a long, 0.5% over it for a short, rounded away from it, so it never starts
    /// closer than that or on the wrong side.
    public static func starting(direction: Direction, market: Decimal) -> Decimal {
        let isLong = direction == .long
        let price = shown(market) * (isLong ? 1 - start : 1 + start)
        let away: Decimal.RoundingDirection = isLong ? .down : .up
        let scale = NumberFormat.priceScale(for: price) { $0.rounded(scale: $1, toward: away) }
        return price.rounded(scale: scale, toward: away)
    }

    /// `SOL is already below $240.00.`, and the two ways out.
    public static func passedText(asset: String, direction: Direction, limit: Decimal) -> String {
        let price = NumberFormat.price(limit)
        return direction == .long
            ? "\(asset) is already below \(price). Set a lower price or use Market."
            : "\(asset) is already above \(price). Set a higher price or use Market."
    }

    private static func shown(_ price: Decimal) -> Decimal {
        price.rounded(scale: NumberFormat.priceScale(for: price))
    }
}
