import XCTest

/// Walks the Send USDC flow on the demo account and keeps a screenshot of each step.
final class SendFlowTests: XCTestCase {
    private let address = "0x8f3C2b7E41d09A6c5B1e2F7D3a4C9e0B5d6aA91e"

    @MainActor
    func testSendTwoHundredFifty() {
        let app = launch()
        openSend(in: app)
        type("250", in: app)
        keepScreenshot(named: "send-1-amount")

        app.buttons["Continue"].tap()
        let field =
            app.textViews["send.address"].exists ? app.textViews["send.address"] : app.textFields["send.address"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        keepScreenshot(named: "send-2-address-empty")
        field.tap()
        field.typeText(address + "\n")
        XCTAssertTrue(app.buttons["Continue"].isEnabled)
        XCTAssertFalse(app.staticTexts["Valid Arbitrum address"].exists)
        keepScreenshot(named: "send-4-address-valid")

        app.buttons["Continue"].tap()
        XCTAssertTrue(app.staticTexts["Review"].waitForExistence(timeout: 5))
        XCTAssertTrue(element(containing: address, in: app).exists)
        XCTAssertTrue(element(containing: "$251.00", in: app).exists)
        keepScreenshot(named: "send-5-review")

        app.buttons["send.submit"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["send.result.sent"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["USDC sent"].exists)
        XCTAssertTrue(element(containing: "$1,699.14", in: app).exists)
        keepScreenshot(named: "send-6-sent")

        app.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["Total equity, $2,040.75"].waitForExistence(timeout: 5))
        keepScreenshot(named: "send-7-home-after")
    }

    @MainActor
    func testInvalidAddressDisablesContinue() {
        let app = launch()
        openSend(in: app)
        type("250", in: app)
        app.buttons["Continue"].tap()
        let field =
            app.textViews["send.address"].exists ? app.textViews["send.address"] : app.textFields["send.address"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("0x8f3C2b7E41d0\n")
        XCTAssertTrue(app.descendants(matching: .any)["send.address.invalid"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Continue"].isEnabled)
        keepScreenshot(named: "send-3-address-invalid")
    }

    @MainActor
    func testAboveAvailableDisablesContinue() {
        let app = launch()
        openSend(in: app)
        type("2500", in: app)
        XCTAssertTrue(app.descendants(matching: .any)["send.amount.message"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Continue"].isEnabled)
        keepScreenshot(named: "send-amount-above-available")
        app.buttons["Max"].tap()
        XCTAssertTrue(app.buttons["Continue"].isEnabled)
        keepScreenshot(named: "send-amount-max")
        // The first digit replaces what Max put there.
        type("25", in: app)
        XCTAssertEqual(app.staticTexts["send.amount"].label, "Amount, $25")
    }

    @MainActor
    func testRejectedOffersTryAgain() {
        let app = launch(extra: ["-send-outcome", "rejected"])
        walkToReview(in: app)
        app.buttons["send.submit"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["send.result.rejected"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Try again"].exists)
        keepScreenshot(named: "send-result-rejected")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["Total equity, $2,291.75"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testUnknownMakesNoClaim() {
        let app = launch(extra: ["-send-outcome", "unknown"])
        walkToReview(in: app)
        app.buttons["send.submit"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["send.result.unknown"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Try again"].exists)
        XCTAssertFalse(app.buttons["Done"].exists)
        XCTAssertTrue(app.staticTexts["No answer yet"].exists)
        keepScreenshot(named: "send-result-unknown")
        app.buttons["View wallet"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["wallet.pending"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testZeroBalanceShowsAddFundsOnly() {
        let app = XCUIApplication()
        app.launchArguments = ["-home-state", "zeroBalance"]
        app.launchOffline()
        XCTAssertTrue(app.staticTexts["Total equity, $0.00"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["home.action.addFunds"].exists)
        XCTAssertFalse(app.buttons["home.action.send"].exists)
        XCTAssertFalse(app.buttons["home.action.trade"].exists)
        keepScreenshot(named: "home-zero-balance")
    }

    /// Max leaves nothing available. Total equity is still above zero, so Home keeps its caption and three actions.
    @MainActor
    func testSendingMaxLeavesZeroAvailableAndThreeActions() {
        let app = launch()
        openSend(in: app)
        app.buttons["Max"].tap()
        continueToReview(in: app)
        app.buttons["send.submit"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["send.result.sent"].waitForExistence(timeout: 10))
        app.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["Total equity, $341.61"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["home.available"].label, "$0.00 available")
        for action in ["addFunds", "send", "trade"] { XCTAssertTrue(app.buttons["home.action.\(action)"].exists) }
        keepScreenshot(named: "home-nothing-available")
        // Send says so and offers Add funds, over itself; the money added is there when it leaves.
        openSend(in: app)
        XCTAssertTrue(element(containing: "Nothing available to send.", in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Continue"].exists)
        keepScreenshot(named: "send-nothing-available")
        app.buttons["send.addFunds"].tap()
        XCTAssertTrue(app.buttons["$500"].waitForExistence(timeout: 5))
        app.buttons["$500"].tap()
        app.buttons["addFunds.confirm"].tap()
        XCTAssertTrue(app.buttons["Continue"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["send.available"].label, "$500.00 available")
    }

    /// SOL's take profit fills while Send is open ($104.81 back). The sheet follows the balance, and the send takes
    /// $251.00 from it as it is, so the money that arrived stays.
    @MainActor
    func testMoneyThatArrivesWhileSendIsOpenStays() {
        let app = launch(extra: ["-fixture-move", "SOL=201"])
        openSend(in: app)
        let available = app.staticTexts["send.available"]
        let end = Date().addingTimeInterval(20)
        while available.label != "$2,054.95 available", Date() < end { usleep(200_000) }
        XCTAssertEqual(available.label, "$2,054.95 available")
        fillToReview(in: app)
        app.buttons["send.submit"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["send.result.sent"].waitForExistence(timeout: 10))
        XCTAssertTrue(element(containing: "$1,803.95", in: app).waitForExistence(timeout: 5))
        keepScreenshot(named: "send-sent-after-fill")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["home.available"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["home.available"].label, "$1,803.95 available")
    }

    /// The largest text before the accessibility sizes: the sheet grows, and its button stays on screen.
    @MainActor
    func testSendAtTheLargestUsualText() {
        let app = launch(extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"])
        openSend(in: app)
        type("250", in: app)
        expectOnScreen(app.buttons["Continue"], in: app)
        app.buttons["Continue"].tap()
        let field =
            app.textViews["send.address"].exists ? app.textViews["send.address"] : app.textFields["send.address"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(address + "\n")
        expectOnScreen(app.buttons["Continue"], in: app)
        keepScreenshot(named: "send-address-xxxl")
        app.buttons["Continue"].tap()
        XCTAssertTrue(app.buttons["send.submit"].waitForExistence(timeout: 5))
        expectOnScreen(app.buttons["send.submit"], in: app)
        keepScreenshot(named: "send-review-xxxl")
    }

    @MainActor
    private func expectOnScreen(_ button: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(button.waitUntilSettled())
        XCTAssertTrue(button.isHittable)
        XCTAssertLessThanOrEqual(button.frame.maxY, app.windows.firstMatch.frame.maxY)
    }

    /// SOL's take profit fills with the sheet open: it is told above it, a tap only dismisses it, and what was typed
    /// stays.
    @MainActor
    func testAnEventIsToldOverTheSheet() {
        let app = launch(extra: ["-fixture-move", "SOL=201", "-fixture-after", "15"])
        openSend(in: app)
        type("250", in: app)
        let event = app.buttons["banner.event"]
        XCTAssertTrue(event.waitForExistence(timeout: 30))
        XCTAssertTrue(event.waitUntilSettled())
        XCTAssertTrue(event.isHittable)
        XCTAssertLessThan(event.frame.maxY, app.staticTexts["Send USDC"].frame.minY)
        XCTAssertEqual(app.staticTexts["send.amount"].label, "Amount, $250")
        keepScreenshot(named: "send-event-over-the-sheet")
        event.tap()
        XCTAssertTrue(event.waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["send.amount"].label, "Amount, $250")
        app.buttons["Continue"].tap()
        XCTAssertTrue(app.staticTexts["Arbitrum address"].waitForExistence(timeout: 5))
    }

    // MARK: Helpers

    @MainActor
    private func element(containing text: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    @MainActor
    private func launch(extra: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-home-state", "standard"] + extra
        app.launchOffline()
        XCTAssertTrue(app.staticTexts["Total equity, $2,291.75"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor
    private func openSend(in app: XCUIApplication) {
        app.buttons["home.action.send"].tap()
        XCTAssertTrue(app.staticTexts["Send USDC"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func type(_ digits: String, in app: XCUIApplication) {
        for digit in digits { app.buttons[String(digit)].tap() }
    }

    @MainActor
    private func walkToReview(in app: XCUIApplication) {
        openSend(in: app)
        fillToReview(in: app)
    }

    @MainActor
    private func fillToReview(in app: XCUIApplication) {
        type("250", in: app)
        continueToReview(in: app)
    }

    @MainActor
    private func continueToReview(in app: XCUIApplication) {
        app.buttons["Continue"].tap()
        let field =
            app.textViews["send.address"].exists ? app.textViews["send.address"] : app.textFields["send.address"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(address + "\n")
        app.buttons["Continue"].tap()
        XCTAssertTrue(app.staticTexts["Review"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func keepScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
