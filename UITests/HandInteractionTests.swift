import XCTest

/// What the hand does: holding an order that opens in Danger, the moment a position opens, and moving the Auto close
/// lines on the chart.
final class HandInteractionTests: XCTestCase {
    @MainActor
    func testAnOrderInDangerIsHeldUntilItFills() {
        let app = launch()
        reviewInDanger(app)
        let confirm = app.buttons["review.confirm"]
        XCTAssertEqual(confirm.label, "Hold to open long \u{00B7} $70")
        keepScreenshot(named: "hold-rest")
        confirm.press(forDuration: 0.45)
        XCTAssertEqual(confirm.label, "Hold until it fills")
        XCTAssertFalse(app.staticTexts["Long BTC opened"].exists)
        confirm.press(forDuration: 1)
        XCTAssertTrue(app.staticTexts["Long BTC opened"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["result.view"].isHittable)
        keepScreenshot(named: "result-danger")
    }

    @MainActor
    func testATapAsksFirst() {
        let app = launch()
        reviewInDanger(app)
        let confirm = app.buttons["review.confirm"]
        confirm.tap()
        let question = app.buttons["Confirm: open long \u{00B7} $70"]
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        keepScreenshot(named: "hold-asking")
        Thread.sleep(forTimeInterval: 0.8)
        question.tap()
        XCTAssertTrue(app.staticTexts["Long BTC opened"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testAutoCloseLinesMoveByHand() {
        let app = launch()
        app.buttons["Positions"].tap()
        app.buttons["positions.row.SOL"].tap()
        let edit = app.buttons["position.autoClose"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        for _ in 0..<3 where !edit.isHittable { app.swipeUp() }
        edit.tap()
        let take = app.descendants(matching: .any)["autoClose.tp.line"]
        let stop = app.descendants(matching: .any)["autoClose.sl.line"]
        XCTAssertTrue(take.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["autoClose.set"].waitUntilSettled())
        keepScreenshot(named: "autoclose-hand-start")
        let before = take.value as? String
        drag(take, by: -60)
        XCTAssertNotEqual(take.value as? String, before)
        // Past liquidation the line stops and says why.
        drag(stop, by: 200)
        let reason = app.staticTexts["autoClose.reason"]
        XCTAssertTrue(reason.label.contains("where it is liquidated"), reason.label)
        keepScreenshot(named: "autoclose-hand-stopped")
        XCTAssertTrue(app.buttons["autoClose.set"].isEnabled)
        app.buttons["autoClose.mode"].tap()
        XCTAssertTrue(app.buttons["autoClose.key.5"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["autoClose.mode"].label, "Chart")
        keepScreenshot(named: "autoclose-hand-typed")
        app.buttons["autoClose.set"].tap()
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
    }

    @MainActor
    private func drag(_ line: XCUIElement, by points: CGFloat) {
        let start = line.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: points)))
    }

    @MainActor
    private func reviewInDanger(_ app: XCUIApplication) {
        app.buttons["Trade"].firstMatch.tap()
        let search = app.textFields["picker.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5), "picker")
        search.tap()
        search.typeText("Bitcoin")
        XCTAssertTrue(app.buttons["picker.market.BTC"].waitForExistence(timeout: 5), "BTC")
        app.buttons["picker.market.BTC"].tap()
        for digit in "70" { app.buttons[String(digit)].tap() }
        app.buttons["ticket.leverage"].tap()
        XCTAssertTrue(app.buttons["leverage.chip.Max"].waitForExistence(timeout: 5))
        app.buttons["leverage.chip.Max"].tap()
        app.buttons["leverage.done"].tap()
        let review = app.buttons["ticket.review"]
        XCTAssertTrue(review.waitUntilSettled(), "ticket")
        review.tap()
        XCTAssertTrue(app.buttons["review.confirm"].waitUntilSettled(), "review")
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

    /// The ruler follows the finger, snaps to a whole step, and one drag goes on through the change to Caution, when
    /// the card grows and the sheet with it.
    @MainActor
    func testLeverageRulerFollowsTheFinger() {
        let app = launch()
        app.buttons["Trade"].firstMatch.tap()
        XCTAssertTrue(app.buttons["picker.market.SOL"].waitForExistence(timeout: 5))
        app.buttons["picker.market.SOL"].tap()
        XCTAssertTrue(app.buttons["ticket.leverage"].waitUntilSettled())
        for digit in "70" { app.buttons[String(digit)].tap() }
        app.buttons["ticket.leverage"].tap()
        let ruler = app.descendants(matching: .any)["leverage.ruler"]
        XCTAssertTrue(ruler.waitUntilSettled())
        app.buttons["leverage.chip.5X"].tap()
        XCTAssertTrue(ruler.waitUntilSettled())
        XCTAssertTrue(reads(ruler, 5...5), "\(String(describing: ruler.value))")
        keepScreenshot(named: "leverage-5x")

        pull(ruler, by: -110)
        XCTAssertTrue(reads(ruler, 7...9), "\(String(describing: ruler.value))")
        keepScreenshot(named: "leverage-dragged")
        pull(ruler, by: 180)
        XCTAssertTrue(reads(ruler, 2...4), "\(String(describing: ruler.value))")

        app.buttons["leverage.chip.10X"].tap()
        XCTAssertTrue(ruler.waitUntilSettled())
        for _ in 0..<3 { pull(ruler, by: -170) }
        XCTAssertTrue(reads(ruler, 22...25), "\(String(describing: ruler.value))")
        keepScreenshot(named: "leverage-dragged-caution")
        let set = String(describing: ruler.value ?? "").components(separatedBy: "X").first ?? ""
        app.buttons["leverage.done"].tap()
        XCTAssertTrue(app.buttons["ticket.leverage"].waitUntilSettled())
        XCTAssertEqual(app.buttons["ticket.leverage"].value as? String, "\(set)X")
    }

    @MainActor
    private func pull(_ ruler: XCUIElement, by width: CGFloat) {
        let start = ruler.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
            .withOffset(CGVector(dx: width < 0 ? 85 : -85, dy: 0))
        start.press(
            forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: width, dy: 0)), withVelocity: .slow,
            thenHoldForDuration: 0.3)
        usleep(900_000)
    }

    @MainActor
    private func reads(_ ruler: XCUIElement, _ range: ClosedRange<Int>) -> Bool {
        let text = (ruler.value as? String)?.components(separatedBy: "X").first ?? ""
        return Int(text).map(range.contains) ?? false
    }

    @MainActor
    private func keepScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
