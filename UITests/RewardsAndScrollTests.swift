import XCTest

/// Rewards paid by an open, the top scroll edge of each screen that scrolls under the clock, and Add margin filmed.
final class RewardsAndScrollTests: XCTestCase {
    /// XRP $70 at 5X: $1,950.14 less $70.18, plus the $5.00 reward. The card reads "Paid", keeps its size and stays.
    @MainActor
    func testOpeningXRPPaysItsReward() {
        let app = launch()
        let card = app.buttons["home.reward.XRP"]
        let next = app.buttons["home.reward.JUP"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        XCTAssertEqual(card.label, "+5 USDC, Trade XRP")
        let nextBefore = next.frame.minX

        app.buttons["home.action.trade"].tap()
        let search = app.textFields["picker.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("XRP")
        app.buttons["picker.market.XRP"].tap()
        XCTAssertTrue(app.buttons["ticket.review"].waitForExistence(timeout: 5))
        for digit in "70" { app.buttons[String(digit)].tap() }
        app.buttons["ticket.leverage"].tap()
        XCTAssertTrue(app.buttons["leverage.chip.5X"].waitForExistence(timeout: 5))
        app.buttons["leverage.chip.5X"].tap()
        app.buttons["leverage.done"].tap()
        app.buttons["ticket.review"].tap()
        app.buttons["review.confirm"].tap()
        XCTAssertTrue(app.buttons["result.done"].waitForExistence(timeout: 10))
        app.buttons["result.done"].waitUntilSettled()
        app.buttons["result.done"].tap()
        // Done goes to Positions, where the new one lives.
        XCTAssertTrue(app.buttons["positions.row.XRP"].waitForExistence(timeout: 5))
        app.buttons["Home"].waitUntilSettled()
        app.buttons["Home"].tap()

        XCTAssertTrue(app.staticTexts["Total equity, $2,296.57"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["home.available"].label, "$1,884.96 available")
        XCTAssertEqual(card.label, "+5 USDC, XRP, Paid")
        XCTAssertEqual(next.frame.minX, nextBefore, accuracy: 0.5)
        keepScreenshot(named: "home-reward-paid")

        // A paid card still opens its market.
        card.tap()
        XCTAssertTrue(app.buttons["market.long"].waitForExistence(timeout: 5))
        XCTAssertTrue(rewardRow(in: app).waitForExistence(timeout: 5))
        app.buttons["Back"].firstMatch.tap()
        XCTAssertTrue(card.waitForExistence(timeout: 5))

        app.buttons["Wallet"].tap()
        XCTAssertTrue(app.staticTexts["wallet.available"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["wallet.available"].label, "Available, $1,884.96")
        XCTAssertTrue(rewardRow(in: app).waitForExistence(timeout: 5))
        keepScreenshot(named: "wallet-reward-paid")
        app.buttons["Positions"].tap()
        XCTAssertTrue(app.buttons["positions.row.XRP"].waitForExistence(timeout: 5))
        XCTAssertTrue(rewardRow(in: app).waitForExistence(timeout: 5))
        keepScreenshot(named: "positions-reward-history")
    }

    /// A market row half under the small title fades into it instead of being cut.
    @MainActor
    func testMarketRowsFadeUnderTheTitle() {
        let app = launch()
        app.buttons["Markets"].tap()
        let first = app.buttons["markets.market.BTC"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        // The large title starts 8 pt under the status bar; the small one's band ends about 60 pt under it.
        let edge = app.staticTexts["Markets"].firstMatch.frame.minY - 8 + 52
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'markets.market.'"))
        func isHalfUnder() -> Bool {
            rows.allElementsBoundByIndex.contains { abs($0.frame.midY - edge) < 12 }
        }
        app.swipeUp(velocity: .slow)
        var drags = 0
        while !isHalfUnder(), drags < 10 {
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
            start.press(
                forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -26)), withVelocity: .slow,
                thenHoldForDuration: 0.3)
            drags += 1
        }
        XCTAssertTrue(isHalfUnder())
        keepScreenshot(named: "markets-row-under-title")
    }

    /// Markets, Positions and Wallet start at the same height, on the margin, and Home's first line with them.
    @MainActor
    func testTitlesShareOneHeight() {
        let app = launch()
        let balance = app.staticTexts["Total equity (USDC)"]
        XCTAssertTrue(balance.waitForExistence(timeout: 5))
        let top = balance.frame.minY
        for name in ["Markets", "Positions", "Wallet"] {
            app.buttons[name].tap()
            let title = app.staticTexts[name].firstMatch
            XCTAssertTrue(title.waitForExistence(timeout: 5), name)
            XCTAssertEqual(title.frame.minX, 16, accuracy: 1, name)
            XCTAssertEqual(title.frame.minY, top, accuracy: 6, name)
            keepScreenshot(named: "title-\(name.lowercased())")
        }
    }

    /// Content that has scrolled under the status bar fades out behind the clock.
    @MainActor
    func testContentFadesUnderTheStatusBar() {
        let app = launch()
        app.buttons["Positions"].tap()
        XCTAssertTrue(app.buttons["positions.row.SOL"].waitForExistence(timeout: 5))
        app.swipeUp(velocity: .slow)
        keepScreenshot(named: "positions-scrolled")
        app.buttons["Wallet"].tap()
        XCTAssertTrue(app.buttons["wallet.send"].waitForExistence(timeout: 5))
        app.swipeUp(velocity: .slow)
        keepScreenshot(named: "wallet-scrolled")
        app.buttons["Markets"].tap()
        XCTAssertTrue(app.buttons["markets.market.SOL"].waitForExistence(timeout: 5))
        app.buttons["markets.market.SOL"].tap()
        XCTAssertTrue(app.buttons["market.long"].waitForExistence(timeout: 5))
        app.swipeUp(velocity: .slow)
        keepScreenshot(named: "market-detail-scrolled")
        app.buttons["Back"].firstMatch.tap()
        XCTAssertTrue(app.buttons["markets.market.SOL"].waitForExistence(timeout: 5))
        app.swipeUp(velocity: .slow)
        keepScreenshot(named: "markets-scrolled")
    }

    @MainActor
    func testPositionDetailFadesUnderTheStatusBar() {
        let app = launch()
        app.buttons["Positions"].tap()
        app.buttons["positions.row.SOL"].tap()
        XCTAssertTrue(app.buttons["position.close"].waitForExistence(timeout: 5))
        app.swipeUp(velocity: .slow)
        keepScreenshot(named: "position-detail-scrolled")
    }

    /// Add margin from Danger to Safe, at a pace that can be watched: CI records the Simulator while this runs, to see
    /// the change to the result and the figure's step. The sheet keeps one height: Add is where it was after a chip.
    @MainActor
    func testAddMarginFromDangerToSafe() {
        let app = launch(state: "danger")
        app.buttons["Positions"].tap()
        app.buttons["positions.row.DOGE"].tap()
        XCTAssertTrue(app.buttons["position.addMargin"].waitForExistence(timeout: 5))
        app.buttons["position.addMargin"].tap()
        let chip = app.buttons["addMargin.chip.Reach Safe"]
        XCTAssertTrue(chip.waitForExistence(timeout: 5))
        sleep(1)
        let confirm = app.buttons["addMargin.confirm"]
        let place = confirm.frame.minY
        chip.tap()
        sleep(1)
        XCTAssertEqual(confirm.frame.minY, place, accuracy: 0.5)
        confirm.tap()
        XCTAssertTrue(app.staticTexts["addMargin.result"].waitForExistence(timeout: 5))
        XCTAssertEqual(
            app.descendants(matching: .any)["addMargin.change"].label, "1.5% to 10.8% to liquidation, Safe")
        sleep(2)
        keepScreenshot(named: "position-add-margin-safe-added")
        app.buttons["addMargin.done"].tap()
        XCTAssertTrue(app.buttons["position.close"].waitForExistence(timeout: 5))
    }

    // MARK: Helpers

    @MainActor
    private func rewardRow(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@", "Reward", "+$5.00")).firstMatch
    }

    @MainActor
    private func launch(state: String = "standard") -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-home-state", state]
        app.launchOffline()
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
