import XCTest

/// Positions: the list, a position's detail, Close, Add margin, and the way in from a result.
final class PositionsFlowTests: XCTestCase {
    @MainActor
    func testListDetailAndCloseHalf() {
        let app = launch()
        app.buttons["Positions"].tap()
        let sol = app.buttons["positions.row.SOL"]
        XCTAssertTrue(sol.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["positions.row.DOGE"].exists)
        keepScreenshot(named: "positions-1-list")
        sol.tap()
        XCTAssertTrue(app.buttons["position.close"].waitForExistence(timeout: 5))
        keepScreenshot(named: "positions-2-detail-sol")
        app.buttons["position.close"].tap()
        let confirm = app.buttons["close.confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        XCTAssertEqual(confirm.label, "Close 50%")
        keepScreenshot(named: "positions-3-close-50")
        confirm.tap()
        XCTAssertTrue(element(containing: "$35.00", in: app).waitForExistence(timeout: 5))
    }

    @MainActor
    func testAddMarginToDOGE() {
        let app = launch()
        app.buttons["Positions"].tap()
        app.buttons["positions.row.DOGE"].tap()
        XCTAssertTrue(app.buttons["position.addMargin"].waitForExistence(timeout: 5))
        keepScreenshot(named: "positions-detail-doge-caution")
        app.buttons["position.addMargin"].tap()
        for digit in "50" { app.buttons["addMargin.key.\(digit)"].tap() }
        XCTAssertTrue(app.descendants(matching: .any)["addMargin.card"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["addMargin.confirm"].label, "Add $50")
        keepScreenshot(named: "positions-add-margin-50")
        app.buttons["addMargin.confirm"].tap()
        XCTAssertTrue(app.buttons["addMargin.done"].waitForExistence(timeout: 5))
        app.buttons["addMargin.done"].tap()
        XCTAssertTrue(element(containing: "$250.00", in: app).waitForExistence(timeout: 5))
    }

    @MainActor
    func testLimitResultViewsTheOrder() {
        let app = launch()
        app.buttons["home.action.trade"].tap()
        app.buttons["picker.market.SOL"].tap()
        app.buttons["ticket.kind.Limit"].tap()
        for _ in 0..<6 { app.buttons["Delete"].tap() }
        for digit in "180" { app.buttons[String(digit)].tap() }
        app.buttons["ticket.amount"].tap()
        for digit in "70" { app.buttons[String(digit)].tap() }
        app.buttons["ticket.review"].tap()
        app.buttons["review.confirm"].tap()
        XCTAssertTrue(app.buttons["result.done"].waitForExistence(timeout: 10))
        app.buttons["result.done"].tap()
        // Its row opens what it would be.
        app.buttons["positions.order"].tap()
        XCTAssertTrue(app.buttons["order.cancel"].waitForExistence(timeout: 5))
        keepScreenshot(named: "positions-order-detail")
        app.buttons["Back"].firstMatch.tap()
        let cancel = app.buttons["positions.order.cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        keepScreenshot(named: "positions-with-orders")
        cancel.tap()
        XCTAssertTrue(app.alerts["Cancel this order?"].waitForExistence(timeout: 5))
        keepScreenshot(named: "positions-cancel-dialog")
        app.alerts.buttons["Cancel order"].tap()
        XCTAssertTrue(app.buttons["banner"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["banner"].label, "Order cancelled. $70.00 back to available.")
        keepScreenshot(named: "positions-order-cancelled-banner")
    }

    @MainActor
    func testOpenedResultViewsThePosition() {
        let app = launch()
        app.buttons["home.action.trade"].tap()
        app.buttons["picker.market.ETH"].tap()
        app.buttons["ticket.side.Short"].tap()
        for digit in "50" { app.buttons[String(digit)].tap() }
        app.buttons["ticket.review"].tap()
        app.buttons["review.confirm"].tap()
        XCTAssertTrue(app.buttons["result.view"].waitForExistence(timeout: 10))
        app.buttons["result.view"].tap()
        XCTAssertTrue(app.buttons["position.close"].waitForExistence(timeout: 5))
        keepScreenshot(named: "positions-detail-new-eth-short")
    }

    @MainActor
    private func launch() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-home-state", "standard"]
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
