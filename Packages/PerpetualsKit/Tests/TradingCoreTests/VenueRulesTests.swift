import Foundation
import XCTest

@testable import TradingCore

/// The account and the lists under the venue's rules, on the saved prices.
final class VenueRulesTests: XCTestCase {
    private let markets = SavedPrices.markets

    private func rules(_ symbol: String) -> TradingRules {
        markets.first { $0.id == symbol }?.rules ?? .demo
    }

    func testEveryMarketOfTheProductHasASavedPrice() {
        XCTAssertEqual(markets.map(\.listing), LiveMarkets.catalogue)
        XCTAssertEqual(markets.map(\.maxLeverage).max(), 40)
        XCTAssertTrue(markets.allSatisfy { $0.fundingRatePerHour != nil && $0.volume24h != nil })
    }

    /// Each position is checked with the rules of its own market: DOGE ends at the venue's price, not the table's.
    func testMarksUseTheRulesOfTheirMarket() throws {
        var account = try XCTUnwrap(DemoAccount.examples(on: markets))
        XCTAssertTrue(account.process(marks: ["DOGE-USD": .exact("0.04536")], rules: rules).isEmpty)
        XCTAssertEqual(
            account.process(marks: ["DOGE-USD": .exact("0.04535")], rules: rules).triggered, ["demo-doge-long"])
        let estimate = try XCTUnwrap(
            account.close(
                positionID: "demo-eth-short", share: 1, markPrice: .exact("1471.7"), rules: rules("ETH-USD")))
        XCTAssertEqual(NumberFormat.dollars(estimate.feeCents), "$0.67")
    }

    /// It ended then, not when prices came back, and says so.
    func testALiquidationWhileDelayedKeepsItsTime() throws {
        var account = try XCTUnwrap(DemoAccount.examples(on: markets))
        let at = Date().addingTimeInterval(-600)
        let price = try XCTUnwrap(account.positions.last).liquidationPrice(rules: rules("DOGE-USD"))
        XCTAssertTrue(account.liquidate(positionID: "demo-doge-long", price: price, at: at))
        XCTAssertFalse(account.liquidate(positionID: "demo-doge-long", price: price, at: at))
        XCTAssertEqual(account.history.first?.at, at)
        XCTAssertEqual(account.available, DemoData.account.available)
        XCTAssertEqual(
            account.closed["demo-doge-long"]?.body,
            "DOGE long was liquidated at $0.045358 while prices were delayed. "
                + "You lost the $200.00 margin on this position. Your other funds were not affected.")
    }

    /// The order goes by the last minute; the figures are the ones of now.
    func testListsKeepTheirOrderForAMinute() {
        let moved = markets.map { market in
            market.listing.baseAsset == "BNB" ? market.moved(to: market.markPrice * 2) : market
        }
        let home = HomeOverview(
            account: Account(available: 100), positions: [], markets: moved, ranking: markets)
        XCTAssertEqual(home.gainers.map(\.ticker), ["SUSHI", "LTC", "BNB"])
        XCTAssertEqual(home.gainers.last?.changeText, "+102.02%")
        XCTAssertEqual(home.losers.map(\.ticker), ["NEAR", "DOT", "LDO"])
        let listed = MarketFilter(gainers: true).apply(moved, ranking: markets).map(\.listing.baseAsset)
        XCTAssertEqual(listed.prefix(3), ["SUSHI", "LTC", "BNB"])
    }

    func testTheLeverageChipFollowsTheLimits() {
        XCTAssertEqual(MarketFilter.leverage(in: markets).title, "20X+")
        XCTAssertEqual(
            MarketFilter(highLeverage: true).apply(markets).map(\.listing.baseAsset), ["BTC", "ETH", "XRP", "SOL"])
        XCTAssertEqual(MarketFilter.leverage(in: DemoData.specMarkets.map { LiveMarket(demo: $0) }).title, "80X")
    }

    func testShortcutsStopAtTheLimit() {
        func titles(_ maximum: Int) -> [String] { LeverageReading.chips(maximum: maximum).map(\.title) }
        XCTAssertEqual(titles(40), ["Min", "2X", "5X", "10X", "Max"])
        XCTAssertEqual(titles(10), ["Min", "2X", "5X", "Max"])
        XCTAssertEqual(titles(5), ["Min", "2X", "Max"])
        XCTAssertEqual(titles(3), ["Min", "2X", "Max"])
    }
}
