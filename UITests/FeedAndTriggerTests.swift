import XCTest

/// Triggers on the mark, the Stale and feed error states with writes off, and the Close keypad.
final class FeedAndTriggerTests: XCTestCase {
    /// On its own screen the position turns into its ending, and Done leaves to the list, which has it in History.
    @MainActor
    func testTakeProfitClosesSOL() {
        let app = launch(extra: ["-fixture-move", "SOL=201", "-fixture-after", "15"])
        app.buttons["Positions"].tap()
        app.buttons["positions.row.SOL"].tap()
        XCTAssertTrue(app.staticTexts["SOL take profit filled"].waitForExistence(timeout: 25))
        XCTAssertFalse(app.buttons["Back"].exists)
        XCTAssertFalse(app.buttons["banner"].exists)
        keepScreenshot(named: "positions-closed-by-take-profit")
        app.buttons["closed.done"].tap()
        XCTAssertTrue(app.buttons["positions.row.DOGE"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["positions.row.SOL"].exists)
        keepScreenshot(named: "positions-after-take-profit")
    }

    @MainActor
    func testDOGEIsLiquidated() {
        let app = launch(extra: ["-fixture-move", "DOGE=0.2100", "-fixture-after", "15"])
        app.buttons["Positions"].tap()
        app.buttons["positions.row.DOGE"].tap()
        XCTAssertTrue(app.staticTexts["DOGE long liquidated"].waitForExistence(timeout: 25))
        XCTAssertTrue(app.staticTexts["Your other funds were not affected."].exists)
        keepScreenshot(named: "positions-liquidated")
    }

    /// A resting limit fills while another position's Close sheet is open: the news stands over the sheet.
    @MainActor
    func testAFilledLimitShowsOverASheet() {
        let app = launch(extra: ["-fixture-move", "SOL=179", "-fixture-after", "45"])
        app.buttons["home.action.trade"].tap()
        app.buttons["picker.market.SOL"].tap()
        app.buttons["ticket.kind.Limit"].tap()
        for digit in "180" { app.buttons[String(digit)].tap() }
        app.buttons["ticket.amount"].tap()
        for digit in "70" { app.buttons[String(digit)].tap() }
        app.buttons["ticket.review"].tap()
        app.buttons["review.confirm"].tap()
        XCTAssertTrue(app.buttons["result.done"].waitForExistence(timeout: 10))
        app.buttons["result.done"].tap()
        app.buttons["positions.row.ETH"].tap()
        app.buttons["position.close"].tap()
        XCTAssertTrue(app.buttons["close.confirm"].waitForExistence(timeout: 5))
        let notice = app.buttons["notice.over"]
        XCTAssertTrue(notice.waitForExistence(timeout: 60))
        XCTAssertTrue(notice.label.contains("filled at $180.00"), notice.label)
        XCTAssertTrue(app.buttons["close.confirm"].exists)
        keepScreenshot(named: "notice-limit-over-sheet")
    }

    /// Over an open sheet the news stands at the top, takes nothing from it, and a tap lets it go.
    @MainActor
    func testALiquidationShowsOverASheet() {
        let app = launch(extra: ["-fixture-move", "DOGE=0.2100", "-fixture-after", "14"])
        app.buttons["Positions"].tap()
        app.buttons["positions.row.SOL"].tap()
        app.buttons["position.close"].tap()
        XCTAssertTrue(app.buttons["close.confirm"].waitForExistence(timeout: 5))
        let notice = app.buttons["notice.over"]
        XCTAssertTrue(notice.waitForExistence(timeout: 25))
        XCTAssertTrue(notice.label.hasPrefix("DOGE long liquidated at $0.2118."))
        XCTAssertFalse(app.buttons["banner.event"].exists)
        keepScreenshot(named: "notice-over-sheet")
        app.buttons["close.chip.100%"].tap()
        XCTAssertEqual(app.buttons["close.confirm"].label, "Close 100%")
        notice.tap()
        XCTAssertTrue(notice.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["close.confirm"].exists)
    }

    @MainActor
    func testStaleTurnsWritesOff() {
        let app = launch(extra: ["-feed", "stale"])
        app.buttons["Positions"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["feed.stale"].waitForExistence(timeout: 5))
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
        app.launch()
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
