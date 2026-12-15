import Foundation

/// Demo data. None of these prices, balances or results are real.
///
/// Every derived figure comes from `TradingMath` under `TradingRules.demo`, and the
/// test suite checks each one against the product specification. The interface
/// labels this data as demo data.
public enum DemoData {
    public static let label = "Demo data"

    public static let rules = TradingRules.demo

    public static let account = Account(available: .exact("1950.14"))

    public static let markets: [Market] = [
        market("BTC", "Bitcoin", price: "118142.72", change: "0.0112", maxLeverage: 80),
        market("ETH", "Ethereum", price: "3790.12", change: "0.0090", maxLeverage: 45),
        market("XRP", "XRP", price: "3.52", change: "0.0080", maxLeverage: 40),
        market("SOL", "Solana", price: "187.01", change: "-0.0075", maxLeverage: 25),
        market("LTC", "Litecoin", price: "108.52", change: "0.0080", maxLeverage: 40),
        market("UNI", "Uniswap", price: "10.19", change: "0.0087", maxLeverage: 40),
        market("ADA", "Cardano", price: "0.8204", change: "0.0030", maxLeverage: 20),
        market("TRX", "Tron", price: "0.3412", change: "-0.0011", maxLeverage: 20),
        market("DOGE", "Dogecoin", price: "0.2214", change: "-0.0031", maxLeverage: 10),
        market("PENGU", "Pudgy Penguins", price: "0.036704", change: "0.0218", maxLeverage: 5),
    ]

    public static func market(_ symbol: String) -> Market? {
        markets.first { $0.symbol == symbol }
    }

    public static let solStats = MarketStats(
        volume24h: 5_930_000_000,
        high24h: .exact("189.98"),
        openInterest: 1_070_000_000,
        fundingRatePerHour: .exact("0.000041")
    )

    public static let positions: [Position] = [
        Position(
            id: "demo-sol-long",
            marketSymbol: "SOL-USD",
            direction: .long,
            leverage: 5,
            margin: 70,
            entryPrice: .exact("182.40"),
            autoClose: AutoClose(takeProfit: .exact("200.64"), stopLoss: .exact("173.28"))
        ),
        Position(
            id: "demo-eth-short",
            marketSymbol: "ETH-USD",
            direction: .short,
            leverage: 10,
            margin: 150,
            entryPrice: .exact("3842.50")
        ),
        Position(
            id: "demo-doge-long",
            marketSymbol: "DOGE-USD",
            direction: .long,
            leverage: 10,
            margin: 200,
            entryPrice: .exact("0.2340")
        ),
    ]

    /// Open positions valued at the demo market prices.
    public static var snapshots: [PositionSnapshot] {
        positions.compactMap { position in
            market(position.marketSymbol).map { position.snapshot(markPrice: $0.price, rules: rules) }
        }
    }

    public static var accountSummary: AccountSummary {
        account.summary(of: snapshots)
    }

    /// Funding rate per hour on ETH-USD. Assumption: the specification gives no ETH rate, and
    /// its history shows the ETH short paying $0.06 an hour, which needs a negative rate.
    public static let ethFundingRatePerHour = Decimal.exact("-0.000041")

    /// Margins of the two closed trades. Assumption: the specification gives their results
    /// but not their margins; these are the round figures that reproduce those results.
    static let xrpClosedMargin: Decimal = 100
    static let trxStoppedMargin: Decimal = 50

    public static var history: [ActivityEntry] {
        let fee = rules.takerFeeRate
        return [
            ActivityEntry(
                id: "demo-activity-1",
                kind: .opened(direction: .long, leverage: 5, size: 350, entryPrice: .exact("182.40")),
                marketSymbol: "SOL-USD",
                amount: 70
            ),
            ActivityEntry(
                id: "demo-activity-2",
                kind: .opened(direction: .short, leverage: 10, size: 1500, entryPrice: .exact("3842.50")),
                marketSymbol: "ETH-USD",
                amount: 150
            ),
            ActivityEntry(
                id: "demo-activity-3",
                kind: .closed(
                    direction: .long, leverage: 10, margin: xrpClosedMargin,
                    entryPrice: .exact("3.40"), exitPrice: .exact("3.52")
                ),
                marketSymbol: "XRP-USD",
                amount: TradingMath.realisedPnL(
                    ClosedTrade(
                        direction: .long, margin: xrpClosedMargin, leverage: 10,
                        entryPrice: .exact("3.40"), exitPrice: .exact("3.52")
                    ),
                    feeRate: fee
                ).cents
            ),
            ActivityEntry(
                id: "demo-activity-4",
                kind: .stopLoss(
                    direction: .short, leverage: 5, margin: trxStoppedMargin,
                    entryPrice: .exact("0.3340"), exitPrice: .exact("0.3412")
                ),
                marketSymbol: "TRX-USD",
                amount: TradingMath.realisedPnL(
                    ClosedTrade(
                        direction: .short, margin: trxStoppedMargin, leverage: 5,
                        entryPrice: .exact("0.3340"), exitPrice: .exact("0.3412")
                    ),
                    feeRate: fee
                ).cents
            ),
            ActivityEntry(
                id: "demo-activity-5",
                kind: .funding,
                marketSymbol: "ETH-USD",
                amount: TradingMath.fundingPerHour(
                    direction: .short, size: 1500, ratePerHour: ethFundingRatePerHour
                ).cents
            ),
            ActivityEntry(
                id: "demo-activity-6",
                kind: .deposit,
                marketSymbol: nil,
                amount: 500
            ),
        ]
    }

    private static func market(
        _ asset: String,
        _ name: String,
        price: String,
        change: String,
        maxLeverage: Int
    ) -> Market {
        Market(
            symbol: "\(asset)-USD",
            baseAsset: asset,
            name: name,
            price: .exact(price),
            change24h: .exact(change),
            maxLeverage: maxLeverage
        )
    }
}
