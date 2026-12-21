import XCTest

@testable import TradingCore

final class HomeOverviewTests: XCTestCase {
    func testStandardShowsTheBalanceFromTheDesign() {
        let home = HomeOverview.demo(.standard)
        XCTAssertEqual(home.equityText, "$2,291.75")
        XCTAssertEqual(home.actions.map(\.title), ["Add funds", "Send", "Trade"])
        // DOGE is in Caution: Home shows the grey line with View (flows.md v2.2).
        XCTAssertEqual(home.safetyLine?.state, .caution)
    }

    func testDangerAddsOneSafetyLineForSOL() throws {
        let home = HomeOverview.demo(.danger)
        XCTAssertEqual(home.equityText, "$2,222.26")
        XCTAssertEqual(home.actions.map(\.title), ["Add funds", "Send", "Trade"])
        let line = try XCTUnwrap(home.safetyLine)
        XCTAssertEqual(line.ticker, "SOL")
        XCTAssertEqual(line.positionID, "demo-sol-long")
        XCTAssertEqual(line.distanceText, "2.6% to liquidation")
        XCTAssertEqual(line.actionTitle, "Add margin")
    }

    func testZeroBalanceShowsAddFundsOnly() {
        let home = HomeOverview.demo(.zeroBalance)
        XCTAssertEqual(home.equityText, "$0.00")
        XCTAssertEqual(home.actions, [.addFunds])
        XCTAssertNil(home.safetyLine)
    }

    func testAvailableAboveZeroShowsAllActions() {
        let home = HomeOverview(
            account: Account(available: Decimal.exact("0.01")), positions: [], markets: [], rules: DemoData.rules
        )
        XCTAssertEqual(home.actions, HomeOverview.ActionKind.allCases)
    }

    func testDangerScenarioTriggersNothing() {
        func marks(_ scenario: HomeOverview.Scenario) -> [String: Decimal] {
            Dictionary(
                uniqueKeysWithValues: HomeOverview.demoMarkets(scenario).map { ($0.listing.symbol, $0.markPrice) })
        }
        var danger = DemoAccount(positions: HomeOverview.demoPositions(.danger))
        XCTAssertTrue(danger.process(marks: marks(.danger)).isEmpty)
        var standard = DemoAccount()
        XCTAssertTrue(standard.process(marks: marks(.standard)).isEmpty)
    }

    func testDangerMovesSOLChangeWithItsMark() throws {
        let sol = try XCTUnwrap(HomeOverview.demo(.danger).markets.first { $0.ticker == "SOL" })
        XCTAssertEqual(sol.priceText, "$150.80")
        XCTAssertEqual(sol.changeText, "\u{2212}19.97%")
        XCTAssertEqual(sol.isGain, false)
    }

    func testMoversComeFromTheTwentyTwoMarkets() {
        let home = HomeOverview.demo(.standard)
        XCTAssertEqual(home.gainers.map(\.ticker), ["SUI", "RAY", "NEAR"])
        XCTAssertEqual(home.gainers.map(\.changeText), ["+17.45%", "+12.31%", "+11.99%"])
        XCTAssertEqual(home.losers.map(\.ticker), ["RENDER", "HIVE", "TIA"])
        XCTAssertEqual(home.losers.map(\.changeText), ["\u{2212}15.67%", "\u{2212}14.91%", "\u{2212}13.17%"])
        XCTAssertTrue(home.gainers.allSatisfy(\.isGain))
        XCTAssertFalse(home.losers.contains(where: \.isGain))
    }

    func testMarketsFollowTheDesignOrder() {
        let rows = HomeOverview.demo(.standard).markets
        XCTAssertEqual(rows.map(\.ticker), HomeOverview.marketOrder)
        XCTAssertEqual(rows.map(\.leverageText), ["80X", "45X", "40X", "25X", "10X", "20X", "40X"])
        XCTAssertEqual(rows.first?.priceText, "$118,142.72")
        XCTAssertEqual(rows.first?.changeText, "+1.12%")
    }

    func testRewardsAndBanner() {
        let home = HomeOverview.demo(.standard)
        XCTAssertEqual(home.rewards.map(\.amountText), ["+5 USDC", "+10 USDC", "+15 USDC", "+10 USDC"])
        XCTAssertEqual(home.rewards.map(\.title), ["Trade XRP", "Trade JUP", "Trade ETH", "Trade DOT"])
        XCTAssertEqual(home.banner.title, "Trade ETH perpetuals")
        XCTAssertEqual(home.banner.body, "Long or short ETH-USD from $10 of margin.")
    }

    func testFlatChangeHasNoColour() {
        var flat = DemoData.specMarkets[0]
        flat.change24h = .exact("0.00001")
        let home = HomeOverview(
            account: Account(available: 100), positions: [], markets: [LiveMarket(demo: flat)], rules: DemoData.rules
        )
        XCTAssertNil(home.markets.first?.isGain)
        XCTAssertEqual(home.equityText, "$100.00")
        XCTAssertNil(home.safetyLine)
    }

    func testDemoSessionServesTheSameMarkets() async {
        let session = DemoMarketData(seed: 1)
        let markets = await session.markets()
        XCTAssertEqual(markets, HomeOverview.demoMarkets(.standard))
    }
}
