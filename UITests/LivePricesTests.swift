import XCTest

/// How a visit gets its prices: the choice when live ones do not answer, and the example ones. The live path needs the
/// venue, so it is checked by hand and its rules in the core tests.
final class LivePricesTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func launch(_ prices: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-prices", prices]
        app.launch()
        return app
    }

    @MainActor
    func testTheChoiceWhenLivePricesDoNotAnswer() {
        let app = launch("failed")
        let words = app.descendants(matching: .any)["splash.failed"]
        XCTAssertTrue(words.waitForExistence(timeout: 10))
        XCTAssertTrue(words.label.contains("The example prices are from 22 December 2026"))
        XCTAssertFalse(app.buttons["home.action.trade"].exists)
        keepScreenshot(named: "splash-failed")
        // Trying again asks again, and says so again.
        app.buttons["splash.retry"].tap()
        sleep(2)
        XCTAssertTrue(app.buttons["splash.example"].waitForExistence(timeout: 10))
        app.buttons["splash.example"].tap()
        XCTAssertTrue(app.buttons["home.action.trade"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)["splash"].waitForNonExistence(timeout: 5))
    }

    /// The venue's own limits rule on its saved prices: SOL stops at 20X.
    @MainActor
    func testExamplePricesFollowTheVenuesLimits() {
        let app = launch("example")
        XCTAssertTrue(app.buttons["home.action.trade"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)["splash"].waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["home.safetyLine"].exists, "Every position opens Safe")
        keepScreenshot(named: "example-home")
        app.buttons["Markets"].tap()
        app.buttons["markets.market.SOL"].tap()
        XCTAssertTrue(app.buttons["market.long"].waitForExistence(timeout: 5))
        app.swipeUp()
        let maximum = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS 'Max leverage' AND label CONTAINS '20X'"))
        XCTAssertTrue(maximum.firstMatch.waitForExistence(timeout: 5))
        keepScreenshot(named: "example-market")
    }

    /// Against the venue itself, so only when asked for: `TEST_RUNNER_LIVE=1 xcodebuild test …`.
    @MainActor
    func testLiveStartAndCharts() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["LIVE"] == "1", "Asks the venue")
        let app = launch("live")
        XCTAssertTrue(app.buttons["home.action.trade"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.descendants(matching: .any)["splash"].waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["home.safetyLine"].exists, "Every position opens Safe")
        keepScreenshot(named: "live-home")
        app.buttons["Markets"].tap()
        keepScreenshot(named: "live-markets")
        app.buttons["markets.market.BTC"].tap()
        XCTAssertTrue(app.buttons["market.long"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["chart.wait"].waitForNonExistence(timeout: 12))
        XCTAssertFalse(app.descendants(matching: .any)["feed.stale"].exists)
        keepScreenshot(named: "live-market")
        app.swipeUp()
        keepScreenshot(named: "live-market-info")
        app.buttons["market.long"].tap()
        for digit in "50" { app.buttons[String(digit)].tap() }
        app.buttons["ticket.review"].tap()
        app.buttons["review.confirm"].tap()
        XCTAssertTrue(app.buttons["result.done"].waitForExistence(timeout: 10))
        keepScreenshot(named: "live-result")
        app.buttons["result.done"].tap()
        XCTAssertTrue(app.buttons["positions.row.BTC"].waitForExistence(timeout: 5))
        app.buttons["positions.row.SOL"].tap()
        XCTAssertTrue(app.buttons["position.close"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["chart.wait"].waitForNonExistence(timeout: 12))
        keepScreenshot(named: "live-position")
    }

    @MainActor
    private func keepScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
