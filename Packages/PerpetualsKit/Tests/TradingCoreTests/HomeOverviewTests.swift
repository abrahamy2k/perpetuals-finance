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

    /// Danger moves DOGE to $0.2150 and keeps SOL's stop loss (flows.md §7).
    func testDangerAddsOneSafetyLineForDOGE() throws {
        let home = HomeOverview.demo(.danger)
        XCTAssertEqual(home.equityText, "$2,237.05")
        XCTAssertEqual(home.actions.map(\.title), ["Add funds", "Send", "Trade"])
        let line = try XCTUnwrap(home.safetyLine)
        XCTAssertEqual(line.ticker, "DOGE")
        XCTAssertEqual(line.positionID, "demo-doge-long")
        XCTAssertEqual(line.distanceText, "1.5% to liquidation")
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

    func testDangerMovesDOGEAndKeepsSOLStopLoss() throws {
        let doge = try XCTUnwrap(HomeOverview.demo(.danger).markets.first { $0.ticker == "DOGE" })
        XCTAssertEqual(doge.priceText, "$0.2150")
        XCTAssertEqual(doge.isGain, false)
        XCTAssertEqual(HomeOverview.demoPositions(.danger), DemoData.positions)
        let doge2 = try XCTUnwrap(HomeOverview.demoPositions(.danger).first { $0.id == "demo-doge-long" })
        let chips = AddMarginChips.chips(doge2, markPrice: HomeOverview.dangerDOGEMark, rules: DemoData.rules)
        XCTAssertEqual(chips.map(\.title), ["Reach Safe", "Leave Danger"])
        XCTAssertEqual(chips.map(\.amount), [171, 27])
    }

    func testMoversComeFromTheTwentyTwoMarkets() {
        let home = HomeOverview.demo(.standard)
        XCTAssertEqual(home.gainers.map(\.ticker), ["SUI", "AVAX", "NEAR"])
        XCTAssertEqual(home.gainers.map(\.changeText), ["+17.45%", "+14.20%", "+11.99%"])
        XCTAssertEqual(home.losers.map(\.ticker), ["RENDER", "LDO", "TIA"])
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
        XCTAssertEqual(home.rewards.first?.accessibilityLabel, "+5 USDC, Trade XRP")
        XCTAssertEqual(home.banner.title, "Trade ETH perpetuals")
        XCTAssertEqual(home.banner.body, "Long or short ETH-USD from $10 of margin.")
    }

    func testAPaidCardKeepsItsAmountAndItsMarketInTheLabel() {
        let home = HomeOverview(
            account: DemoData.account, positions: DemoData.positions, markets: HomeOverview.demoMarkets(.standard),
            rules: DemoData.rules, paidRewards: ["XRP-USD"]
        )
        XCTAssertEqual(home.rewards.map(\.title), ["Paid", "Trade JUP", "Trade ETH", "Trade DOT"])
        XCTAssertEqual(home.rewards.first?.amountText, "+5 USDC")
        XCTAssertEqual(home.rewards.first?.accessibilityLabel, "+5 USDC, XRP, Paid")
    }

    /// New trade's Top movers from the listing, SOL and ETH left out as recent.
    func testPickerTopMovers() {
        let markets = HomeOverview.demoMarkets(.standard)
            .map { (ticker: $0.listing.baseAsset, change: $0.change24h) }
        XCTAssertEqual(
            TradeDemo.topMovers(markets, excluding: TradeDemo.recent), ["SUI", "RENDER", "LDO", "AVAX"])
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
