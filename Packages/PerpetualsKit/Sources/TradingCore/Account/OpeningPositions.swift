import Foundation

/// The three example positions, placed once around the price of the moment the visit starts. SOL and ETH open with a
/// gain; DOGE is solved backwards from its liquidation price, so its state is chosen. Only the margins, the leverages
/// and these ratios are chosen: every other figure comes from the core.
public enum OpeningPositions {
    /// How the DOGE long opens.
    public enum Doge: Sendable {
        /// Far from liquidation and at a small loss: a visit starts with nothing at risk, and Home with no warning.
        case calm
        /// In Caution, to show the warning.
        case caution

        var leverage: Int { self == .calm ? 5 : 10 }
        /// From its liquidation price to the mark. Caution is not 0.043: with its entry rounded, that could show 4.2%.
        var distance: Decimal { self == .calm ? .exact("0.14") : .exact("0.0435") }
    }

    /// The entry of the SOL long and of the ETH short, as a share of the first mark.
    private static let solEntry = Decimal.exact("0.9753")
    private static let ethEntry = Decimal.exact("1.0138")
    /// SOL's take profit and stop loss, as a share of its entry.
    private static let takeProfit = Decimal.exact("1.10")
    private static let stopLoss = Decimal.exact("0.95")

    /// An entry reads and counts the same: it is rounded to the decimals its price is shown with.
    private static func asShown(_ price: Decimal) -> Decimal {
        price.rounded(scale: NumberFormat.priceScale(for: price))
    }

    /// The entry of a long at `leverage` whose liquidation price is `distance` under the mark, by the venue's rule.
    static func entry(mark: Decimal, distance: Decimal, leverage: Int, rule: VenueMarginRule) -> Decimal {
        mark * (1 - distance) * (1 - rule.baseMaintenanceRate) / (1 - 1 / Decimal(leverage))
    }

    /// The positions on these markets, or nil when one of the three is missing or no longer allows its leverage.
    public static func placed(on market: (String) -> LiveMarket?, doge state: Doge = .caution) -> [Position]? {
        guard let sol = market("SOL-USD"), let eth = market("ETH-USD"), let doge = market("DOGE-USD"),
            sol.maxLeverage >= 5, eth.maxLeverage >= 10, doge.maxLeverage >= 10
        else { return nil }
        let entry = asShown(sol.markPrice * solEntry)
        return [
            Position(
                id: "demo-sol-long", marketSymbol: sol.id, direction: .long, leverage: 5, margin: 70, size: 350,
                entryPrice: entry,
                autoClose: AutoClose(takeProfit: asShown(entry * takeProfit), stopLoss: asShown(entry * stopLoss))
            ),
            Position(
                id: "demo-eth-short", marketSymbol: eth.id, direction: .short, leverage: 10, margin: 150, size: 1500,
                entryPrice: asShown(eth.markPrice * ethEntry)
            ),
            Position(
                id: "demo-doge-long", marketSymbol: doge.id, direction: .long, leverage: state.leverage, margin: 200,
                size: 200 * Decimal(state.leverage),
                entryPrice: asShown(
                    Self.entry(
                        mark: doge.markPrice, distance: state.distance, leverage: state.leverage,
                        rule: doge.margin))
            ),
        ]
    }
}

extension DemoAccount {
    /// The account a visit on the venue's prices starts with, or nil when its positions cannot be placed.
    public static func opening(
        on market: (String) -> LiveMarket?, doge state: OpeningPositions.Doge = .caution
    ) -> DemoAccount? {
        guard let positions = OpeningPositions.placed(on: market, doge: state), let sol = market("SOL-USD")
        else { return nil }
        return DemoAccount(positions: positions, history: DemoData.history(rules: sol.rules, positions: positions))
    }
}
