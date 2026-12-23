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
        // The riskiest leads as a card with its liquidation price; Safe rows leave the price to the detail.
        let doge = app.buttons["positions.row.DOGE"]
        XCTAssertLessThan(doge.frame.maxY, sol.frame.minY)
        XCTAssertGreaterThan(doge.frame.height, sol.frame.height)
        XCTAssertTrue(sol.label.contains("21.4%"), sol.label)
        XCTAssertFalse(sol.label.contains("$146.84"), sol.label)
        XCTAssertTrue(doge.label.contains("$0.2118"), doge.label)
        keepScreenshot(named: "positions-1-list")
        sol.tap()
        XCTAssertTrue(app.buttons["position.close"].waitForExistence(timeout: 5))
        keepScreenshot(named: "positions-2-detail-sol")
        app.buttons["position.close"].tap()
        let confirm = app.buttons["close.confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        XCTAssertEqual(confirm.label, "Close 50%")
        keepScreenshot(named: "positions-3-close-50")
        // All of it says less, and the sheet keeps its height.
        confirm.waitUntilSettled()
        let place = confirm.frame.minY
        app.buttons["close.chip.100%"].tap()
        XCTAssertTrue(confirm.waitForLabel(containing: "Close 100%", timeout: 5), confirm.label)
        XCTAssertEqual(confirm.frame.minY, place, accuracy: 0.5)
        app.buttons["close.chip.50%"].tap()
        XCTAssertTrue(confirm.waitForLabel(containing: "Close 50%", timeout: 5), confirm.label)
        confirm.tap()
        XCTAssertTrue(element(containing: "$35.00", in: app).waitForExistence(timeout: 5))
    }

    /// DOGE goes from 4.3% to 5.2%: in the return band the card stays, with no state word.
    @MainActor
    func testTheCardStaysInTheReturnBand() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "-home-state", "standard", "-fixture-move", "DOGE=0.2234", "-fixture-after", "25",
        ]
        app.launchOffline()
        XCTAssertTrue(app.buttons["Positions"].waitForExistence(timeout: 10))
        app.buttons["Positions"].tap()
        let doge = app.buttons["positions.row.DOGE"]
        XCTAssertTrue(doge.waitForExistence(timeout: 5))
        XCTAssertTrue(doge.label.contains("Caution"), doge.label)
        let height = doge.frame.height
        XCTAssertTrue(doge.waitForLabel(containing: "5.2%", timeout: 40), doge.label)
        XCTAssertFalse(doge.label.contains("Caution"), doge.label)
        XCTAssertEqual(doge.frame.height, height, accuracy: 0.5)
        keepScreenshot(named: "positions-card-in-band")
    }

    /// Closed in full from Positions: the summary, then the list without its row and its result first in History. The
    /// title counts what is open.
    @MainActor
    func testClosingInFullHasAnEnding() {
        let app = launch()
        app.buttons["Positions"].tap()
        app.buttons["positions.row.DOGE"].tap()
        XCTAssertTrue(app.buttons["position.close"].waitForExistence(timeout: 5))
        app.buttons["position.close"].tap()
        XCTAssertTrue(app.buttons["close.chip.100%"].waitForExistence(timeout: 5))
        app.buttons["close.chip.100%"].tap()
        app.buttons["close.confirm"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["position.closed"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["closed.done"].waitUntilSettled())
        keepScreenshot(named: "position-closed-summary")
        app.buttons["closed.done"].tap()
        XCTAssertTrue(app.buttons["positions.row.DOGE"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["positions.closed.DOGE"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["positions.summary"].label.hasPrefix("2 open"))
        XCTAssertTrue(app.buttons["positions.row.SOL"].waitUntilSettled())
        keepScreenshot(named: "positions-after-close")
        // The scene is over: the next row opens as any other.
        app.buttons["positions.row.SOL"].tap()
        XCTAssertTrue(app.buttons["position.close"].waitForExistence(timeout: 5))
    }

    /// Danger leads with its triangle and colour, on the same card.
    @MainActor
    func testDangerCardLeadsTheList() {
        let app = launch(state: "danger")
        app.buttons["Positions"].tap()
        let doge = app.buttons["positions.row.DOGE"]
        XCTAssertTrue(doge.waitForExistence(timeout: 5))
        XCTAssertTrue(doge.label.contains("Danger"), doge.label)
        keepScreenshot(named: "positions-danger-card")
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
    func testAPlacedLimitWaitsInPositions() {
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
        XCTAssertFalse(app.buttons["result.view"].exists)
        app.buttons["result.done"].tap()
        let cancel = app.buttons["positions.order.cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        XCTAssertTrue(cancel.waitUntilSettled())
        // Positions opens at its orders: it is on screen, not only in the list.
        XCTAssertTrue(cancel.isHittable)
        keepScreenshot(named: "positions-with-orders")
        // Its row opens it, on the screen of an order being checked, and Back returns to the list.
        app.buttons["positions.order"].tap()
        XCTAssertTrue(app.buttons["order.cancel"].waitForExistence(timeout: 5))
        XCTAssertTrue(element(containing: "$180.00", in: app).exists)
        keepScreenshot(named: "positions-order-detail")
        app.buttons["Back"].firstMatch.tap()
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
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
        app.buttons["result.view"].waitUntilSettled()
        app.buttons["result.view"].tap()
        XCTAssertTrue(app.buttons["position.close"].waitForExistence(timeout: 5))
        keepScreenshot(named: "positions-detail-new-eth-short")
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
