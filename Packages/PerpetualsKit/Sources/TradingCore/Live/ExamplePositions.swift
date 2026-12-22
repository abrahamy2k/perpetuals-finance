import Foundation

/// The three example positions, placed once around the price of the moment a visit starts. SOL and ETH open with a
/// gain; DOGE is solved backwards from its liquidation price, so it always opens in Caution. Only margins, leverages
/// and these ratios are chosen; every other figure comes from the core.
public enum ExamplePositions {
    /// SOL long and ETH short: the entry, as a share of the mark.
    private static let solEntry = Decimal.exact("0.9753")
    private static let ethEntry = Decimal.exact("1.0138")
    /// SOL's take profit and stop loss, as a share of its entry.
    private static let takeProfit = Decimal.exact("1.10")
    private static let stopLoss = Decimal.exact("0.95")
    /// DOGE opens this far from liquidation. Not 0.043: rounding the entry could then show 4.2%. It holds while DOGE is
    /// under a dollar, where its price is shown with four decimals or more.
    static let dogeDistance = Decimal.exact("0.0435")

    /// The positions on these markets, or `nil` when one of the three is missing or no longer allows its leverage:
    /// without them a visit cannot start.
    public static func placed(on markets: [LiveMarket]) -> [Position]? {
        func market(_ asset: String, allowing leverage: Int) -> LiveMarket? {
            markets.first { $0.listing.baseAsset == asset && $0.maxLeverage >= leverage }
        }
        guard let sol = market("SOL", allowing: 5), let eth = market("ETH", allowing: 10),
            let doge = market("DOGE", allowing: 10)
        else { return nil }
        let entry = asShown(sol.markPrice * solEntry)
        return [
            Position(
                id: "demo-sol-long", marketSymbol: sol.id, direction: .long, leverage: 5, margin: 70, size: 350,
                entryPrice: entry,
                autoClose: AutoClose(takeProfit: asShown(entry * takeProfit), stopLoss: asShown(entry * stopLoss))),
            Position(
                id: "demo-eth-short", marketSymbol: eth.id, direction: .short, leverage: 10, margin: 150, size: 1_500,
                entryPrice: asShown(eth.markPrice * ethEntry)),
            Position(
                id: "demo-doge-long", marketSymbol: doge.id, direction: .long, leverage: 10, margin: 200, size: 2_000,
                entryPrice: asShown(entryOfLong(liquidatedBelow: doge, by: dogeDistance, leverage: 10))),
        ]
    }

    /// An entry reads and counts the same: it is rounded to the decimals its price is shown with.
    private static func asShown(_ price: Decimal) -> Decimal {
        price.rounded(scale: NumberFormat.priceScale(for: price))
    }

    /// The entry of a long whose liquidation price is `distance` below the mark, under the venue's rule.
    private static func entryOfLong(
        liquidatedBelow market: LiveMarket, by distance: Decimal, leverage: Int
    ) -> Decimal {
        let liquidation = market.markPrice * (1 - distance)
        let maintenance = MarginTier(lowerBound: 0, maxLeverage: market.maxLeverage).maintenanceRate
        return liquidation * (1 - maintenance) / (1 - 1 / Decimal(leverage))
    }
}

extension DemoAccount {
    /// The account a visit starts with on these markets, or `nil` when the example positions do not fit them.
    public static func examples(on markets: [LiveMarket], now: Date = Date()) -> DemoAccount? {
        guard let positions = ExamplePositions.placed(on: markets),
            let rules = markets.first(where: { $0.id == positions.first?.marketSymbol })?.rules
        else { return nil }
        return DemoAccount(
            available: DemoData.account.available, positions: positions,
            history: DemoData.history(positions: positions, feeRate: rules.feeRate), now: now)
    }
}
