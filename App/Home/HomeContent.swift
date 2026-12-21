import Foundation
import TradingCore

/// What Home shows, from the demo dataset. None of it is real.
enum HomeContent {
    struct Reward: Identifiable {
        let amount: String
        let ticker: String
        let image: String

        var id: String { ticker }
    }

    struct Mover: Identifiable {
        let ticker: String
        let change: Decimal

        var id: String { ticker }
    }

    static let equity: Decimal = .exact("2291.75")

    static let rewards: [Reward] = [
        Reward(amount: "+5 USDC", ticker: "XRP", image: "rewardXrp"),
        Reward(amount: "+10 USDC", ticker: "JUP", image: "rewardJup"),
        Reward(amount: "+10 USDC", ticker: "DOT", image: "rewardDot"),
    ]

    static let gainers: [Mover] = [
        Mover(ticker: "DOT", change: .exact("0.1745")),
        Mover(ticker: "RAY", change: .exact("0.1231")),
        Mover(ticker: "SKY", change: .exact("0.1199")),
    ]

    static let losers: [Mover] = [
        Mover(ticker: "RENDER", change: .exact("-0.1567")),
        Mover(ticker: "HIVE", change: .exact("-0.1491")),
        Mover(ticker: "PUMP", change: .exact("-0.1317")),
    ]

    static var markets: [Market] { Array(DemoData.markets.prefix(7)) }
}
