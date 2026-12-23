import XCTest

/// The price chart on market detail and position detail: its ranges, Stale and the largest text size.
final class PriceChartTests: XCTestCase {
    /// Both screens open on 1h. A tap on 1d redraws the chart from a day ago, still ending at the mark.
    @MainActor
    func testRangesOnMarketAndPosition() {
        let app = launch()
        openMarket("SOL", in: app)
        expectRange("1h", in: app)
        keepScreenshot(named: "chart-market-1h")
        app.buttons["chart.range.1d"].tap()
        expectRange("1d", in: app)
        keepScreenshot(named: "chart-market-1d")
        app.buttons["Back"].firstMatch.tap()

        app.buttons["Positions"].tap()
        app.buttons["positions.row.SOL"].tap()
        expectRange("1h", in: app)
        XCTAssertTrue(chart(in: app).label.contains("Entry $182.40. Liquidation $146.84, 21.4% below the mark."))
        keepScreenshot(named: "chart-position-1h")
        app.buttons["chart.range.1d"].tap()
        expectRange("1d", in: app)
    }

    /// A tap reads one point: the chart says its price and time, then lets go by itself.
    @MainActor
    func testATapReadsAPointThenLetsGo() {
        let app = launch()
        openMarket("SOL", in: app)
        let chart = chart(in: app)
        XCTAssertTrue(chart.waitForExistence(timeout: 5))
        XCTAssertEqual(chart.value as? String ?? "", "")
        chart.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap()
        let reads = NSPredicate(format: "value BEGINSWITH '$' AND value CONTAINS ' at '")
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: reads, object: chart)], timeout: 2.4), .completed)
        keepScreenshot(named: "chart-market-reading")
        let empty = NSPredicate(format: "value == '' OR value == nil")
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: empty, object: chart)], timeout: 6), .completed)
    }

    /// A finger that rests reads the point under it until it lifts, and the page does not move.
    @MainActor
    func testARestingFingerReadsUntilItLifts() {
        let app = launch()
        app.buttons["Positions"].tap()
        app.buttons["positions.row.SOL"].tap()
        let chart = chart(in: app)
        XCTAssertTrue(chart.waitForExistence(timeout: 5))
        let top = chart.frame.minY
        chart.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5)).tap()
        keepScreenshot(named: "chart-position-reading")
        let from = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5))
        from.press(forDuration: 0.6, thenDragTo: chart.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.9)))
        let empty = NSPredicate(format: "value == '' OR value == nil")
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: empty, object: chart)], timeout: 2), .completed)
        XCTAssertEqual(chart.frame.minY, top, accuracy: 1)
    }

    /// Prices delayed: the path stops at the last mark, and the chips still work.
    @MainActor
    func testRangesWhilePricesAreDelayed() {
        let app = launch(["-feed", "stale"])
        app.buttons["Positions"].tap()
        app.buttons["positions.row.SOL"].tap()
        expectRange("1h", in: app)
        XCTAssertFalse(app.buttons["position.close"].isEnabled)
        let chip = app.buttons["chart.range.4h"]
        // The paused line sits in its own band above the buttons, at most 72 pt tall.
        let bar = app.buttons["position.close"].frame.minY - 72
        var swipes = 0
        while chip.frame.maxY > bar, swipes < 4 {
            app.swipeUp(velocity: .slow)
            swipes += 1
        }
        // A tap on a page still moving only stops it.
        chip.waitUntilSettled()
        chip.tap()
        expectRange("4h", in: app)
        keepScreenshot(named: "chart-stale")
    }

    /// At the largest text size every chip is whole and at least 44 pt each way.
    @MainActor
    func testChipsAreWholeAtAccessibility5() {
        let app = launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        openMarket("BTC", in: app)
        let last = app.buttons["chart.range.1d"]
        XCTAssertTrue(last.waitForExistence(timeout: 5))
        var swipes = 0
        while last.frame.maxY > app.buttons["market.long"].frame.minY, swipes < 4 {
            app.swipeUp(velocity: .slow)
            swipes += 1
        }
        let window = app.windows.firstMatch.frame
        let spoken = ["1m": "1 minute", "15m": "15 minutes", "1h": "1 hour", "4h": "4 hours", "1d": "1 day"]
        for range in ["1m", "15m", "1h", "4h", "1d"] {
            let chip = app.buttons["chart.range.\(range)"]
            XCTAssertEqual(chip.label, spoken[range])
            XCTAssertGreaterThanOrEqual(chip.frame.width, 43.9, range)
            XCTAssertGreaterThanOrEqual(chip.frame.height, 43.9, range)
            XCTAssertGreaterThanOrEqual(chip.frame.minX, window.minX, range)
            XCTAssertLessThanOrEqual(chip.frame.maxX, window.maxX, range)
        }
        keepScreenshot(named: "chart-ax5")
    }

    // MARK: Helpers

    @MainActor
    private func chart(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["chart"]
    }

    /// The chip is the selected one, and the chart's label names its range and ends at the mark, $187.01.
    @MainActor
    private func expectRange(_ range: String, in app: XCUIApplication) {
        let chip = app.buttons["chart.range.\(range)"]
        XCTAssertTrue(chip.waitForExistence(timeout: 5))
        XCTAssertTrue(chip.isSelected, range)
        let label = chart(in: app).label
        XCTAssertTrue(label.hasPrefix("SOL-USD price, \(range): from $"), label)
        XCTAssertTrue(label.contains("to $187.01."), label)
    }

    @MainActor
    private func openMarket(_ ticker: String, in app: XCUIApplication) {
        app.buttons["Markets"].tap()
        XCTAssertTrue(app.buttons["markets.market.\(ticker)"].waitForExistence(timeout: 5))
        app.buttons["markets.market.\(ticker)"].tap()
        XCTAssertTrue(app.buttons["market.long"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-home-state", "standard"] + extra
        app.launch()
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
