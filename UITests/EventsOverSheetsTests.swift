import XCTest

/// A liquidation with a sheet or a result open always finds a place, and one tap gives back what it covers.
final class EventsOverSheetsTests: XCTestCase {
    private let sentence = "DOGE long liquidated at $0.2118. Its margin is lost."

    /// Review from Home's own +: the notice is over it, the main button works, and the title comes back.
    @MainActor
    func testALiquidationOverReview() {
        let app = launch(after: "25")
        openReview(app)
        dismissTheNotice(app, screenshot: "review-liquidation-over")
        XCTAssertTrue(app.staticTexts["Review"].exists)
        app.buttons["review.confirm"].tap()
        XCTAssertTrue(app.buttons["result.done"].waitForExistence(timeout: 10))
    }

    /// The largest text: Review is full height and there is no room above it.
    @MainActor
    func testALiquidationOverReviewAtAccessibility5() {
        let app = launch(
            ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"], after: "40")
        openReview(app)
        dismissTheNotice(app, screenshot: "review-liquidation-over-ax5")
        XCTAssertTrue(app.buttons["Close"].firstMatch.isHittable)
    }

    /// Dismissing is not reading: Home's line keeps it.
    @MainActor
    func testADismissedLiquidationStaysOnHome() {
        let app = launch(after: "12")
        app.buttons["home.action.send"].tap()
        XCTAssertTrue(app.staticTexts["Send USDC"].waitForExistence(timeout: 5))
        dismissTheNotice(app, screenshot: "send-liquidation-over")
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["home.awayLine"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["banner.event"].exists)
    }

    /// View position with the notice still over the result: the reading lands in its card and not above it.
    @MainActor
    func testViewPositionUnderANotice() {
        let app = launch(after: "35")
        openReview(app)
        app.buttons["review.confirm"].tap()
        XCTAssertTrue(app.buttons["result.view"].waitForExistence(timeout: 10))
        let notice = app.buttons["banner.event"]
        XCTAssertTrue(notice.waitForExistence(timeout: 60))
        XCTAssertTrue(notice.waitUntilSettled())
        let title = app.staticTexts["Long SOL opened"]
        XCTAssertLessThanOrEqual(notice.frame.maxY, title.frame.minY)
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = "opened-under-a-notice"
        picture.lifetime = .keepAlways
        add(picture)
        app.buttons["result.view"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["position.card"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["position.close"].waitUntilSettled())
        XCTAssertFalse(app.buttons["result.view"].exists)
    }

    // MARK: Helpers

    @MainActor
    private func dismissTheNotice(_ app: XCUIApplication, screenshot: String) {
        let notice = app.buttons["banner.event"]
        XCTAssertTrue(notice.waitForExistence(timeout: 60))
        XCTAssertTrue(notice.waitUntilSettled())
        XCTAssertEqual(notice.label, sentence)
        XCTAssertTrue(notice.isHittable)
        for button in ["review.confirm", "Continue"] where app.buttons[button].exists {
            XCTAssertFalse(notice.frame.intersects(app.buttons[button].frame), button)
        }
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = screenshot
        picture.lifetime = .keepAlways
        add(picture)
        notice.tap()
        XCTAssertTrue(notice.waitForNonExistence(timeout: 5))
    }

    @MainActor
    private func openReview(_ app: XCUIApplication) {
        app.buttons["dock.trade"].tap()
        XCTAssertTrue(app.buttons["picker.market.SOL"].waitForExistence(timeout: 5))
        app.buttons["picker.market.SOL"].tap()
        XCTAssertTrue(app.buttons["ticket.review"].waitForExistence(timeout: 5))
        for digit in "70" { app.buttons[String(digit)].tap() }
        app.buttons["ticket.review"].tap()
        XCTAssertTrue(app.buttons["review.confirm"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func launch(_ extra: [String] = [], after seconds: String) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments =
            ["-home-state", "standard", "-fixture-move", "DOGE=0.2100", "-fixture-after", seconds] + extra
        app.launchOffline()
        XCTAssertTrue(app.buttons["dock.trade"].waitForExistence(timeout: 10))
        return app
    }
}
