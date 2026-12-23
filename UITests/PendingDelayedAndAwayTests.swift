import XCTest

/// Pending writes, Home delayed, away events and the meter figure.
final class PendingDelayedAndAwayTests: XCTestCase {
    /// An unknown order outlives Review. It shows in Positions as Pending with its hold, then resolves.
    @MainActor
    func testUnknownOrderStaysPendingAfterReviewCloses() {
        let app = launch(["-order-answer", "unknown", "-resolve-after", "30"])
        app.buttons["home.action.trade"].tap()
        app.buttons["picker.market.SOL"].tap()
        for digit in "70" { app.buttons[String(digit)].tap() }
        app.buttons["ticket.review"].tap()
        app.buttons["review.confirm"].tap()
        XCTAssertTrue(
            app.staticTexts["You can close this. It stays in Positions as Pending until it clears."]
                .waitForExistence(timeout: 5))
        app.swipeDown()
        // Leave the ticket and picker, however many screens deep the swipe left the stack.
        let tab = app.buttons["Positions"]
        var steps = 0
        while !tab.waitForExistence(timeout: 2), steps < 4 {
            let back = app.buttons["Back"].firstMatch
            if back.exists { back.tap() } else { app.swipeDown() }
            steps += 1
        }
        tab.tap()
        let pending = app.buttons["positions.pending"]
        XCTAssertTrue(pending.waitForExistence(timeout: 5))
        XCTAssertTrue(pending.label.contains("$70.18 held"))
        keepScreenshot(named: "positions-pending-order")
        let banner = app.buttons["banner"]
        XCTAssertTrue(banner.waitForExistence(timeout: 40))
        XCTAssertEqual(banner.label, "SOL long opened after a delay.")
    }

