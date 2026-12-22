import XCTest

/// The opening: the splash, then Home by itself, with every figure final from its first frame.
final class SplashTests: XCTestCase {
    @MainActor
    func testSplashGoesOnToHome() {
        let app = launch(["-splash"])
        let trade = app.buttons["home.action.trade"]
        XCTAssertTrue(trade.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Total equity, $2,291.75"].exists)
        XCTAssertTrue(trade.waitUntilSettled())
        XCTAssertFalse(app.descendants(matching: .any)["splash"].exists)
        trade.tap()
        XCTAssertTrue(app.buttons["picker.market.SOL"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testSplashOnScreen() {
        let app = launch(["-splash-hold"])
        XCTAssertTrue(app.descendants(matching: .any)["splash"].waitForExistence(timeout: 10))
        // The mark takes 750 ms to come in.
        sleep(1)
        XCTAssertFalse(app.buttons["home.action.trade"].exists)
        keepScreenshot(named: "splash")
    }

    @MainActor
    func testReduceMotionOpensOnHomeToo() {
        let app = launch(["-splash", "-reduce-motion"])
        XCTAssertTrue(app.buttons["home.action.trade"].waitForExistence(timeout: 10))
        keepScreenshot(named: "home-after-splash-reduce-motion")
    }

    @MainActor
    private func launch(_ extra: [String]) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-home-state", "standard"] + extra
        app.launchOffline()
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
