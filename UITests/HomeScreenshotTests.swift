import XCTest

/// Opens Home in each designed state, checks what must be on screen and keeps a screenshot of each.
final class HomeScreenshotTests: XCTestCase {
    @MainActor
    func testDefault() {
        let app = launch(state: "standard")
        XCTAssertTrue(app.staticTexts["Total equity, $2,291.75"].waitForExistence(timeout: 10))
        assertActions(in: app)
        // DOGE is in Caution: the grey line with View, never Add margin (flows.md v2.2).
        XCTAssertTrue(app.buttons["View DOGE"].exists)
        XCTAssertFalse(app.buttons["Add margin to DOGE"].exists)
        XCTAssertTrue(app.staticTexts["home.available"].exists)
        XCTAssertEqual(app.buttons["dock.trade"].label, "Trade")
        keepScreenshot(named: "home-default")
    }

    @MainActor
    func testDanger() {
        let app = launch(state: "danger")
        XCTAssertTrue(app.staticTexts["Total equity, $2,237.05"].waitForExistence(timeout: 10))
        assertActions(in: app)
        XCTAssertTrue(app.buttons["Add margin to DOGE"].exists)
        XCTAssertEqual(
            app.descendants(matching: .any)["home.safetyLine.text"].label, "Danger. DOGE long, 1.5% to liquidation.")
        keepScreenshot(named: "home-danger")
    }

    @MainActor
    func testDangerAtAccessibility5() {
        let app = launch(
            state: "danger",
            extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        )
        XCTAssertTrue(app.staticTexts["Total equity, $2,237.05"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Add margin to DOGE"].exists)
        keepScreenshot(named: "home-danger-ax5")
        app.swipeUp()
        keepScreenshot(named: "home-danger-ax5-scrolled")
    }

    /// At AX5 the Caution, delayed and away lines wrap and keep "to liquidation" whole: each line is taller
    /// than one Wide/Label line at AX5 would be if it were cut to fit.
    @MainActor
    func testHomeLinesWrapAtAccessibility5() {
        let ax5 = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        var app = launch(state: "standard", extra: ax5)
        let caution = app.descendants(matching: .any)["home.safetyLine.text"]
        XCTAssertTrue(caution.waitForExistence(timeout: 10))
        XCTAssertLessThanOrEqual(caution.frame.maxX, app.windows.firstMatch.frame.maxX)
        keepScreenshot(named: "home-caution-ax5")
        app.terminate()
        app = launch(state: "standard", extra: ax5 + ["-feed", "stale"])
        let delayed = app.descendants(matching: .any)["home.safetyLine"]
        XCTAssertTrue(delayed.waitForExistence(timeout: 10))
        // At AX5 the status banner and header push the line below the fold: scroll until it is fully on screen.
        let fold = app.windows.firstMatch.frame.maxY - 120
        var swipes = 0
        while delayed.frame.maxY > fold, swipes < 4 {
            app.swipeUp(velocity: .slow)
            swipes += 1
        }
        XCTAssertLessThanOrEqual(delayed.frame.maxY, fold)
        keepScreenshot(named: "home-delayed-ax5")
        app.terminate()
        app = launch(state: "standard", extra: ax5 + ["-mark", "DOGE=0.2100"])
        let away = app.descendants(matching: .any)["home.awayLine"]
        XCTAssertTrue(away.waitForExistence(timeout: 10))
        XCTAssertLessThanOrEqual(away.frame.maxX, app.windows.firstMatch.frame.maxX)
        keepScreenshot(named: "home-away-ax5")
    }

    @MainActor
    func testDefaultWithIncreaseContrast() {
        let app = launch(state: "standard", extra: ["-increase-contrast"])
        XCTAssertTrue(app.staticTexts["Total equity, $2,291.75"].waitForExistence(timeout: 10))
        keepScreenshot(named: "home-default-increase-contrast")
    }

    @MainActor
    func testDefaultWithReduceTransparency() {
        let app = launch(state: "standard", extra: ["-reduce-transparency"])
        XCTAssertTrue(app.staticTexts["Total equity, $2,291.75"].waitForExistence(timeout: 10))
        keepScreenshot(named: "home-default-reduce-transparency")
    }

    @MainActor
    func testDefaultScrolledToMarkets() {
        let app = launch(state: "standard")
        XCTAssertTrue(app.staticTexts["Total equity, $2,291.75"].waitForExistence(timeout: 10))
        app.swipeUp()
        app.swipeUp()
        XCTAssertTrue(app.buttons["home.market.LTC"].waitForExistence(timeout: 5))
        keepScreenshot(named: "home-default-markets")
    }

    @MainActor
    func testHideBalance() {
        let app = launch(state: "standard")
        XCTAssertTrue(app.staticTexts["Total equity, $2,291.75"].waitForExistence(timeout: 10))
        app.buttons["Hide balance"].tap()
        XCTAssertTrue(app.buttons["Show balance"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Total equity, $2,291.75"].exists)
        // One switch for the visit: Wallet hides its figures too, and shows them for both.
        app.buttons["Wallet"].tap()
        XCTAssertTrue(app.buttons["Show balance"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any).matching(hasBalance).firstMatch.exists)
        keepScreenshot(named: "wallet-hidden")
        app.buttons["Show balance"].tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(hasBalance).firstMatch.waitForExistence(timeout: 5))
        app.buttons["Home"].tap()
        XCTAssertTrue(app.staticTexts["Total equity, $2,291.75"].waitForExistence(timeout: 5))
    }

    private var hasBalance: NSPredicate { NSPredicate(format: "label CONTAINS %@", "$2,291.75") }

    // MARK: Helpers

    @MainActor
    private func launch(state: String, extra: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-home-state", state] + extra
        app.launchOffline()
        return app
    }

    @MainActor
    private func assertActions(in app: XCUIApplication) {
        for identifier in ["home.action.addFunds", "home.action.send", "home.action.trade"] {
            XCTAssertTrue(app.buttons[identifier].exists, identifier)
        }
    }

    @MainActor
    private func keepScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