    /// Home with prices delayed: the status banner, Last updated, and the line ends ", delayed".
    @MainActor
    func testHomeDelayed() {
        let app = launch(["-feed", "stale"])
        XCTAssertTrue(app.descendants(matching: .any)["feed.stale"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["home.lastUpdated"].exists)
        let line = app.buttons["home.safetyLine"]
        XCTAssertTrue(line.exists)
        XCTAssertTrue(line.label.hasPrefix("Caution, under 5% to liquidation. DOGE long, 4.3% to liquidation."))
        XCTAssertTrue(line.label.contains("Prices delayed"))
        keepScreenshot(named: "home-stale")
        line.tap()
        XCTAssertTrue(app.buttons["position.close"].waitForExistence(timeout: 5))
    }

    /// DOGE liquidated while on Home takes Home's slot with the money back.
    @MainActor
    func testLiquidationWhileOnHome() {
        let app = launch(["-mark", "DOGE=0.2100"])
        let line = app.descendants(matching: .any)["home.awayLine"]
        XCTAssertTrue(line.waitForExistence(timeout: 5))
        XCTAssertTrue(line.staticTexts["DOGE liquidated \u{00B7} margin lost"].exists)
        XCTAssertTrue(app.staticTexts["Total equity, $2,199.44"].exists)
        keepScreenshot(named: "home-away-liquidated")
    }

    /// A limit that fills says so wherever the person is, Home included, and a tap opens its position.
    @MainActor
    func testALimitThatFillsSaysSo() {
        let app = launch(["-fixture-move", "SOL=179.50", "-fixture-after", "30"])
        app.buttons["home.action.trade"].tap()
        XCTAssertTrue(app.buttons["picker.market.SOL"].waitForExistence(timeout: 5))
        app.buttons["picker.market.SOL"].tap()
        app.buttons["ticket.kind.Limit"].tap()
        for digit in "180" { app.buttons[String(digit)].tap() }
        app.buttons["ticket.amount"].tap()
        for digit in "70" { app.buttons[String(digit)].tap() }
        app.buttons["ticket.review"].tap()
        XCTAssertTrue(app.buttons["review.confirm"].waitForExistence(timeout: 5))
        app.buttons["review.confirm"].tap()
        XCTAssertTrue(app.buttons["result.done"].waitForExistence(timeout: 10))
        app.buttons["result.done"].tap()
        XCTAssertTrue(app.buttons["positions.order"].waitForExistence(timeout: 5))
        let banner = app.buttons["banner.event"]
        XCTAssertTrue(banner.waitForExistence(timeout: 40))
        XCTAssertEqual(banner.label, "SOL limit long filled at $180.00.")
        keepScreenshot(named: "positions-limit-filled")
        banner.tap()
        XCTAssertTrue(app.buttons["position.close"].waitForExistence(timeout: 5))
    }

    /// An order's screen is open, an event opens another position over it, and then the limit fills: only the order's
    /// screen goes, never the position being read.
    @MainActor
    func testAnOrderThatEndsTakesOnlyItsOwnScreen() {
        let app = launch([
            "-late-liquidation", "DOGE", "-late-liquidation-after", "45", "-fixture-move", "SOL=179.50",
            "-fixture-after", "75",
        ])
        app.buttons["home.action.trade"].tap()
        XCTAssertTrue(app.buttons["picker.market.SOL"].waitForExistence(timeout: 5))
        app.buttons["picker.market.SOL"].tap()
        app.buttons["ticket.kind.Limit"].tap()
        for digit in "180" { app.buttons[String(digit)].tap() }
        app.buttons["ticket.amount"].tap()
        for digit in "70" { app.buttons[String(digit)].tap() }
        app.buttons["ticket.review"].tap()
        app.buttons["review.confirm"].tap()
        XCTAssertTrue(app.buttons["result.done"].waitForExistence(timeout: 10))
        app.buttons["result.done"].tap()
        XCTAssertTrue(app.buttons["positions.order"].waitForExistence(timeout: 5))
        app.buttons["positions.order"].tap()
        XCTAssertTrue(app.buttons["order.cancel"].waitForExistence(timeout: 5))
        let banner = app.buttons["banner.event"]
        XCTAssertTrue(banner.waitForExistence(timeout: 50))
        banner.tap()
        let ending = app.descendants(matching: .any)["position.closed"]
        XCTAssertTrue(ending.waitForExistence(timeout: 5))
        // The limit fills under it.
        XCTAssertTrue(banner.waitForExistence(timeout: 60))
        XCTAssertEqual(banner.label, "SOL limit long filled at $180.00.")
        XCTAssertTrue(ending.exists)
        app.buttons["closed.done"].tap()
        XCTAssertTrue(app.buttons["dock.trade"].waitForExistence(timeout: 5))
    }

    /// The app was closed while DOGE was liquidated: Home opens on While you were away with the sentence.
    @MainActor
    func testWhileYouWereAwayCard() {
        let app = launch(["-mark", "DOGE=0.2100", "-while-away"])
        let card = app.descendants(matching: .any)["home.whileAway"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        XCTAssertTrue(
            card.staticTexts["DOGE long liquidated at $0.2118. Its margin is lost."]
                .exists)
        keepScreenshot(named: "home-while-away-ended")
        // View opens how the position ended and takes the card away.
        XCTAssertEqual(app.buttons["home.whileAway.view"].label, "View position")
        app.buttons["home.whileAway.view"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["position.closed"].waitForExistence(timeout: 5))
        app.buttons["Back"].firstMatch.tap()
        XCTAssertTrue(app.buttons["home.action.trade"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["home.whileAway.view"].exists)
    }

    /// DOGE is liquidated while its added margin is checked: the margin comes back, and one banner says why.
    @MainActor
    func testAddedMarginComesBackAfterALiquidation() {
        let app = launch([
            "-order-answer", "unknown", "-resolve-after", "30", "-fixture-move", "DOGE=0.2100", "-fixture-after", "30",
        ])
        app.buttons["Positions"].tap()
        app.buttons["positions.row.DOGE"].tap()
        app.buttons["position.addMargin"].tap()
        app.buttons["addMargin.chip.Reach Safe"].tap()
        app.buttons["addMargin.confirm"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["position.closed"].waitForExistence(timeout: 45))
        let banner = app.buttons["banner"]
        XCTAssertTrue(banner.waitForExistence(timeout: 45))
        XCTAssertEqual(
            banner.label, "Margin not added. Your DOGE long ended first. $50.00 back to available.")
        keepScreenshot(named: "position-margin-ended-first")
    }

    /// The trade result reads the one phrase.
    @MainActor
    func testResultUsesTheOnePhrase() {
        let app = launch([])
        app.buttons["home.action.trade"].tap()
        app.buttons["picker.market.SOL"].tap()
        for digit in "70" { app.buttons[String(digit)].tap() }
        app.buttons["ticket.review"].tap()
        app.buttons["review.confirm"].tap()
        let phrase = app.descendants(matching: .any)["result.toLiquidation"]
        XCTAssertTrue(phrase.waitForExistence(timeout: 10))
        XCTAssertEqual(phrase.label, "19.5% to liquidation, Safe")
        // The result is behind Review: capture it once the sheet has gone and the meter is drawn.
        XCTAssertTrue(app.buttons["result.done"].waitUntilSettled())
        keepScreenshot(named: "review-opened-grain")
    }

    @MainActor
    private func launch(_ extra: [String]) -> XCUIApplication {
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
