import XCTest

/// An order on its way is never lost and counts from its answer; a limit starts on the side it waits on; Leverage
/// keeps a change only with Done. The opening and Search of Markets, with screenshots.
final class OrderAnswerUITests: XCTestCase {
    /// Review cannot be left while the order is on its way, and the position is in the account before Done.
    @MainActor
    func testAnOpenedPositionCountsBeforeDone() {
        let app = launch(["-fixture-move", "SOL=150", "-fixture-after", "45"])
        openTicket("SOL", in: app)
        for digit in "70" { app.buttons[String(digit)].tap() }
        XCTAssertTrue(app.buttons["ticket.review"].waitUntilSettled())
        app.buttons["ticket.review"].tap()
        XCTAssertTrue(app.buttons["review.confirm"].waitUntilSettled())
        let close = app.buttons["Close"].firstMatch
        XCTAssertTrue(close.isEnabled)
        app.buttons["review.confirm"].tap()
        XCTAssertFalse(close.isEnabled, "the sheet is locked while sending")
        let done = app.buttons["result.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 10))
        // The price falls past its liquidation while its result is still on screen.
        let ended = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'liquidated'")).firstMatch
        XCTAssertTrue(ended.waitForExistence(timeout: 60), "it was not in the account")
        done.tap()
        XCTAssertTrue(app.buttons["Positions"].firstMatch.waitForExistence(timeout: 5))
        keepScreenshot(named: "order-ended-on-result")
    }

    @MainActor
    func testALimitStartsOnItsSideAndIsRefusedOnceItIsPassed() {
        let app = launch()
        openTicket("SOL", in: app)
        app.buttons["ticket.kind.Limit"].tap()
        XCTAssertTrue(app.staticTexts["Opens if SOL reaches $186.07"].waitForExistence(timeout: 5))
        app.buttons["ticket.side.Short"].tap()
        XCTAssertTrue(app.staticTexts["Opens if SOL reaches $187.95"].waitForExistence(timeout: 5))
        keepScreenshot(named: "limit-start")
        app.buttons["ticket.side.Long"].tap()
        for digit in "240" { app.buttons[String(digit)].tap() }
        let refused = app.staticTexts["SOL is already below $240.00. Set a lower price or use Market."]
        XCTAssertTrue(refused.waitForExistence(timeout: 5))
        app.buttons["ticket.amount"].tap()
        for digit in "70" { app.buttons[String(digit)].tap() }
        XCTAssertFalse(app.buttons["ticket.review"].isEnabled)
        keepScreenshot(named: "limit-passed")
    }

    @MainActor
    func testLeverageKeepsAChangeOnlyWithDone() {
        let app = launch()
        openTicket("DOGE", in: app)
        app.buttons["ticket.leverage"].tap()
        XCTAssertTrue(app.buttons["leverage.chip.Max"].waitUntilSettled())
        XCTAssertFalse(app.buttons["leverage.chip.10X"].exists, "10X is DOGE's Max")
        keepScreenshot(named: "leverage-sheet")
        app.buttons["leverage.chip.2X"].tap()
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(app.buttons["ticket.leverage"].waitUntilSettled())
        XCTAssertNotEqual(app.buttons["ticket.leverage"].value as? String, "2X")
        app.buttons["ticket.leverage"].tap()
        XCTAssertTrue(app.buttons["leverage.chip.2X"].waitUntilSettled())
        app.buttons["leverage.chip.2X"].tap()
        app.buttons["leverage.done"].tap()
        XCTAssertTrue(app.buttons["ticket.leverage"].waitUntilSettled())
        XCTAssertEqual(app.buttons["ticket.leverage"].value as? String, "2X")
        // Kept for the next order in this market.
        app.buttons["Back"].firstMatch.tap()
        openTicket("DOGE", in: app)
        XCTAssertEqual(app.buttons["ticket.leverage"].value as? String, "2X")
    }

    @MainActor
    func testTheSplashHandsOverToHome() {
        let app = XCUIApplication()
        app.launchArguments = ["-home-state", "standard", "-splash"]
        app.launch()
        keepScreenshot(named: "splash")
        XCTAssertTrue(app.buttons["home.action.trade"].waitUntilSettled())
        XCTAssertFalse(app.descendants(matching: .any)["splash"].exists)
        keepScreenshot(named: "home-after-splash")
    }

    @MainActor
    func testSearchTakesTheScreenOfMarkets() {
        let app = launch()
        app.buttons["Markets"].tap()
        let search = app.textFields["markets.search"]
        XCTAssertTrue(search.waitUntilSettled())
        keepScreenshot(named: "markets-title")
        search.tap()
        XCTAssertTrue(app.staticTexts["Top movers"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["markets.chip.Gainers"].exists)
        keepScreenshot(named: "markets-search")
        search.typeText("sol-usd")
        XCTAssertTrue(app.staticTexts["1 market"].waitForExistence(timeout: 5))
        keepScreenshot(named: "markets-results")
        app.buttons["markets.cancel"].tap()
        XCTAssertTrue(app.buttons["markets.chip.Gainers"].waitForExistence(timeout: 5))
        app.swipeUp()
        keepScreenshot(named: "markets-scrolled")
        app.buttons["Wallet"].tap()
        XCTAssertTrue(app.buttons["Hide balance"].waitUntilSettled())
        keepScreenshot(named: "wallet-title")
        app.buttons["Hide balance"].tap()
        app.buttons["Home"].tap()
        XCTAssertTrue(app.buttons["Show balance"].waitForExistence(timeout: 5), "one switch for both")
        keepScreenshot(named: "home-hidden")
    }

    @MainActor
    private func openTicket(_ ticker: String, in app: XCUIApplication) {
        app.buttons["Trade"].firstMatch.tap()
        let search = app.textFields["picker.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("\(ticker)-USD")
        XCTAssertTrue(app.buttons["picker.market.\(ticker)"].waitUntilSettled())
        app.buttons["picker.market.\(ticker)"].tap()
        XCTAssertTrue(app.buttons["ticket.leverage"].waitUntilSettled())
    }

    @MainActor
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-home-state", "standard"] + extra
        app.launch()
        XCTAssertTrue(app.buttons["home.action.trade"].waitForExistence(timeout: 10))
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
