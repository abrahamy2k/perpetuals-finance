import XCTest

/// The trade entry: market picker, market detail, ticket and the Leverage sheet, with screenshots.
final class TradeFlowTests: XCTestCase {
    @MainActor
    func testSOLLongToLeverageMax() {
        let app = launch()
        app.buttons["home.action.trade"].tap()
        XCTAssertTrue(app.buttons["picker.market.SOL"].waitForExistence(timeout: 5))
        keepScreenshot(named: "trade-1-picker")

        // The picker opens the ticket, Long preselected.
        app.buttons["picker.market.SOL"].tap()
        XCTAssertTrue(app.buttons["ticket.review"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["ticket.side.Long"].isSelected)
        XCTAssertFalse(app.buttons["ticket.review"].isEnabled)
        XCTAssertEqual(line(in: app), "$1,950.14 available")
        keepScreenshot(named: "trade-3-ticket-empty")

        type("70", in: app)
        XCTAssertEqual(line(in: app), "19.5% to liquidation at $150.55")
        XCTAssertTrue(app.buttons["ticket.review"].isEnabled)
        keepScreenshot(named: "trade-4-ticket-amount")

        app.buttons["ticket.leverage"].tap()
        XCTAssertTrue(app.buttons["leverage.done"].waitForExistence(timeout: 5))
        keepScreenshot(named: "trade-5-leverage-5x")

        app.buttons["leverage.chip.Max"].tap()
        XCTAssertTrue(app.staticTexts["25X"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Caution"].waitForExistence(timeout: 5))
        keepScreenshot(named: "trade-6-leverage-25x-caution")

        app.buttons["leverage.done"].tap()
        XCTAssertEqual(line(in: app), "3.5% to liquidation at $180.47")
        keepScreenshot(named: "trade-7-ticket-25x")
    }

    @MainActor
    func testRulerChipsAndDoneNeverMove() {
        let app = launch()
        openSOLTicket(in: app)
        type("70", in: app)
        app.buttons["ticket.leverage"].tap()
        let ruler = app.descendants(matching: .any)["leverage.ruler"]
        XCTAssertTrue(ruler.waitForExistence(timeout: 5))
        let done = app.buttons["leverage.done"]
        let card = app.descendants(matching: .any)["leverage.card"]
        sleep(1)
        let safeRuler = ruler.frame.minY
        let safeDone = done.frame.minY
        let safeCard = card.frame.height
        let close = app.buttons["Close"].firstMatch
        let safeClose = close.frame.minY
        app.buttons["leverage.chip.Max"].tap()
        XCTAssertTrue(app.staticTexts["Caution"].waitForExistence(timeout: 5))
        sleep(1)
        XCTAssertEqual(ruler.frame.minY, safeRuler, accuracy: 0.5)
        XCTAssertEqual(done.frame.minY, safeDone, accuracy: 0.5)
        // The sheet keeps its height, and its header with it.
        XCTAssertEqual(close.frame.minY, safeClose, accuracy: 0.5)
        // The card grows by its reason line (28 pt in the layout); the accessibility frame follows its content.
        XCTAssertGreaterThan(card.frame.height - safeCard, 20)
        // iOS 26 draws a partial-detent sheet as floating glass, inset from the screen edges, which scales its
        // content on screen (0.96 at 402 pt). The layout is measured in the sheet's own points: the ruler's
        // frame is 132 in the layout, so its on-screen height gives the scale.
        let size = app.staticTexts["leverage.size"]
        let chips = app.buttons["leverage.chip.Min"]
        let scale = ruler.frame.height / 132
        let frames = "scale \(scale) size \(size.frame) ruler \(ruler.frame) chips \(chips.frame) done \(done.frame)"
        // §14.6: size line to chips is value-to-ruler 4 + ruler 132 + 16.
        XCTAssertEqual((chips.frame.minY - size.frame.maxY) / scale, 152, accuracy: 1, frames)
        // Chips 44, 16, then Done 8 pt lower: Done's top is 68 under the chips' top, and its bottom sits 8 pt
        // above the sheet's bottom content edge (Figma at 874: chips 716, Done 784).
        XCTAssertEqual((done.frame.minY - chips.frame.minY) / scale, 68, accuracy: 1, frames)
        keepScreenshot(named: "trade-leverage-25x-expanded")
    }

    @MainActor
    func testReviewOpensThePosition() {
        let app = launch()
        openSOLTicket(in: app)
        type("70", in: app)
        app.buttons["ticket.review"].tap()
        let confirm = app.buttons["review.confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        XCTAssertEqual(confirm.label, "Open long \u{00B7} $70")
        keepScreenshot(named: "trade-8-review")
        confirm.tap()
        XCTAssertTrue(app.staticTexts["Long SOL opened"].waitForExistence(timeout: 10))
        // The rows come in once the distance is drawn.
        XCTAssertTrue(app.descendants(matching: .any)["Size, $350.00"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["result.done"].waitUntilSettled())
        XCTAssertGreaterThan(app.buttons["result.done"].frame.minY, app.windows.firstMatch.frame.maxY - 140)
        keepScreenshot(named: "trade-9-result")
        app.buttons["result.done"].tap()
        XCTAssertTrue(app.buttons["positions.row.SOL"].waitForExistence(timeout: 5))
        app.buttons["Home"].waitUntilSettled()
        app.buttons["Home"].tap()
        // $2,291.75 less the $0.18 fee: margin moves into the position, so equity drops by the fee only.
        XCTAssertTrue(app.staticTexts["Total equity, $2,291.57"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testRejectedThenRetryFills() {
        let app = launch(extra: ["-order-answer", "rejected"])
        openSOLTicket(in: app)
        type("70", in: app)
        app.buttons["ticket.review"].tap()
        app.buttons["review.confirm"].tap()
        XCTAssertTrue(app.buttons["Try again"].waitForExistence(timeout: 10))
        keepScreenshot(named: "trade-review-rejected")
        app.buttons["Try again"].tap()
        app.buttons["review.confirm"].tap()
        XCTAssertTrue(app.staticTexts["Long SOL opened"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testLimitWithSizeSwitch() {
        let app = launch()
        openSOLTicket(in: app)
        app.buttons["ticket.kind.Limit"].tap()
        // It starts 0.5% from $187.01, on the side of the order.
        XCTAssertTrue(app.staticTexts["Opens if SOL reaches $186.07"].waitForExistence(timeout: 5))
        app.buttons["ticket.side.Short"].tap()
        XCTAssertTrue(app.staticTexts["Opens if SOL reaches $187.95"].waitForExistence(timeout: 5))
        app.buttons["ticket.side.Long"].tap()
        XCTAssertTrue(app.staticTexts["Opens if SOL reaches $186.07"].waitForExistence(timeout: 5))
        // The starting price is selected: the first key replaces it.
        type("180", in: app)
        XCTAssertTrue(app.staticTexts["Opens if SOL reaches $180.00"].waitForExistence(timeout: 5))
        app.buttons["ticket.amount"].tap()
        type("70", in: app)
        XCTAssertEqual(line(in: app), "19.5% to liquidation at $144.90")
        keepScreenshot(named: "trade-ticket-limit")
        app.buttons["ticket.switch"].tap()
        XCTAssertEqual(app.buttons["ticket.amount"].label, "Size, $350")
        keepScreenshot(named: "trade-ticket-size-mode")
        app.buttons["ticket.review"].tap()
        XCTAssertEqual(app.buttons["review.confirm"].label, "Place limit long \u{00B7} $70")
        app.buttons["review.confirm"].tap()
        XCTAssertTrue(app.staticTexts["Limit long placed"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["result.done"].waitUntilSettled())
        keepScreenshot(named: "trade-result-limit")
    }

    /// While the order is being sent its sheet waits: the cross cannot lose it.
    @MainActor
    func testReviewWaitsForItsAnswer() {
        let app = launch()
        openSOLTicket(in: app)
        type("70", in: app)
        app.buttons["ticket.review"].tap()
        XCTAssertTrue(app.buttons["review.confirm"].waitForExistence(timeout: 5))
        let cross = app.buttons["Close"].firstMatch
        let place = cross.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        XCTAssertTrue(cross.isEnabled)
        app.buttons["review.confirm"].tap()
        // By its place, with no lookup: the answer comes in 1.2 s.
        place.tap()
        XCTAssertTrue(app.staticTexts["Long SOL opened"].waitForExistence(timeout: 10))
    }

    /// A limit on the wrong side of the price would open at once, at the worse price: it cannot be reviewed.
    @MainActor
    func testALimitOnTheWrongSideIsRefused() {
        let app = launch()
        openSOLTicket(in: app)
        app.buttons["ticket.kind.Limit"].tap()
        type("190", in: app)
        app.buttons["ticket.amount"].tap()
        type("70", in: app)
        let note = "SOL is already below $190.00. Set a lower price or use Market."
        XCTAssertTrue(app.staticTexts[note].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["ticket.review"].isEnabled)
        keepScreenshot(named: "trade-ticket-limit-wrong-side")
        // The same price is on the right side for a short.
        app.buttons["ticket.side.Short"].tap()
        XCTAssertTrue(app.staticTexts[note].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["ticket.review"].isEnabled)
    }

    /// A limit order whose answer comes late, with Review open, reads as placed and waits in Orders, once.
    @MainActor
    func testALateLimitReadsAsPlaced() {
        let app = launch(extra: ["-order-answer", "unknown", "-resolve-after", "5"])
        openSOLTicket(in: app)
        app.buttons["ticket.kind.Limit"].tap()
        type("180", in: app)
        app.buttons["ticket.amount"].tap()
        type("70", in: app)
        app.buttons["ticket.review"].tap()
        app.buttons["review.confirm"].tap()
        XCTAssertTrue(app.staticTexts["Limit long placed"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["result.view"].waitUntilSettled())
        XCTAssertEqual(app.buttons["result.view"].label, "View order")
        app.buttons["result.view"].tap()
        let cancel = app.buttons.matching(identifier: "positions.order.cancel")
        XCTAssertTrue(cancel.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(cancel.count, 1)
    }

    @MainActor
    func testAutoCloseChipsAndError() {
        let app = launch()
        openSOLTicket(in: app)
        type("70", in: app)
        app.switches["ticket.autoClose"].tap()
        XCTAssertTrue(app.buttons["autoClose.set"].waitForExistence(timeout: 5))
        app.buttons["+50%"].tap()
        XCTAssertTrue(app.staticTexts["Gain $35.00 before fees"].waitForExistence(timeout: 5))
        app.buttons["autoClose.sl.price"].tap()
        for digit in "190" { app.buttons["autoClose.key.\(digit)"].tap() }
        XCTAssertFalse(app.buttons["autoClose.set"].isEnabled)
        // The error takes three lines: the fields scroll and the keypad's last row stays whole on screen.
        XCTAssertLessThan(app.buttons["autoClose.key.0"].frame.maxY, app.windows.firstMatch.frame.maxY)
        keepScreenshot(named: "trade-autoclose-error")
        app.buttons["\u{2212}25%"].tap()
        XCTAssertTrue(app.staticTexts["Lose $17.50 before fees"].waitForExistence(timeout: 5))
        keepScreenshot(named: "trade-autoclose-filled")
        app.buttons["autoClose.set"].tap()
        XCTAssertTrue(app.buttons["TP $205.71 \u{00B7} SL $177.66"].waitForExistence(timeout: 5))
        keepScreenshot(named: "trade-ticket-autoclose")
    }

    @MainActor
    func testBTCFromThePlusReachesDanger() {
        let app = launch()
        app.buttons["dock.trade"].tap()
        let search = app.textFields["picker.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("Bitcoin")
        XCTAssertTrue(app.buttons["picker.market.BTC"].waitForExistence(timeout: 5))
        keepScreenshot(named: "trade-picker-search")
        app.buttons["picker.market.BTC"].tap()
        type("70", in: app)
        app.buttons["ticket.leverage"].tap()
        XCTAssertTrue(app.buttons["leverage.chip.Max"].waitForExistence(timeout: 5))
        app.buttons["leverage.chip.Max"].tap()
        XCTAssertTrue(app.staticTexts["Danger"].waitForExistence(timeout: 5))
        keepScreenshot(named: "trade-leverage-btc-80x-danger")
    }

    @MainActor
    func testAboveAvailable() {
        let app = launch()
        openSOLTicket(in: app)
        type("2500", in: app)
        let note = app.descendants(matching: .any)["ticket.note"]
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        XCTAssertTrue(note.label.contains("You have $1,950.14 available."))
        // Add funds takes Review's place, once.
        XCTAssertEqual(app.buttons.matching(identifier: "ticket.addFunds").count, 1)
        XCTAssertFalse(app.buttons["ticket.review"].exists)
        keepScreenshot(named: "trade-ticket-above-available")
    }

    /// The margin fits and its fee does not: the ticket says what the order needs and offers Add funds.
    @MainActor
    func testOnlyTheFeeDoesNotFit() {
        let app = launch()
        openSOLTicket(in: app)
        type("1950", in: app)
        let note = app.descendants(matching: .any)["ticket.note"]
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        XCTAssertTrue(
            note.label.contains(
                "You have $1,950.14 available. This order needs $1,954.88 with its fee."))
        XCTAssertTrue(app.buttons["ticket.addFunds"].isEnabled)
        XCTAssertFalse(app.buttons["ticket.review"].exists)
        keepScreenshot(named: "trade-ticket-fee-above-available")
    }

    @MainActor
    func testStepperAtAccessibilitySizes() {
        let app = launch(extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        openSOLTicket(in: app)
        type("70", in: app)
        app.buttons["ticket.leverage"].tap()
        XCTAssertTrue(app.buttons["Raise leverage"].waitForExistence(timeout: 5))
        app.buttons["Raise leverage"].tap()
        keepScreenshot(named: "trade-leverage-ax-stepper")
    }

    // MARK: Helpers

    @MainActor
    private func launch(extra: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-home-state", "standard"] + extra
        app.launchOffline()
        XCTAssertTrue(app.buttons["home.action.trade"].waitForExistence(timeout: 10))
        return app
    }

    /// + then SOL then Short is one tap on the ticket; switching keeps the amount (flows.md §5 B, v2.5).
    @MainActor
    func testSwitchToShortOnTheTicket() {
        let app = launch()
        openSOLTicket(in: app)
        for digit in "70" { app.buttons[String(digit)].tap() }
        XCTAssertEqual(line(in: app), "19.5% to liquidation at $150.55")
        app.buttons["ticket.side.Short"].tap()
        XCTAssertTrue(app.buttons["ticket.side.Short"].isSelected)
        XCTAssertEqual(line(in: app), "19.5% to liquidation at $223.47")
        keepScreenshot(named: "trade-ticket-short")
    }

    @MainActor
    private func openSOLTicket(in app: XCUIApplication) {
        app.buttons["home.action.trade"].tap()
        XCTAssertTrue(app.buttons["picker.market.SOL"].waitForExistence(timeout: 5))
        app.buttons["picker.market.SOL"].tap()
        XCTAssertTrue(app.buttons["ticket.review"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func line(in app: XCUIApplication) -> String {
        app.descendants(matching: .any)["ticket.line"].label
    }

    @MainActor
    private func type(_ digits: String, in app: XCUIApplication) {
        for digit in digits { app.buttons[String(digit)].tap() }
    }

    @MainActor
    private func keepScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
