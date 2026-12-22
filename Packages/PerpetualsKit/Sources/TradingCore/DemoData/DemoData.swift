import Foundation

/// Demo data. None of these prices, balances or results are real.
///
/// Every derived figure comes from `TradingMath` under `TradingRules.demo`, and the
/// test suite checks each one against the product specification. The interface
/// labels this data as demo data.
public enum DemoData {
    public static let label = "Demo data"

    /// The demo walk's seed, shared with the web demo (flows.md §7).
    public static let seed: UInt64 = 7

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

    /// Every market of the product specification's demo dataset, in its order: the ten above plus the Home rewards,
    /// banner and Top gainers and losers markets. The demo session walks all of them, by position in this list.
    /// Maximum leverage is a demo figure, not a venue's limit.
    public static let specMarkets: [Market] =
        markets + [
            market("JUP", "Jupiter", price: "0.5120", change: "0.0012", maxLeverage: 10),
            market("DOT", "Polkadot", price: "3.72", change: "-0.0115", maxLeverage: 25),
            market("BNB", "BNB", price: "812.52", change: "-0.0103", maxLeverage: 40),
            market("LINK", "Chainlink", price: "18.42", change: "0.0180", maxLeverage: 10),
            market("ARB", "Arbitrum", price: "0.4800", change: "0.0218", maxLeverage: 80),
            market("SUSHI", "Sushi", price: "0.8500", change: "0.0144", maxLeverage: 25),
            market("SUI", "Sui", price: "3.86", change: "0.1745", maxLeverage: 10),
            market("AVAX", "Avalanche", price: "24.36", change: "0.1420", maxLeverage: 10),
            market("NEAR", "NEAR Protocol", price: "2.71", change: "0.1199", maxLeverage: 10),
            market("RENDER", "Render", price: "3.48", change: "-0.1567", maxLeverage: 10),
            market("LDO", "Lido DAO", price: "1.12", change: "-0.1491", maxLeverage: 5),
            market("TIA", "Celestia", price: "1.62", change: "-0.1317", maxLeverage: 10),
        ]

    /// A market of the demo dataset by symbol, among all 22.
    public static func market(_ symbol: String) -> Market? {
        specMarkets.first { $0.symbol == symbol }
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
            size: 350,
            entryPrice: .exact("182.40"),
            autoClose: AutoClose(takeProfit: .exact("200.64"), stopLoss: .exact("173.28"))
        ),
        Position(
            id: "demo-eth-short",
            marketSymbol: "ETH-USD",
            direction: .short,
            leverage: 10,
            margin: 150,
            size: 1500,
            entryPrice: .exact("3842.50")
        ),
        Position(
            id: "demo-doge-long",
            marketSymbol: "DOGE-USD",
            direction: .long,
            leverage: 10,
            margin: 200,
            size: 2000,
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

    /// Funding rate per hour on ETH-USD: −0.0041%, so the ETH short pays $0.06 an hour.
    public static let ethFundingRatePerHour = Decimal.exact("-0.000041")

    /// Margins of the two closed trades in the history: XRP $100, TRX $50.
    static let xrpClosedMargin: Decimal = 100
    static let trxStoppedMargin: Decimal = 50

    static let xrpTrade = ClosedTrade(
        direction: .long, margin: xrpClosedMargin, leverage: 10, entryPrice: .exact("3.40"), exitPrice: .exact("3.52"))
    static let trxTrade = ClosedTrade(
        direction: .short, margin: trxStoppedMargin, leverage: 5, entryPrice: .exact("0.3340"),
        exitPrice: .exact("0.3412"))

    /// `Opened SOL long · −$70.18 · Incl. $0.18 fee`: margin plus the open fee in cents.
    static func openCash(
        _ base: String, margin: Decimal, size: Decimal, fee rate: Decimal, direction: Direction = .long
    ) -> CashMove {
        let fee = TradingMath.fee(notional: size, rate: rate).cents
        return CashMove(title: "Opened \(base) \(direction.rawValue)", amount: -(margin + fee), note: CashMove.fee(fee))
    }

    /// `Margin and result back · +$134.77 · After $0.52 fee`: margin + gross − close fee, each in cents.
    static func closeCash(_ title: String, _ trade: ClosedTrade, fee rate: Decimal) -> CashMove {
        let legs = TradingMath.cashLegs(trade, feeRate: rate)
        return CashMove(
            title: title, amount: trade.margin + legs.gross - legs.closeFee, note: CashMove.after(legs.closeFee))
    }

    public static var history: [ActivityEntry] { history(positions: positions, feeRate: rules.feeRate) }

    /// The six rows from before the visit. Their amounts come from size and fee, so they are right under any rules;
    /// XRP and TRX keep the move of their trade.
    static func history(positions: [Position], feeRate fee: Decimal) -> [ActivityEntry] {
        func entry(_ id: String) -> Decimal { positions.first { $0.id == id }?.entryPrice ?? 0 }
        return [
            ActivityEntry(
                id: "demo-activity-1",
                kind: .opened(direction: .long, leverage: 5, size: 350, entryPrice: entry("demo-sol-long")),
                marketSymbol: "SOL-USD",
                amount: 70,
                positionID: "demo-sol-long",
                cashMove: openCash("SOL", margin: 70, size: 350, fee: fee)
            ),
            ActivityEntry(
                id: "demo-activity-2",
                kind: .opened(direction: .short, leverage: 10, size: 1500, entryPrice: entry("demo-eth-short")),
                marketSymbol: "ETH-USD",
                amount: 150,
                positionID: "demo-eth-short",
                cashMove: openCash("ETH", margin: 150, size: 1500, fee: fee, direction: .short)
            ),
            ActivityEntry(
                id: "demo-activity-3",
                kind: .closed(
                    direction: .long, leverage: 10, margin: xrpClosedMargin,
                    entryPrice: .exact("3.40"), exitPrice: .exact("3.52")
                ),
                marketSymbol: "XRP-USD",
                amount: TradingMath.realisedResult(xrpTrade, feeRate: fee),
                cashMove: closeCash("Margin and result back", xrpTrade, fee: fee)
            ),
            ActivityEntry(
                id: "demo-activity-4",
                kind: .stopLoss(
                    direction: .short, leverage: 5, margin: trxStoppedMargin,
                    entryPrice: .exact("0.3340"), exitPrice: .exact("0.3412")
                ),
                marketSymbol: "TRX-USD",
                amount: TradingMath.realisedResult(trxTrade, feeRate: fee),
                cashMove: closeCash("Stop loss", trxTrade, fee: fee)
            ),
            ActivityEntry(
                id: "demo-activity-5",
                kind: .funding,
                marketSymbol: "ETH-USD",
                amount: TradingMath.fundingPerHour(
                    direction: .short, size: 1500, ratePerHour: ethFundingRatePerHour
                ).cents,
                cashMove: CashMove(
                    title: "Funding",
                    amount: TradingMath.fundingPerHour(
                        direction: .short, size: 1500, ratePerHour: ethFundingRatePerHour
                    ).cents,
                    note: "On $1,500.00")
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
