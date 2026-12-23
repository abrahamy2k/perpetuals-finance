import XCTest

/// The largest text size on every screen with amounts: each amount stays whole on its own line, inside the screen.
final class LargeTextTests: XCTestCase {
    @MainActor
    func testPositionsAtAccessibility5() {
        let app = launch()
        app.buttons["Positions"].tap()
        let sol = app.buttons["positions.row.SOL"]
        XCTAssertTrue(sol.waitForExistence(timeout: 5))
        expectInside(sol, app)
        keepScreenshot(named: "positions-ax5")
        scroll(to: sol, in: app)
        sol.tap()
        let card = app.descendants(matching: .any)["position.card"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        expectInside(card, app)
        keepScreenshot(named: "position-detail-ax5")
        app.buttons["Back"].firstMatch.tap()

        // A row wider than the screen would push the whole column out, and its title with it.
        let history = app.staticTexts["History"]
        XCTAssertTrue(history.waitForExistence(timeout: 5))
        expectInside(history, app)
        scroll(to: history, in: app)
        app.swipeUp(velocity: .slow)
        keepScreenshot(named: "positions-history-ax5")
    }

    @MainActor
    func testTicketAndReviewAtAccessibility5() {
        let app = launch()
        app.buttons["home.action.trade"].tap()
        XCTAssertTrue(app.buttons["picker.market.SOL"].waitForExistence(timeout: 5))
        app.buttons["picker.market.SOL"].tap()
        XCTAssertTrue(app.buttons["ticket.review"].waitForExistence(timeout: 5))
        for digit in "1000" { app.buttons[String(digit)].tap() }
        expectInside(app.buttons["ticket.amount"], app)
        expectInside(app.buttons["ticket.switch"], app)
        keepScreenshot(named: "trade-ticket-ax5")
        // The card of Leverage takes the height of its words, so none is cut.
        app.buttons["ticket.leverage"].tap()
        let leverage = app.descendants(matching: .any)["leverage.card"]
        XCTAssertTrue(leverage.waitForExistence(timeout: 5))
        expectInside(leverage, app)
        keepScreenshot(named: "trade-leverage-ax5")
        app.buttons["leverage.done"].tap()
        XCTAssertTrue(app.buttons["ticket.review"].waitUntilSettled())
        app.buttons["ticket.review"].tap()
        let card = app.descendants(matching: .any)["review.card"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        expectInside(card, app)
        XCTAssertTrue(app.buttons["review.confirm"].waitUntilSettled())
        keepScreenshot(named: "trade-review-ax5")
    }

    @MainActor
    func testSendAndWalletAtAccessibility5() {
        let app = launch()
        app.buttons["home.action.send"].tap()
        XCTAssertTrue(app.staticTexts["send.available"].waitForExistence(timeout: 5))
        for digit in "250" { app.buttons[String(digit)].tap() }
        expectInside(app.staticTexts["send.available"], app)
        XCTAssertTrue(app.buttons["Continue"].isHittable)
        keepScreenshot(named: "send-amount-ax5")
        app.buttons["Continue"].tap()
        let field =
            app.textViews["send.address"].exists ? app.textViews["send.address"] : app.textFields["send.address"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("0x8f3C5a1b2c3d4e5f6a7b8c9d0e1f2a3b4c5dA91e\n")
        app.buttons["Continue"].tap()
        let submit = app.buttons["send.submit"]
        XCTAssertTrue(submit.waitForExistence(timeout: 5))
        XCTAssertTrue(submit.waitUntilSettled())
        keepScreenshot(named: "send-review-ax5")
        app.buttons["Close"].firstMatch.tap()

        let wallet = app.buttons["Wallet"]
        XCTAssertTrue(wallet.waitForExistence(timeout: 5))
        XCTAssertTrue(wallet.waitUntilSettled())
        wallet.tap()
        let available = app.staticTexts["wallet.available"]
        XCTAssertTrue(available.waitForExistence(timeout: 5))
        expectInside(available, app)
        keepScreenshot(named: "wallet-ax5")
        let activity = app.staticTexts["USDC activity"]
        scroll(to: activity, in: app)
        app.swipeUp(velocity: .slow)
        keepScreenshot(named: "wallet-activity-ax5")
    }

    // MARK: Helpers

    /// Whole between the screen's sides.
    @MainActor
    private func expectInside(_ element: XCUIElement, _ app: XCUIApplication, line: UInt = #line) {
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThanOrEqual(element.frame.minX, window.minX, line: line)
        XCTAssertLessThanOrEqual(element.frame.maxX, window.maxX, line: line)
    }

    /// Scrolls until the element is clear of the dock, then waits for the page to rest.
    @MainActor
    private func scroll(to element: XCUIElement, in app: XCUIApplication) {
        let fold = app.windows.firstMatch.frame.maxY - 140
        var swipes = 0
        while element.frame.maxY > fold, swipes < 8 {
            app.swipeUp(velocity: .slow)
            swipes += 1
        }
        element.waitUntilSettled()
    }

    @MainActor
    private func launch() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "-home-state", "standard",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
        ]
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
