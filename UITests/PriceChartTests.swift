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
        // The price has a line of its own with the change under it: together they are taller than one line of price.
        let price = app.descendants(matching: .any)["market.price"]
        XCTAssertTrue(price.label.contains("$118,142.72"), price.label)
        XCTAssertGreaterThan(price.frame.height, 95)
        // "Available to trade:" and its amount, one line each. Three lines would be over 130 pt.
        let available = app.descendants(matching: .any)["market.available"]
        XCTAssertTrue(available.label.contains("$1,950.14"), available.label)
        XCTAssertLessThan(available.frame.height, 110)
        let last = app.buttons["chart.range.1d"]
        XCTAssertTrue(last.waitForExistence(timeout: 5))
        var swipes = 0
        while last.frame.maxY > app.buttons["market.long"].frame.minY, swipes < 4 {
            app.swipeUp(velocity: .slow)
            swipes += 1
        }
        let window = app.windows.firstMatch.frame
        for range in ["1m", "15m", "1h", "4h", "1d"] {
            let chip = app.buttons["chart.range.\(range)"]
            XCTAssertEqual(chip.label, range)
            XCTAssertGreaterThanOrEqual(chip.frame.width, 43.9, range)
            XCTAssertGreaterThanOrEqual(chip.frame.height, 43.9, range)
            XCTAssertGreaterThanOrEqual(chip.frame.minX, window.minX, range)
            XCTAssertLessThanOrEqual(chip.frame.maxX, window.maxX, range)
        }
        keepScreenshot(named: "chart-ax5")
    }

    /// A tap on the chart shows the price at that point, with its change and its time, then the
    /// price of now comes back.
    @MainActor
    func testReadingTheMarketChart() {
        let app = launch()
        openMarket("SOL", in: app)
        let price = app.descendants(matching: .any)["market.price"]
        XCTAssertTrue(price.label.contains("$187.01"), price.label)
        let plot = app.descendants(matching: .any)["chart.point"]
        XCTAssertTrue(plot.waitForExistence(timeout: 5))
        XCTAssertEqual(plot.label, "Price over the last hour")
        plot.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap()
        // The point is held for 2.5 s: read it first, then keep the capture.
        XCTAssertTrue(price.label.contains(" at "), price.label)
        keepScreenshot(named: "chart-reading-market")
        // Both prices are on screen while one gives way to the other.
        XCTAssertTrue(price.waitForLabel(without: " at ", timeout: 6), price.label)
        XCTAssertTrue(price.label.contains("$187.01"), price.label)
    }

    /// Sideways reads the chart; up and down the page scrolls, even from the chart.
    @MainActor
    func testReadingAndScrollingOnAPosition() {
        let app = launch()
        app.buttons["Positions"].tap()
        app.buttons["positions.row.SOL"].tap()
        let plot = app.descendants(matching: .any)["chart.point"]
        XCTAssertTrue(plot.waitForExistence(timeout: 5))
        let left = plot.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5))
        let right = plot.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5))
        left.press(forDuration: 0.05, thenDragTo: right)
        XCTAssertTrue(app.buttons["position.close"].exists)
        right.tap()
        keepScreenshot(named: "chart-reading-position")
        let before = plot.frame.minY
        let middle = plot.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        middle.press(forDuration: 0.05, thenDragTo: middle.withOffset(CGVector(dx: 0, dy: -200)))
        XCTAssertLessThan(plot.frame.minY, before - 40)
    }

    @MainActor
    func testReadingAtAccessibility5() {
        let app = launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        openMarket("BTC", in: app)
        let plot = app.descendants(matching: .any)["chart.point"]
        XCTAssertTrue(plot.waitForExistence(timeout: 5))
        plot.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.4)).tap()
        keepScreenshot(named: "chart-reading-ax5")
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
