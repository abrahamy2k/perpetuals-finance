import XCTest

/// Take profit and stop loss moved by hand on an open position. Letting go of a line sends nothing: Set does.
final class AutoCloseChartTests: XCTestCase {
    @MainActor
    func testDraggingTheLinesOfALong() {
        let app = launch()
        openAutoClose("SOL", in: app)
        let take = line("tp", in: app)
        let stop = line("sl", in: app)
        XCTAssertTrue(take.appears(within: 5))
        XCTAssertTrue(value(of: take).hasPrefix("$200.64, +50.00%"), value(of: take))
        keepScreenshot(named: "autoclose-lines")

        // A touch alone changes nothing.
        grip(take).press(forDuration: 0.3)
        XCTAssertTrue(value(of: take).hasPrefix("$200.64"), value(of: take))

        drag(take, by: -24)
        XCTAssertFalse(value(of: take).hasPrefix("$200.64"), value(of: take))
        XCTAssertTrue(value(of: take).contains("Gain"), value(of: take))

        // Past liquidation the line stops and says why. What it rests on can be set.
        drag(stop, by: 140)
        let reason = app.staticTexts["autoClose.reason"]
        XCTAssertTrue(reason.waitForLabel(containing: "Set it above $146.84, where it is liquidated.", timeout: 5))
        XCTAssertTrue(app.buttons["autoClose.set"].isEnabled)
        keepScreenshot(named: "autoclose-at-liquidation")

        // The other way it stops at the current price, past the entry: it keeps part of the gain.
        drag(stop, by: -170)
        XCTAssertTrue(reason.waitForLabel(containing: "Set it below the current price, $187.01.", timeout: 5))
        XCTAssertTrue(value(of: stop).contains("Gain"), value(of: stop))
        let price = String(value(of: stop).prefix(7))
        app.buttons["autoClose.set"].tap()
        XCTAssertTrue(app.buttons["autoClose.set"].disappears(within: 5))
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", price)).firstMatch
        XCTAssertTrue(row.appears(within: 5), price)
    }

    /// Both lines beside the price of now: the grips stand apart, and each is still its own.
    @MainActor
    func testLinesThatAreClose() {
        let app = launch()
        openAutoClose("SOL", in: app)
        let take = line("tp", in: app)
        let stop = line("sl", in: app)
        XCTAssertTrue(take.appears(within: 5))
        drag(take, by: 200)
        drag(stop, by: -170)
        XCTAssertLessThan(abs(take.frame.midY - stop.frame.midY), 28)
        keepScreenshot(named: "autoclose-lines-close")
        let gains = value(of: take)
        let before = value(of: stop)
        drag(stop, by: 60)
        XCTAssertNotEqual(value(of: stop), before)
        XCTAssertEqual(value(of: take), gains)
    }

    /// Type brings the keypad in the same place, and a field does too. Closing sends nothing.
    @MainActor
    func testTypeBringsTheKeypadBack() {
        let app = launch()
        openAutoClose("SOL", in: app)
        XCTAssertTrue(line("tp", in: app).appears(within: 5))
        XCTAssertFalse(app.buttons["+50%"].exists)
        app.buttons["autoClose.mode"].tap()
        XCTAssertTrue(app.buttons["autoClose.key.0"].appears(within: 5))
        XCTAssertFalse(line("tp", in: app).exists)
        XCTAssertTrue(app.buttons["+50%"].exists)
        XCTAssertFalse(app.buttons["autoClose.tp.return"].exists)
        keepScreenshot(named: "autoclose-typing")
        app.buttons["autoClose.mode"].tap()
        XCTAssertTrue(line("tp", in: app).appears(within: 5))
        app.buttons["autoClose.tp.price"].tap()
        XCTAssertTrue(app.buttons["autoClose.key.0"].appears(within: 5))
    }

    /// Nothing set on a short: both lines wait, and the losing side is up.
    @MainActor
    func testAShortWithNothingSet() {
        let app = launch()
        openAutoClose("ETH", in: app)
        let take = line("tp", in: app)
        let stop = line("sl", in: app)
        XCTAssertTrue(take.appears(within: 5))
        XCTAssertEqual(value(of: take), "Not set")
        XCTAssertEqual(value(of: stop), "Not set")
        XCTAssertLessThan(stop.frame.midY, take.frame.midY)
        XCTAssertFalse(app.buttons["autoClose.set"].isEnabled)
        keepScreenshot(named: "autoclose-short-nothing-set")
        drag(stop, by: -20)
        XCTAssertTrue(value(of: stop).contains("Lose"), value(of: stop))
        XCTAssertTrue(app.buttons["autoClose.set"].isEnabled)
    }

    @MainActor
    func testAPositionInDanger() {
        let app = launch(["-home-state", "danger"])
        openAutoClose("DOGE", in: app)
        XCTAssertTrue(line("tp", in: app).appears(within: 5))
        keepScreenshot(named: "autoclose-danger")
    }

    /// At the largest text size the reason is read with the figures, and the lines keep their place.
    @MainActor
    func testLinesAtAccessibility5() {
        let app = launch([
            "-home-state", "standard", "-UIPreferredContentSizeCategoryName",
            "UICTContentSizeCategoryAccessibilityXXXL",
        ])
        openAutoClose("SOL", in: app)
        let stop = line("sl", in: app)
        XCTAssertTrue(stop.appears(within: 5))
        drag(stop, by: 140)
        let window = app.windows.firstMatch.frame
        XCTAssertLessThanOrEqual(stop.frame.maxY, window.maxY)
        XCTAssertLessThanOrEqual(app.buttons["autoClose.set"].frame.maxX, window.maxX)
        keepScreenshot(named: "autoclose-ax5")
    }

    // MARK: Helpers

    @MainActor
    private func openAutoClose(_ symbol: String, in app: XCUIApplication) {
        app.buttons["Positions"].tap()
        let row = app.buttons["positions.row.\(symbol)"]
        XCTAssertTrue(row.appears(within: 5))
        row.scrollAbove(app.windows.firstMatch.frame.maxY - 130, in: app)
        row.tap()
        XCTAssertTrue(app.buttons["position.close"].appears(within: 5))
        let edit = app.buttons["position.autoClose"]
        edit.scrollAbove(app.buttons["position.close"].frame.minY - 32, in: app)
        edit.tap()
        XCTAssertTrue(app.buttons["autoClose.set"].appears(within: 5))
        app.buttons["autoClose.set"].waitUntilSettled()
    }

    @MainActor
    private func line(_ side: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["autoClose.line.\(side)"]
    }

    @MainActor
    private func value(of line: XCUIElement) -> String { line.value as? String ?? "" }

    /// The grip is 32 pt from the right edge of its line.
    @MainActor
    private func grip(_ line: XCUIElement) -> XCUICoordinate {
        line.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5)).withOffset(CGVector(dx: -32, dy: 0))
    }

    @MainActor
    private func drag(_ line: XCUIElement, by distance: CGFloat) {
        let from = grip(line)
        from.press(
            forDuration: 0.1, thenDragTo: from.withOffset(CGVector(dx: 0, dy: distance)), withVelocity: .slow,
            thenHoldForDuration: 0.2)
    }

    @MainActor
    private func launch(_ arguments: [String] = ["-home-state", "standard"]) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launchOffline()
        XCTAssertTrue(app.buttons["home.action.trade"].appears(within: 10))
        return app
    }
}
