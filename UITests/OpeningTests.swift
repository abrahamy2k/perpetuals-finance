import XCTest

/// The result of a position that opens: its distance is the confirmation, in each state, and where it goes after.
final class OpeningTests: XCTestCase {
    @MainActor
    func testCautionOpensWithItsWord() {
        let app = launch()
        open("SOL", chip: "Max", in: app)
        let reading = app.descendants(matching: .any)["result.toLiquidation"]
        XCTAssertTrue(reading.waitForExistence(timeout: 10))
        XCTAssertTrue(reading.label.contains("% to liquidation, Caution"), reading.label)
        XCTAssertTrue(app.buttons["result.done"].waitUntilSettled())
        XCTAssertTrue(app.descendants(matching: .any)["Margin, $70.00"].waitForExistence(timeout: 5))
        sleep(1)
        keepScreenshot(named: "opened-caution")
    }

    /// Danger, then View position: the detail holds the same reading.
    @MainActor
    func testDangerOpensAndLeadsToItsPosition() {
        let app = launch()
        open("BTC", chip: "Max", in: app, sends: false)
        // In Danger the button is held until it fills.
        let confirm = app.buttons["review.confirm"]
        XCTAssertEqual(confirm.label, "Hold to open long \u{00B7} $70")
        confirm.waitUntilSettled()
        keepScreenshot(named: "review-danger")
        confirm.press(forDuration: 1.5)
        let reading = app.descendants(matching: .any)["result.toLiquidation"]
        XCTAssertTrue(reading.waitForExistence(timeout: 10))
        XCTAssertTrue(reading.label.hasSuffix("% to liquidation, Danger"), reading.label)
        XCTAssertTrue(app.buttons["result.view"].waitUntilSettled())
        XCTAssertTrue(app.descendants(matching: .any)["Margin, $70.00"].waitForExistence(timeout: 5))
        sleep(1)
        keepScreenshot(named: "opened-danger")
        let figure = reading.label.components(separatedBy: " ").first ?? "missing"
        app.buttons["result.view"].tap()
        let card = app.descendants(matching: .any)["position.card"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        XCTAssertTrue(card.waitForLabel(containing: figure, timeout: 2), card.label)
        XCTAssertTrue(app.buttons["result.view"].waitForNonExistence(timeout: 3))
        keepScreenshot(named: "opened-view-position")
    }

    /// Let go early, nothing is sent. A tap asks, and a second press after the pause sends.
    @MainActor
    func testDangerCanBeConfirmedInTwoTaps() {
        let app = launch()
        open("BTC", chip: "Max", in: app, sends: false)
        let confirm = app.buttons["review.confirm"]
        confirm.waitUntilSettled()
        confirm.press(forDuration: 0.5)
        sleep(3)
        XCTAssertFalse(app.descendants(matching: .any)["result.toLiquidation"].exists)
        XCTAssertEqual(confirm.label, "Hold to open long \u{00B7} $70")
        confirm.tap()
        XCTAssertTrue(confirm.waitForLabel(containing: "Confirm: open long", timeout: 5), confirm.label)
        sleep(1)
        XCTAssertFalse(app.descendants(matching: .any)["result.toLiquidation"].exists)
        keepScreenshot(named: "review-danger-confirm")
        confirm.tap()
        XCTAssertTrue(app.descendants(matching: .any)["result.toLiquidation"].waitForExistence(timeout: 10))
    }

    /// Done: Positions, with the new position in it.
    @MainActor
    func testDoneGoesToPositions() {
        let app = launch()
        open("BTC", chip: nil, in: app)
        XCTAssertTrue(app.buttons["result.done"].waitForExistence(timeout: 10))
        app.buttons["result.done"].waitUntilSettled()
        app.buttons["result.done"].tap()
        let row = app.buttons["positions.row.BTC"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.waitUntilSettled())
        XCTAssertTrue(row.isHittable)
        XCTAssertTrue(app.buttons["Positions"].isSelected)
        keepScreenshot(named: "opened-done-positions")
    }

    /// Nothing travels: the final state from the start, and both ways out work.
    @MainActor
    func testReduceMotionShowsTheFinalState() {
        let app = launch(["-reduce-motion"])
        open("SOL", chip: nil, in: app)
        XCTAssertTrue(app.descendants(matching: .any)["result.toLiquidation"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["result.view"].waitUntilSettled())
        keepScreenshot(named: "opened-reduce-motion")
        app.buttons["result.view"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["position.card"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testResultAtAccessibility5() {
        let app = launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        open("SOL", chip: nil, in: app)
        XCTAssertTrue(app.staticTexts["Long SOL opened"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["result.done"].waitUntilSettled())
        XCTAssertTrue(app.buttons["result.done"].isHittable)
        keepScreenshot(named: "opened-ax5")
    }

    /// The price passes the stop loss while the result is on screen: the position is watched from its answer, not from
    /// the moment the person leaves.
    @MainActor
    func testAPositionIsWatchedWhileItsResultIsOpen() {
        let app = launch(["-fixture-move", "SOL=184.00", "-fixture-after", "45"])
        app.buttons["dock.trade"].tap()
        XCTAssertTrue(app.buttons["picker.market.SOL"].waitForExistence(timeout: 5))
        app.buttons["picker.market.SOL"].tap()
        XCTAssertTrue(app.buttons["ticket.review"].waitForExistence(timeout: 5))
        for digit in "70" { app.buttons[String(digit)].tap() }
        app.switches["ticket.autoClose"].tap()
        XCTAssertTrue(app.buttons["autoClose.set"].waitForExistence(timeout: 5))
        app.buttons["autoClose.sl.price"].tap()
        for digit in "185" { app.buttons["autoClose.key.\(digit)"].tap() }
        app.buttons["autoClose.set"].tap()
        app.buttons["ticket.review"].tap()
        XCTAssertTrue(app.buttons["review.confirm"].waitForExistence(timeout: 5))
        app.buttons["review.confirm"].tap()
        XCTAssertTrue(app.buttons["result.done"].waitForExistence(timeout: 10))
        // The example position keeps its own stop, at $173.28.
        XCTAssertTrue(app.buttons["banner.event"].waitForExistence(timeout: 50))
        app.buttons["result.done"].tap()
        XCTAssertTrue(app.buttons["positions.closed.SOL"].waitForExistence(timeout: 5))
        // Its ending is read from History: the banner has nothing left to say.
        XCTAssertTrue(app.buttons["banner.event"].exists)
        app.buttons["positions.closed.SOL"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["position.closed"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["banner.event"].waitForNonExistence(timeout: 5))
    }

    @MainActor
    private func open(_ ticker: String, chip: String?, in app: XCUIApplication, sends: Bool = true) {
        app.buttons["dock.trade"].tap()
        XCTAssertTrue(app.buttons["picker.market.\(ticker)"].waitForExistence(timeout: 5))
        app.buttons["picker.market.\(ticker)"].tap()
        XCTAssertTrue(app.buttons["ticket.review"].waitForExistence(timeout: 5))
        for digit in "70" { app.buttons[String(digit)].tap() }
        if let chip {
            app.buttons["ticket.leverage"].tap()
            XCTAssertTrue(app.buttons["leverage.chip.\(chip)"].waitForExistence(timeout: 5))
            app.buttons["leverage.chip.\(chip)"].tap()
            app.buttons["leverage.done"].tap()
        }
        app.buttons["ticket.review"].tap()
        XCTAssertTrue(app.buttons["review.confirm"].waitForExistence(timeout: 5))
        if sends { app.buttons["review.confirm"].tap() }
    }

    @MainActor
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-home-state", "standard"] + extra
        app.launchOffline()
        XCTAssertTrue(app.buttons["dock.trade"].waitForExistence(timeout: 10))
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
