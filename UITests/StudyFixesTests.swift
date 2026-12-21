import XCTest

/// Brief 17: the Caution line on Home, Add margin chips and write states, the Close money line,
/// the second position notice, banners and the Wallet reserve.
final class StudyFixesTests: XCTestCase {
    @MainActor
    func testHomeCautionLineOpensThePosition() {
        let app = launch()
        XCTAssertTrue(app.staticTexts["home.available"].exists)
        XCTAssertEqual(app.staticTexts["home.available"].label, "$1,950.14 available")
        let line = app.descendants(matching: .any)["home.safetyLine"]
        XCTAssertTrue(line.exists)
        XCTAssertEqual(
            app.descendants(matching: .any)["home.safetyLine.text"].label, "Caution. DOGE 4.3% to liquidation")
        let view = line.buttons["View"]
        XCTAssertTrue(view.exists)
        keepScreenshot(named: "home-caution-line")
        view.tap()
        XCTAssertTrue(app.buttons["position.addMargin"].waitForExistence(timeout: 5))
        XCTAssertTrue(element(containing: "Caution \u{00B7} under 5% to liquidation", in: app).exists)
        keepScreenshot(named: "positions-detail-caution-label")
    }

    @MainActor
    func testAddMarginChipAndBanner() {
        let app = launch()
        openDOGE(app)
        app.buttons["position.addMargin"].tap()
        let chip = app.buttons["addMargin.chip.Reach Safe"]
        XCTAssertTrue(chip.waitForExistence(timeout: 5))
        XCTAssertEqual(chip.label, "Reach Safe $50")
        chip.tap()
        XCTAssertEqual(app.buttons["addMargin.confirm"].label, "Add $50")
        keepScreenshot(named: "positions-add-margin-reach-safe")
        app.buttons["addMargin.confirm"].tap()
        let banner = app.buttons["banner"]
        XCTAssertTrue(banner.waitForExistence(timeout: 5))
        XCTAssertEqual(
            banner.label, "$50.00 added. Liquidation now $0.2060. Return is now measured on $250.00 of margin.")
        XCTAssertTrue(element(containing: "Long 8X", in: app).exists)
        keepScreenshot(named: "positions-after-add-margin-banner")
    }

    @MainActor
    func testAddMarginRejectedThenRetry() {
        let app = launch(["-order-answer", "rejected"])
        openDOGE(app)
        app.buttons["position.addMargin"].tap()
        app.buttons["addMargin.chip.Reach Safe"].tap()
        app.buttons["addMargin.confirm"].tap()
        XCTAssertTrue(app.staticTexts["addMargin.writeLine"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["addMargin.writeLine"].label, "Not added. Nothing was charged. Try again.")
        keepScreenshot(named: "positions-add-margin-rejected")
        app.buttons["addMargin.confirm"].tap()
        XCTAssertTrue(app.buttons["banner"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testCloseShowsMoneyBackAndUnknown() {
        let app = launch(["-order-answer", "unknown"])
        app.buttons["Positions"].tap()
        app.buttons["positions.row.SOL"].tap()
        app.buttons["position.close"].tap()
        let back = app.staticTexts["close.backToAvailable"]
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        XCTAssertEqual(back.label, "Back to available $39.33")
        keepScreenshot(named: "positions-close-back-to-available")
        app.buttons["close.confirm"].tap()
        XCTAssertTrue(app.staticTexts["close.writeLine"].waitForExistence(timeout: 5))
        keepScreenshot(named: "positions-close-unknown")
        let banner = app.buttons["banner"]
        XCTAssertTrue(banner.waitForExistence(timeout: 10))
        XCTAssertTrue(banner.label.hasPrefix("Closed 50%."))
    }

    @MainActor
    func testPositionRowShortLabelAndStackIcon() {
        let app = launch()
        XCTAssertTrue(app.buttons["Positions"].exists)
        app.buttons["Positions"].tap()
        let row = app.buttons["positions.row.DOGE"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        // The row shows the short label; VoiceOver reads the full one.
        XCTAssertTrue(row.label.contains("4.3%"))
        XCTAssertTrue(row.label.contains("at $0.2118"))
        XCTAssertTrue(row.label.contains("Caution \u{00B7} under 5% to liquidation"))
        keepScreenshot(named: "positions-row-short-label")
    }

    @MainActor
    func testSecondPositionNotice() {
        let app = launch()
        app.buttons["home.action.trade"].tap()
        app.buttons["picker.market.SOL"].tap()
        app.buttons["market.long"].tap()
        let notice = app.staticTexts["ticket.secondPosition"]
        XCTAssertTrue(notice.waitForExistence(timeout: 5))
        XCTAssertEqual(notice.label, "You already have a SOL long. This opens a second position.")
        keepScreenshot(named: "trade-ticket-second-position")
    }

    @MainActor
    func testLimitReservesInWallet() {
        let app = launch()
        app.buttons["home.action.trade"].tap()
        app.buttons["picker.market.SOL"].tap()
        app.buttons["market.long"].tap()
        app.buttons["ticket.kind.Limit"].tap()
        for digit in "180" { app.buttons[String(digit)].tap() }
        app.buttons["ticket.amount"].tap()
        for digit in "70" { app.buttons[String(digit)].tap() }
        app.buttons["ticket.review"].tap()
        app.buttons["review.confirm"].tap()
        XCTAssertTrue(app.buttons["result.done"].waitForExistence(timeout: 10))
        app.buttons["result.done"].tap()
        app.buttons["Wallet"].tap()
        XCTAssertTrue(element(containing: "Reserved for orders", in: app).waitForExistence(timeout: 5))
        keepScreenshot(named: "wallet-reserved-for-orders")
    }

    // MARK: Helpers

    @MainActor
    private func openDOGE(_ app: XCUIApplication) {
        app.buttons["Positions"].tap()
        app.buttons["positions.row.DOGE"].tap()
        XCTAssertTrue(app.buttons["position.addMargin"].waitForExistence(timeout: 5))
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
