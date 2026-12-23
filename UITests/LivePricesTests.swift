import XCTest

/// Everything around live prices that can be seen without them: the start that waits or fails, the example prices, the
/// states of a chart, and a liquidation found when prices return. No test asks the network for anything.
final class LivePricesTests: XCTestCase {
    @MainActor
    func testASlowStartSaysWhatItWaitsFor() {
        let app = launch(["-live-start", "waiting"])
        let splash = app.descendants(matching: .any)["splash"]
        XCTAssertTrue(splash.waitForExistence(timeout: 10))
        XCTAssertTrue(splash.waitForLabel(containing: "Getting live prices", timeout: 10), splash.label)
        XCTAssertFalse(app.buttons["home.action.trade"].exists)
        sleep(1)
        keepScreenshot(named: "splash-slow")
    }

    /// The person chooses. Trying again fails again here; the example prices open the app on real figures.
    @MainActor
    func testAFailedStartOffersTheExamplePrices() {
        let app = launch(["-live-start", "failed"])
        let again = app.buttons["splash.tryAgain"]
        XCTAssertTrue(again.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Live prices did not answer."].exists)
        XCTAssertTrue(app.staticTexts["splash.failed"].label.hasSuffix("to come back to live prices."))
        sleep(1)
        keepScreenshot(named: "splash-failed")
        again.tap()
        XCTAssertTrue(again.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["home.action.trade"].exists)
        app.buttons["splash.examples"].tap()
        XCTAssertTrue(app.buttons["home.action.trade"].waitForExistence(timeout: 5))
        app.buttons["Positions"].waitUntilSettled()
        app.buttons["Positions"].tap()
        XCTAssertTrue(app.buttons["positions.row.DOGE"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["positions.row.ETH"].exists)
    }

    @MainActor
    func testAFailedStartAtAccessibility5() {
        let app = launch([
            "-live-start", "failed", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
        ])
        XCTAssertTrue(app.buttons["splash.tryAgain"].waitForExistence(timeout: 10))
        sleep(1)
        keepScreenshot(named: "splash-failed-ax5")
    }

    /// The venue's answer of 22 December 2026, held still: the account, the limits and a market's figures.
    @MainActor
    func testTheExamplePrices() {
        let app = launch(["-home-state", "standard", "-prices", "snapshot"])
        XCTAssertTrue(app.staticTexts["Total equity, $2,380.31"].waitForExistence(timeout: 10))
        keepScreenshot(named: "home-example-prices")
        app.buttons["Positions"].tap()
        let doge = app.buttons["positions.row.DOGE"]
        XCTAssertTrue(doge.waitForExistence(timeout: 5))
        XCTAssertTrue(doge.label.contains("4.3%"), doge.label)
        app.buttons["Markets"].tap()
        XCTAssertTrue(app.buttons["markets.chip.20X+"].waitForExistence(timeout: 5))
        app.buttons["markets.chip.20X+"].tap()
        XCTAssertTrue(app.buttons["markets.market.SOL"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["markets.market.DOGE"].exists)
        keepScreenshot(named: "markets-example-prices")
        app.buttons["markets.market.SOL"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["Max leverage, 20X"].waitForExistence(timeout: 5))
        keepScreenshot(named: "market-detail-example-prices")
    }

    @MainActor
    func testTheChartWaitsAndFailsInItsPlace() {
        var app = launch(["-home-state", "standard", "-chart", "loading"])
        openSOL(in: app)
        XCTAssertTrue(app.staticTexts["chart.loading"].waitForExistence(timeout: 5))
        keepScreenshot(named: "chart-loading")
        app.terminate()
        app = launch(["-home-state", "standard", "-chart", "failed"])
        openSOL(in: app)
        XCTAssertTrue(app.staticTexts["chart.failed"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["chart.retry"].isHittable)
        XCTAssertTrue(app.buttons["market.long"].isEnabled)
        keepScreenshot(named: "chart-failed")
    }

    /// Found when prices came back: the position's screen becomes its summary and says when it happened.
    @MainActor
    func testLiquidatedWhilePricesWereDelayed() {
        let app = launch(["-home-state", "standard", "-late-liquidation", "DOGE", "-fixture-after", "25"])
        XCTAssertTrue(app.buttons["Positions"].waitForExistence(timeout: 10))
        app.buttons["Positions"].tap()
        XCTAssertTrue(app.buttons["positions.row.DOGE"].waitForExistence(timeout: 5))
        app.buttons["positions.row.DOGE"].tap()
        XCTAssertTrue(app.buttons["position.close"].waitForExistence(timeout: 5))
        let summary = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "while prices were delayed")).firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 40))
        XCTAssertTrue(app.buttons["closed.done"].exists)
        XCTAssertFalse(app.buttons["Browse markets"].exists)
        keepScreenshot(named: "position-liquidated-while-delayed")
    }

    @MainActor
    private func openSOL(in app: XCUIApplication) {
        XCTAssertTrue(app.buttons["Markets"].waitForExistence(timeout: 10))
        app.buttons["Markets"].tap()
        XCTAssertTrue(app.buttons["markets.market.SOL"].waitForExistence(timeout: 5))
        app.buttons["markets.market.SOL"].tap()
        XCTAssertTrue(app.buttons["market.long"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func launch(_ arguments: [String]) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launchOffline()
        return app
    }

    @MainActor
    private func keepScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
