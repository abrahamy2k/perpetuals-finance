import XCTest

/// Triggers on the mark, the Stale and feed error states with writes off, and the Close keypad.
final class FeedAndTriggerTests: XCTestCase {
    @MainActor
    func testTakeProfitClosesSOL() {
        let app = launch(extra: ["-mark", "SOL=201"])
        app.buttons["Positions"].tap()
        let closed = app.buttons["positions.closed.SOL"]
        XCTAssertTrue(closed.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["positions.row.SOL"].exists)
        keepScreenshot(named: "positions-closed-this-session")
        closed.tap()
        XCTAssertTrue(app.staticTexts["SOL take profit filled"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.descendants(matching: .any)["ending.figure"].label, "+$34.63, result after fees")
        keepScreenshot(named: "positions-closed-by-take-profit")
    }

    @MainActor
    func testDOGEIsLiquidated() {
        let app = launch(extra: ["-mark", "DOGE=0.2100"])
        app.buttons["Positions"].tap()
        let closed = app.buttons["positions.closed.DOGE"]
        XCTAssertTrue(closed.waitForExistence(timeout: 5))
        closed.tap()
        XCTAssertTrue(app.staticTexts["DOGE long liquidated"].waitForExistence(timeout: 5))
        XCTAssertTrue(element(containing: "$0.2118", in: app).exists)
        XCTAssertFalse(element(containing: "$0.00", in: app).exists)
        keepScreenshot(named: "positions-liquidated")
    }

    @MainActor
    func testStaleTurnsWritesOff() {
        let app = launch(extra: ["-feed", "stale"])
        app.buttons["Positions"].tap()
        // One cause, one banner, on every screen that shows prices.
        for tab in ["Home", "Markets", "Wallet", "Positions"] {
            app.buttons[tab].firstMatch.tap()
            let banner = app.descendants(matching: .any).matching(identifier: "feed.stale")
            XCTAssertTrue(banner.firstMatch.waitForExistence(timeout: 5), tab)
            XCTAssertEqual(banner.count, 1, tab)
        }
        keepScreenshot(named: "positions-stale")
        app.buttons["positions.row.SOL"].tap()
        XCTAssertTrue(app.buttons["position.close"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["position.close"].isEnabled)
        XCTAssertFalse(app.buttons["position.addMargin"].isEnabled)
        keepScreenshot(named: "positions-detail-stale")
        app.buttons["Back"].tap()
        app.buttons["Markets"].tap()
        app.buttons["markets.market.SOL"].tap()
        XCTAssertTrue(app.buttons["market.long"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["market.long"].isEnabled)
        keepScreenshot(named: "markets-detail-stale")
    }

    @MainActor
    func testFeedErrorThenTryAgain() {
        let app = launch(extra: ["-feed", "error"])
        app.buttons["Markets"].tap()
        let retry = app.buttons["feed.retry"]
        XCTAssertTrue(retry.waitForExistence(timeout: 5))
        keepScreenshot(named: "markets-feed-error")
        retry.tap()
        XCTAssertTrue(app.buttons["markets.market.BTC"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testCloseKeypadTypesASize() {
        let app = launch()
        app.buttons["Positions"].tap()
        app.buttons["positions.row.SOL"].tap()
        app.buttons["position.close"].tap()
        XCTAssertTrue(app.buttons["close.confirm"].waitForExistence(timeout: 5))
        for digit in "100" { app.buttons["close.key.\(digit)"].tap() }
        XCTAssertEqual(app.buttons["close.confirm"].label, "Close 29%")
        keepScreenshot(named: "positions-close-typed")
        for _ in 0..<3 { app.buttons["Delete"].tap() }
        for digit in "320" { app.buttons["close.key.\(digit)"].tap() }
        XCTAssertFalse(app.buttons["close.confirm"].isEnabled)
    }

    @MainActor
    private func launch(extra: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-home-state", "standard"] + extra
        app.launchOffline()
        XCTAssertTrue(app.buttons["home.action.trade"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor
    private func element(containing text: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    @MainActor
    private func keepScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
