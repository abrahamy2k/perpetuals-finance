import XCTest

/// What a hurried hand finds: a second tap on Back, a figure switched there and back, an order sent twice.
final class DebugPassTests: XCTestCase {
    @MainActor
    func testASecondTapOnBackLeavesTheAppWhereItWas() {
        let app = launch([])
        app.buttons["View DOGE"].tap()
        XCTAssertTrue(app.buttons["position.close"].waitForExistence(timeout: 5))
        app.buttons["Back"].firstMatch.doubleTap()
        XCTAssertTrue(app.buttons["home.action.trade"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.state, .runningForeground)
    }

    /// $100.01 of size at 5X is $20.00 of margin, which is $100 of size: back again it is still the $100.01 typed.
    @MainActor
    func testTheSizeTypedSurvivesTheSwitchToMarginAndBack() {
        let app = openTicket([])
        app.buttons["ticket.switch"].tap()
        for key in "100.01" { app.buttons["key.\(key)"].tap() }
        let amount = app.buttons["ticket.amount"]
        XCTAssertEqual(amount.label, "Size, $100.01")
        app.buttons["ticket.switch"].tap()
        XCTAssertTrue(amount.label.hasPrefix("Margin, $"))
        app.buttons["ticket.switch"].tap()
        XCTAssertEqual(amount.label, "Size, $100.01")
    }

    /// The limit price does not move, so the ticket has to see that its own order is the one being checked.
    @MainActor
    func testALimitOrderBeingCheckedIsNotOfferedAgain() {
        let app = openTicket(["-order-answer", "unknown", "-resolve-after", "60"])
        app.buttons["ticket.kind.Limit"].tap()
        for digit in "180" { app.buttons[String(digit)].tap() }
        app.buttons["ticket.amount"].tap()
        for digit in "70" { app.buttons[String(digit)].tap() }
        app.buttons["ticket.review"].tap()
        app.buttons["review.confirm"].tap()
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", "No answer yet.")).firstMatch
                .waitForExistence(timeout: 5))
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(app.buttons["ticket.review"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["ticket.review"].isEnabled)
        XCTAssertTrue(app.descendants(matching: .any)["ticket.note"].exists)
    }

    /// At the largest text size the order type keeps each word on one line, under its name.
    @MainActor
    func testTheOrderTypeStaysWholeAtTheLargestText() {
        let app = openTicket(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let market = app.buttons["ticket.kind.Market"]
        XCTAssertTrue(market.exists)
        XCTAssertGreaterThan(market.frame.width, market.frame.height)
        XCTAssertLessThanOrEqual(app.buttons["ticket.kind.Limit"].frame.maxX, app.frame.maxX)
    }

    @MainActor
    private func launch(_ arguments: [String]) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-home-state", "standard"] + arguments
        app.launch()
        XCTAssertTrue(app.buttons["home.action.trade"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor
    private func openTicket(_ arguments: [String]) -> XCUIApplication {
        let app = launch(arguments)
        app.buttons["home.action.trade"].tap()
        app.buttons["picker.market.SOL"].tap()
        XCTAssertTrue(app.buttons["ticket.amount"].waitForExistence(timeout: 5))
        return app
    }
}
