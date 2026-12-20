import XCTest

/// The trade entry: market picker, market detail, ticket and the Leverage sheet, with screenshots.
final class TradeFlowTests: XCTestCase {
    @MainActor
    func testSOLLongToLeverageMax() {
        let app = launch()
        app.buttons["home.action.trade"].tap()
        XCTAssertTrue(app.buttons["picker.market.SOL"].waitForExistence(timeout: 5))
        keepScreenshot(named: "trade-1-picker")

        app.buttons["picker.market.SOL"].tap()
        XCTAssertTrue(app.buttons["market.long"].waitForExistence(timeout: 5))
        keepScreenshot(named: "trade-2-market-detail")

        app.buttons["market.long"].tap()
        XCTAssertTrue(app.buttons["ticket.review"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["ticket.review"].isEnabled)
        XCTAssertEqual(line(in: app), "Enter an amount to see the liquidation price.")
        keepScreenshot(named: "trade-3-ticket-empty")

        type("70", in: app)
        XCTAssertEqual(line(in: app), "19.5% to liquidation \u{00B7} Liquidation at $150.55")
        XCTAssertTrue(app.buttons["ticket.review"].isEnabled)
        keepScreenshot(named: "trade-4-ticket-amount")

        app.buttons["ticket.leverage"].tap()
        XCTAssertTrue(app.buttons["leverage.done"].waitForExistence(timeout: 5))
        keepScreenshot(named: "trade-5-leverage-5x")

        app.buttons["leverage.chip.Max"].tap()
        XCTAssertTrue(app.staticTexts["25X"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Caution"].waitForExistence(timeout: 5))
        keepScreenshot(named: "trade-6-leverage-25x-caution")

        app.buttons["leverage.done"].tap()
        XCTAssertEqual(line(in: app), "3.5% to liquidation \u{00B7} Liquidation at $180.47")
        keepScreenshot(named: "trade-7-ticket-25x")
    }

    @MainActor
    func testBTCFromThePlusReachesDanger() {
        let app = launch()
        app.buttons["New trade"].tap()
        let search = app.textFields["picker.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("Bitcoin")
        XCTAssertTrue(app.buttons["picker.market.BTC"].waitForExistence(timeout: 5))
        keepScreenshot(named: "trade-picker-search")
        app.buttons["picker.market.BTC"].tap()
        app.buttons["market.long"].tap()
        type("70", in: app)
        app.buttons["ticket.leverage"].tap()
        XCTAssertTrue(app.buttons["leverage.chip.Max"].waitForExistence(timeout: 5))
        app.buttons["leverage.chip.Max"].tap()
        XCTAssertTrue(app.staticTexts["Danger"].waitForExistence(timeout: 5))
        keepScreenshot(named: "trade-leverage-btc-80x-danger")
    }

    @MainActor
    func testAboveAvailable() {
        let app = launch()
        openSOLTicket(in: app)
        type("2500", in: app)
        XCTAssertEqual(line(in: app), "You have $1,950.14 available. Add funds or lower the amount.")
        XCTAssertFalse(app.buttons["ticket.review"].isEnabled)
        keepScreenshot(named: "trade-ticket-above-available")
    }

    @MainActor
    func testStepperAtAccessibilitySizes() {
        let app = launch(extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        openSOLTicket(in: app)
        type("70", in: app)
        app.buttons["ticket.leverage"].tap()
        XCTAssertTrue(app.buttons["Raise leverage"].waitForExistence(timeout: 5))
        app.buttons["Raise leverage"].tap()
        keepScreenshot(named: "trade-leverage-ax-stepper")
    }

    // MARK: Helpers

    @MainActor
    private func launch(extra: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-home-state", "standard"] + extra
        app.launch()
        XCTAssertTrue(app.buttons["home.action.trade"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor
    private func openSOLTicket(in app: XCUIApplication) {
        app.buttons["home.action.trade"].tap()
        XCTAssertTrue(app.buttons["picker.market.SOL"].waitForExistence(timeout: 5))
        app.buttons["picker.market.SOL"].tap()
        XCTAssertTrue(app.buttons["market.long"].waitForExistence(timeout: 5))
        app.buttons["market.long"].tap()
        XCTAssertTrue(app.buttons["ticket.review"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func line(in app: XCUIApplication) -> String {
        app.staticTexts["ticket.line"].label
    }

    @MainActor
    private func type(_ digits: String, in app: XCUIApplication) {
        for digit in digits { app.buttons[String(digit)].tap() }
    }

    @MainActor
    private func keepScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
