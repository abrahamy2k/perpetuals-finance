import XCTest

/// Triggers on the mark, the Stale and feed error states with writes off, and the Close keypad.
final class FeedAndTriggerTests: XCTestCase {
    @MainActor
    func testTakeProfitClosesSOL() {
        let app = launch(extra: ["-mark", "SOL=201"])
        openWhatEnded(app)
        XCTAssertTrue(app.staticTexts["SOL take profit filled"].appears(within: 5))
        XCTAssertEqual(app.descendants(matching: .any)["ending.figure"].label, "+$34.63, result after fees")
        keepScreenshot(named: "positions-closed-by-take-profit")
        app.buttons["closed.done"].tap()
        app.buttons["Positions"].tap()
        XCTAssertTrue(app.buttons["positions.row.ETH"].appears(within: 5))
        XCTAssertFalse(app.buttons["positions.row.SOL"].exists)
    }

    @MainActor
    func testDOGEIsLiquidated() {
        let app = launch(extra: ["-mark", "DOGE=0.2100"])
        openWhatEnded(app)
        XCTAssertTrue(app.staticTexts["DOGE long liquidated"].appears(within: 5))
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
            XCTAssertTrue(banner.firstMatch.appears(within: 5), tab)
            XCTAssertEqual(banner.count, 1, tab)
        }
        keepScreenshot(named: "positions-stale")
        app.buttons["positions.row.SOL"].tap()
        XCTAssertTrue(app.buttons["position.close"].appears(within: 5))
        XCTAssertFalse(app.buttons["position.close"].isEnabled)
        XCTAssertFalse(app.buttons["position.addMargin"].isEnabled)
        keepScreenshot(named: "positions-detail-stale")
        app.buttons["Back"].tap()
        app.buttons["Markets"].tap()
        app.buttons["markets.market.SOL"].tap()
        XCTAssertTrue(app.buttons["market.long"].appears(within: 5))
        XCTAssertFalse(app.buttons["market.long"].isEnabled)
        keepScreenshot(named: "markets-detail-stale")
    }

    @MainActor
    func testFeedErrorThenTryAgain() {
        let app = launch(extra: ["-feed", "error"])
        app.buttons["Markets"].tap()
        let retry = app.buttons["feed.retry"]
        XCTAssertTrue(retry.appears(within: 5))
        keepScreenshot(named: "markets-feed-error")
        retry.tap()
        XCTAssertTrue(app.buttons["markets.market.BTC"].appears(within: 5))
    }

    @MainActor
    func testCloseKeypadTypesASize() {
        let app = launch()
        app.buttons["Positions"].tap()
        app.buttons["positions.row.SOL"].tap()
        app.buttons["position.close"].tap()
        XCTAssertTrue(app.buttons["close.confirm"].appears(within: 5))
        for digit in "100" { app.buttons["close.key.\(digit)"].tap() }
        XCTAssertEqual(app.buttons["close.confirm"].label, "Close 29%")
        keepScreenshot(named: "positions-close-typed")
        for _ in 0..<3 { app.buttons["Delete"].tap() }
        for digit in "320" { app.buttons["close.key.\(digit)"].tap() }
        XCTAssertFalse(app.buttons["close.confirm"].isEnabled)
    }

    /// Home tells what ended while nobody was looking, and leads to it.
    @MainActor
    private func openWhatEnded(_ app: XCUIApplication) {
        let line = app.descendants(matching: .any)["home.awayLine"]
        XCTAssertTrue(line.appears(within: 5))
        line.buttons["View"].tap()
    }

    @MainActor
    private func launch(extra: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-home-state", "standard"] + extra
        app.launchOffline()
        XCTAssertTrue(app.buttons["home.action.trade"].appears(within: 10))
        return app
    }

    @MainActor
    private func element(containing text: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }
}
