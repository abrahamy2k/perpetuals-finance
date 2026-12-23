import XCTest

/// The Caution line on Home, Add margin chips and write states, the Close money line,
/// the second position notice, banners and the Wallet reserve.
final class AddMarginCloseAndNoticesTests: XCTestCase {
    @MainActor
    func testHomeCautionLineOpensThePosition() {
        let app = launch()
        XCTAssertTrue(app.staticTexts["home.available"].exists)
        XCTAssertEqual(app.staticTexts["home.available"].label, "$1,950.14 available")
        let line = app.descendants(matching: .any)["home.safetyLine"]
        XCTAssertTrue(line.exists)
        XCTAssertEqual(
            app.descendants(matching: .any)["home.safetyLine.text"].label,
            "Caution, under 5% to liquidation. DOGE long, 4.3% to liquidation.")
        let view = line.buttons["View DOGE"]
        XCTAssertTrue(view.exists)
        keepScreenshot(named: "home-caution-line")
        // Near the corner of the 44 pt target, off the text.
        view.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.15)).tap()
        XCTAssertTrue(app.buttons["position.addMargin"].waitForExistence(timeout: 5))
        XCTAssertTrue(element(containing: "Caution, under 5% to liquidation", in: app).exists)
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
        // Near the capsule's edge, off the text: the whole chip answers, not only its label.
        chip.coordinate(withNormalizedOffset: CGVector(dx: 0.06, dy: 0.5)).tap()
        XCTAssertEqual(app.buttons["addMargin.confirm"].label, "Add $50")
        XCTAssertEqual(
            app.staticTexts["addMargin.safeRule"].label, "Safe needs at least 5.5% to liquidation and under 45% lost")
        keepScreenshot(named: "positions-add-margin-reach-safe")
        app.buttons["addMargin.confirm"].tap()
        // The sheet shows the Added result with the room coming back.
        let result = app.staticTexts["addMargin.result"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertEqual(
            result.label, "Margin added. $50.00 added. Liquidation now $0.2060. PnL in dollars stays the same.")
        XCTAssertEqual(app.descendants(matching: .any)["addMargin.change"].label, "4.3% to 6.9% to liquidation, Safe")
        XCTAssertTrue(app.descendants(matching: .any)["Liquidation price, $0.2118 to $0.2060"].exists)
        // The figure steps 620 to 860 ms after the result appears: capture it settled.
        sleep(1)
        keepScreenshot(named: "positions-add-margin-added-result")
        app.buttons["addMargin.done"].tap()
        XCTAssertTrue(element(containing: "Long 8X", in: app).waitForExistence(timeout: 5))
    }

    @MainActor
    func testAddMarginRejectedThenRetry() {
        let app = launch(["-order-answer", "rejected"])
        openDOGE(app)
        app.buttons["position.addMargin"].tap()
        app.buttons["addMargin.chip.Reach Safe"].tap()
        app.buttons["addMargin.confirm"].tap()
        XCTAssertTrue(app.staticTexts["addMargin.writeLine"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["addMargin.writeLine"].label, "Not added. Nothing was charged.")
        keepScreenshot(named: "positions-add-margin-rejected")
        app.buttons["addMargin.confirm"].tap()
        XCTAssertTrue(app.staticTexts["addMargin.result"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testCloseShowsMoneyBackAndUnknown() {
        let app = launch(["-order-answer", "unknown"])
        app.buttons["Positions"].tap()
        app.buttons["positions.row.SOL"].tap()
        app.buttons["position.close"].tap()
        // The amount group is combined for VoiceOver, so the line is found by its own text.
        let back = app.staticTexts["Back to available $39.33"]
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        keepScreenshot(named: "positions-close-back-to-available")
        app.buttons["close.confirm"].tap()
        XCTAssertTrue(app.staticTexts["close.writeLine"].firstMatch.waitForExistence(timeout: 5))
        keepScreenshot(named: "positions-close-unknown")
        // The demo resolves an unknown write after 12 s by default.
        let banner = app.buttons["banner"]
        XCTAssertTrue(banner.waitForExistence(timeout: 20))
        XCTAssertTrue(banner.label.hasPrefix("Closed 50% after a delay."), banner.label)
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
        let notice = app.staticTexts["ticket.secondPosition"]
        XCTAssertTrue(notice.waitForExistence(timeout: 5))
        XCTAssertEqual(notice.label, "This opens a second SOL long.")
        keepScreenshot(named: "trade-ticket-second-position")
    }

    @MainActor
    func testLimitReservesInWallet() {
        let app = launch()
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
        app.buttons["Wallet"].tap()
        XCTAssertTrue(element(containing: "Reserved for orders", in: app).waitForExistence(timeout: 5))
        keepScreenshot(named: "wallet-reserved-for-orders")
    }

    /// Danger DOGE at $0.2150. Reach Safe first, Leave Danger second, none selected on open;
    /// the card keeps the phrase whole and the State row keeps Caution's threshold.
    @MainActor
    func testDangerChipsOrderAndPreview() {
        let app = launch(["-home-state", "danger"])
        app.buttons["Positions"].tap()
        app.buttons["positions.row.DOGE"].tap()
        XCTAssertTrue(app.buttons["position.addMargin"].waitForExistence(timeout: 5))
        app.buttons["position.addMargin"].tap()
        let reachSafe = app.buttons["addMargin.chip.Reach Safe"]
        let leaveDanger = app.buttons["addMargin.chip.Leave Danger"]
        XCTAssertTrue(reachSafe.waitForExistence(timeout: 5))
        XCTAssertEqual(reachSafe.label, "Reach Safe $171")
        XCTAssertEqual(leaveDanger.label, "Leave Danger $27")
        XCTAssertLessThan(reachSafe.frame.minX, leaveDanger.frame.minX)
        XCTAssertFalse(reachSafe.isSelected)
        XCTAssertFalse(leaveDanger.isSelected)
        keepScreenshot(named: "position-add-margin-danger-chips")
        leaveDanger.tap()
        let card = app.descendants(matching: .any)["addMargin.card"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        XCTAssertEqual(
            card.label,
            "2.9% to liquidation. Liquidation price $0.2087. Caution, under 5% to liquidation. Before, 1.5%.")
        XCTAssertTrue(element(containing: "Danger \u{2192} Caution \u{00B7} under 5%", in: app).exists)
        XCTAssertFalse(app.staticTexts["addMargin.safeRule"].exists)
        XCTAssertTrue(app.buttons["addMargin.confirm"].isHittable)
        keepScreenshot(named: "position-add-margin-leave-danger")
        app.buttons["addMargin.confirm"].tap()
        let result = app.staticTexts["addMargin.result"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertEqual(
            result.label, "Margin added. $27.00 added. Liquidation now $0.2087. PnL in dollars stays the same.")
        XCTAssertEqual(
            app.descendants(matching: .any)["addMargin.change"].label,
            "1.5% to 2.9% to liquidation, Caution, under 5% to liquidation")
        // The figure steps 620 to 860 ms after the result appears: capture it settled.
        sleep(1)
        keepScreenshot(named: "position-add-margin-added")
    }

    /// Back returns to the screen the person came from.
    @MainActor
    func testBackReturnsToWhereThePersonCameFrom() {
        let app = launch()
        let line = app.descendants(matching: .any)["home.safetyLine"]
        XCTAssertTrue(line.waitForExistence(timeout: 5))
        line.buttons["View DOGE"].tap()
        XCTAssertTrue(app.buttons["position.addMargin"].waitForExistence(timeout: 5))
        app.buttons["Back"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["home.safetyLine"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["home.available"].exists)
        keepScreenshot(named: "nav-home-to-position-back")
        app.buttons["Positions"].tap()
        app.buttons["positions.row.DOGE"].tap()
        XCTAssertTrue(app.buttons["position.addMargin"].waitForExistence(timeout: 5))
        app.buttons["Back"].firstMatch.tap()
        XCTAssertTrue(app.buttons["positions.row.DOGE"].waitForExistence(timeout: 5))
    }

    /// The confirmation sits at the bottom, above the dock, and covers no heading.
    @MainActor
    func testBannerSitsAboveTheDock() {
        let app = launch()
        app.buttons["Wallet"].tap()
        app.buttons["wallet.addFunds"].tap()
        app.buttons["$500"].tap()
        app.buttons["addFunds.confirm"].tap()
        let banner = app.buttons["banner"]
        XCTAssertTrue(banner.waitForExistence(timeout: 10))
        let dock = app.buttons["Wallet"]
        XCTAssertLessThan(banner.frame.maxY, dock.frame.minY)
        XCTAssertGreaterThan(banner.frame.minY, app.windows.firstMatch.frame.midY)
        keepScreenshot(named: "wallet-addfunds-banner")
    }

    /// On a position the banner floats above the pinned Add margin and Close row, which stays put.
    @MainActor
    func testBannerOnPositionKeepsTheActionsStill() {
        let app = launch()
        app.buttons["Positions"].tap()
        app.buttons["positions.row.SOL"].tap()
        let close = app.buttons["position.close"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        let before = close.frame
        close.tap()
        app.buttons["close.confirm"].tap()
        let banner = app.buttons["banner"]
        XCTAssertTrue(banner.waitForExistence(timeout: 10))
        XCTAssertEqual(close.frame, before)
        XCTAssertLessThan(banner.frame.maxY, close.frame.minY)
        keepScreenshot(named: "position-closed-part-banner")
    }

    /// Two open SOL longs read the count.
    @MainActor
    func testThirdPositionNoticeCounts() {
        let app = launch()
        app.buttons["home.action.trade"].tap()
        app.buttons["picker.market.SOL"].tap()
        for digit in "50" { app.buttons[String(digit)].tap() }
        app.buttons["ticket.review"].tap()
        app.buttons["review.confirm"].tap()
        XCTAssertTrue(app.buttons["result.done"].waitForExistence(timeout: 10))
        app.buttons["result.done"].waitUntilSettled()
        app.buttons["result.done"].tap()
        XCTAssertTrue(app.buttons["dock.trade"].waitForExistence(timeout: 5))
        app.buttons["dock.trade"].waitUntilSettled()
        app.buttons["dock.trade"].tap()
        app.buttons["picker.market.SOL"].tap()
        let notice = app.staticTexts["ticket.secondPosition"]
        XCTAssertTrue(notice.waitForExistence(timeout: 5))
        XCTAssertEqual(notice.label, "You have 2 SOL longs. This opens another.")
        keepScreenshot(named: "trade-ticket-third-position")
    }

    /// More than the size allows: the line says the most that fits and why.
    @MainActor
    func testAddMarginAboveSizeSaysWhy() {
        let app = launch()
        app.buttons["Positions"].tap()
        app.buttons["positions.row.SOL"].tap()
        app.buttons["position.addMargin"].tap()
        for digit in "300" { app.buttons["addMargin.key.\(digit)"].tap() }
        let message = app.staticTexts["addMargin.message"]
        XCTAssertTrue(message.waitForExistence(timeout: 5))
        XCTAssertEqual(message.label, "You can add up to $280.00.")
        XCTAssertFalse(app.buttons["addMargin.confirm"].isEnabled)
        keepScreenshot(named: "position-add-margin-above-size")
    }

    /// Above available the button adds funds, over the same sheet, and the amount is still there afterwards.
    @MainActor
    func testAddMarginOffersFunds() {
        let app = launch()
        app.buttons["home.action.trade"].tap()
        app.buttons["picker.market.SOL"].tap()
        for digit in "1500" { app.buttons[String(digit)].tap() }
        app.buttons["ticket.review"].tap()
        app.buttons["review.confirm"].tap()
        XCTAssertTrue(app.buttons["result.done"].waitForExistence(timeout: 10))
        app.buttons["result.done"].waitUntilSettled()
        app.buttons["result.done"].tap()
        XCTAssertTrue(app.buttons["dock.trade"].waitForExistence(timeout: 5))
        openDOGE(app)
        app.buttons["position.addMargin"].tap()
        for digit in "600" { app.buttons["addMargin.key.\(digit)"].tap() }
        XCTAssertEqual(app.staticTexts["addMargin.message"].label, "More than you have available.")
        XCTAssertEqual(app.buttons["addMargin.confirm"].label, "Add funds")
        keepScreenshot(named: "position-add-margin-needs-funds")
        app.buttons["addMargin.confirm"].tap()
        XCTAssertTrue(app.buttons["$500"].waitForExistence(timeout: 5))
        app.buttons["$500"].tap()
        app.buttons["addFunds.confirm"].tap()
        XCTAssertTrue(app.buttons["addFunds.confirm"].waitForNonExistence(timeout: 10))
        XCTAssertEqual(app.buttons["addMargin.confirm"].label, "Add $600")
        XCTAssertTrue(app.buttons["addMargin.confirm"].isEnabled)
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
