import XCTest

/// The result of a position that opens: its distance is the confirmation, in each state, and where it goes after.
final class OpeningTests: XCTestCase {
    @MainActor
    func testCautionOpensWithItsWord() {
        let app = launch()
        open("SOL", chip: "Max", in: app)
        let reading = app.descendants(matching: .any)["result.toLiquidation"]
        XCTAssertTrue(reading.appears(within: 10))
        XCTAssertTrue(reading.label.contains("% to liquidation, Caution"), reading.label)
        XCTAssertTrue(app.buttons["result.done"].waitUntilSettled())
        XCTAssertTrue(app.descendants(matching: .any)["Margin, $70.00"].appears(within: 5))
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
        XCTAssertTrue(reading.appears(within: 10))
        XCTAssertTrue(reading.label.hasSuffix("% to liquidation, Danger"), reading.label)
        XCTAssertTrue(app.buttons["result.view"].waitUntilSettled())
        XCTAssertTrue(app.descendants(matching: .any)["Margin, $70.00"].appears(within: 5))
        sleep(1)
        keepScreenshot(named: "opened-danger")
        let figure = reading.label.components(separatedBy: " ").first ?? "missing"
        app.buttons["result.view"].tap()
        let card = app.descendants(matching: .any)["position.card"]
        XCTAssertTrue(card.appears(within: 5))
        XCTAssertTrue(card.waitForLabel(containing: figure, timeout: 2), card.label)
        XCTAssertTrue(app.buttons["result.view"].disappears(within: 3))
        keepScreenshot(named: "opened-view-position")
    }

    /// The button as it fills under a finger, which a test cannot capture while it presses. Drawn, it sends nothing.
    @MainActor
    func testTheHoldInDangerAsItFills() {
        let app = launch(["-hold-drawn", "60"])
        open("BTC", chip: "Max", in: app, sends: false)
        XCTAssertTrue(app.buttons["review.confirm"].waitUntilSettled())
        keepScreenshot(named: "review-danger-holding")
        XCTAssertFalse(app.descendants(matching: .any)["result.toLiquidation"].appears(within: 1))
        XCTAssertTrue(app.buttons["review.confirm"].exists)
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
        XCTAssertTrue(app.descendants(matching: .any)["result.toLiquidation"].appears(within: 10))
    }

    /// Done: Positions, with the new position in it.
    @MainActor
    func testDoneGoesToPositions() {
        let app = launch()
        open("BTC", chip: nil, in: app)
        XCTAssertTrue(app.buttons["result.done"].appears(within: 10))
        app.buttons["result.done"].waitUntilSettled()
        app.buttons["result.done"].tap()
        let row = app.buttons["positions.row.BTC"]
        XCTAssertTrue(row.appears(within: 5))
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
        XCTAssertTrue(app.descendants(matching: .any)["result.toLiquidation"].appears(within: 10))
        XCTAssertTrue(app.buttons["result.view"].waitUntilSettled())
        keepScreenshot(named: "opened-reduce-motion")
        app.buttons["result.view"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["position.card"].appears(within: 5))
    }

    @MainActor
    func testResultAtAccessibility5() {
        let app = launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        open("SOL", chip: nil, in: app)
        XCTAssertTrue(app.staticTexts["Long SOL opened"].appears(within: 10))
        XCTAssertTrue(app.buttons["result.done"].waitUntilSettled())
        XCTAssertTrue(app.buttons["result.done"].isHittable)
        keepScreenshot(named: "opened-ax5")
    }

    @MainActor
    private func open(_ ticker: String, chip: String?, in app: XCUIApplication, sends: Bool = true) {
        app.buttons["dock.trade"].tap()
        // The list opens on the recent markets and the movers: any other is searched for.
        let search = app.textFields["picker.search"]
        XCTAssertTrue(search.appears(within: 5))
        if !app.buttons["picker.market.\(ticker)"].exists {
            search.tap()
            search.typeText(ticker)
        }
        XCTAssertTrue(app.buttons["picker.market.\(ticker)"].appears(within: 5))
        app.buttons["picker.market.\(ticker)"].tap()
        XCTAssertTrue(app.buttons["ticket.review"].appears(within: 5))
        for digit in "70" { app.buttons[String(digit)].tap() }
        if let chip {
            app.buttons["ticket.leverage"].tap()
            XCTAssertTrue(app.buttons["leverage.chip.\(chip)"].appears(within: 5))
            app.buttons["leverage.chip.\(chip)"].tap()
            app.buttons["leverage.done"].tap()
        }
        app.buttons["ticket.review"].tap()
        XCTAssertTrue(app.buttons["review.confirm"].appears(within: 5))
        if sends { app.buttons["review.confirm"].tap() }
    }

    @MainActor
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-home-state", "standard"] + extra
        app.launchOffline()
        XCTAssertTrue(app.buttons["dock.trade"].appears(within: 10))
        return app
    }
}
