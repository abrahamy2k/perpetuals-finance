import XCTest

/// Open sheets turn read only when prices go Stale: Review, Close, Add margin, Auto close and Send.
/// Also the price moved fixture: SOL from $187.01 to $188.00 while Review is open.
final class StaleSheetsTests: XCTestCase {
    @MainActor
    func testReviewTurnsReadOnly() {
        let app = launch(["-stale-after", "10"])
        openSOLTicket(app)
        for digit in "70" { app.buttons[String(digit)].tap() }
        app.buttons["ticket.review"].tap()
        let confirm = app.buttons["review.confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        XCTAssertTrue(confirm.isEnabled)
        expectReadOnly(confirm, app, screenshot: "stale-review")
    }

    @MainActor
    func testCloseTurnsReadOnly() {
        let app = launch(["-stale-after", "10"])
        app.buttons["Positions"].tap()
        app.buttons["positions.row.SOL"].tap()
        app.buttons["position.close"].tap()
        let confirm = app.buttons["close.confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        expectReadOnly(confirm, app, screenshot: "stale-close")
    }

    @MainActor
    func testAddMarginTurnsReadOnly() {
        let app = launch(["-stale-after", "10"])
        app.buttons["Positions"].tap()
        app.buttons["positions.row.DOGE"].tap()
        app.buttons["position.addMargin"].tap()
        for digit in "50" { app.buttons["addMargin.key.\(digit)"].tap() }
        let confirm = app.buttons["addMargin.confirm"]
        XCTAssertTrue(confirm.isEnabled)
        expectReadOnly(confirm, app, screenshot: "stale-add-margin")
    }

    @MainActor
    func testAutoCloseTurnsReadOnly() {
        let app = launch(["-stale-after", "18"])
        openSOLTicket(app)
        for digit in "70" { app.buttons[String(digit)].tap() }
        app.switches["ticket.autoClose"].tap()
        XCTAssertTrue(app.buttons["autoClose.set"].waitForExistence(timeout: 5))
        app.buttons["+50%"].tap()
        let set = app.buttons["autoClose.set"]
        XCTAssertTrue(set.isEnabled)
        expectReadOnly(set, app, screenshot: "stale-auto-close")
    }

    /// A send does not depend on prices: late ones do not stop it.
    @MainActor
    func testSendWorksWhilePricesAreDelayed() {
        let app = launch(["-stale-after", "10"])
        app.buttons["home.action.send"].tap()
        for digit in "250" { app.buttons[String(digit)].tap() }
        app.buttons["Continue"].tap()
        let field =
            app.textViews["send.address"].exists ? app.textViews["send.address"] : app.textFields["send.address"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("0x8f3C2b7E41d09A6c5B1e2F7D3a4C9e0B5d6aA91e\n")
        app.buttons["Continue"].tap()
        let submit = app.buttons["send.submit"]
        XCTAssertTrue(submit.waitForExistence(timeout: 5))
        XCTAssertFalse(submit.waitForNonExistence(timeout: 12))
        XCTAssertTrue(submit.isEnabled)
        XCTAssertFalse(app.descendants(matching: .any)["feed.writesPaused"].exists)
        submit.tap()
        XCTAssertTrue(app.descendants(matching: .any)["send.result.sent"].waitForExistence(timeout: 10))
        app.buttons["Done"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["feed.stale"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testPriceMovedFixture() {
        let app = launch(["-fixture-move", "SOL=188.00"])
        openSOLTicket(app)
        for digit in "70" { app.buttons[String(digit)].tap() }
        app.buttons["ticket.review"].tap()
        let confirm = app.buttons["review.confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Accept new price"].waitForExistence(timeout: 15))
        XCTAssertTrue(
            app.descendants(matching: .any)
                .matching(NSPredicate(format: "label CONTAINS %@", "Liquidation now at $151.34")).firstMatch
                .exists
        )
        keepScreenshot(named: "trade-review-price-moved")
    }

    /// The price passes the take profit while Review is open: nothing can be sent until it is edited.
    @MainActor
    func testATakeProfitThePricePassedStopsReview() {
        let app = launch(["-fixture-move", "SOL=191.00", "-fixture-after", "25"])
        openSOLTicket(app)
        for digit in "70" { app.buttons[String(digit)].tap() }
        app.switches["ticket.autoClose"].tap()
        XCTAssertTrue(app.buttons["autoClose.set"].waitForExistence(timeout: 5))
        for digit in "190" { app.buttons["autoClose.key.\(digit)"].tap() }
        app.buttons["autoClose.set"].tap()
        app.buttons["ticket.review"].tap()
        let confirm = app.buttons["review.confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        XCTAssertTrue(confirm.isEnabled)
        XCTAssertTrue(app.descendants(matching: .any)["review.blocked"].waitForExistence(timeout: 40))
        XCTAssertFalse(confirm.isEnabled)
        keepScreenshot(named: "trade-review-take-profit-passed")
    }

    // MARK: Helpers

    @MainActor
    private func expectReadOnly(_ primary: XCUIElement, _ app: XCUIApplication, screenshot: String) {
        XCTAssertTrue(app.descendants(matching: .any)["feed.writesPaused"].waitForExistence(timeout: 15))
        XCTAssertFalse(primary.isEnabled)
        keepScreenshot(named: screenshot)
    }

    @MainActor
    private func openSOLTicket(_ app: XCUIApplication) {
        app.buttons["home.action.trade"].tap()
        XCTAssertTrue(app.buttons["picker.market.SOL"].waitForExistence(timeout: 5))
        app.buttons["picker.market.SOL"].tap()
        XCTAssertTrue(app.buttons["ticket.review"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func launch(_ extra: [String]) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-home-state", "standard"] + extra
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
