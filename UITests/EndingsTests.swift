import XCTest

/// Positions that end by themselves: on their own screen, and on the result that has just said they opened.
final class EndingsTests: XCTestCase {
    @MainActor
    func testATakeProfitOnItsOwnScreen() {
        let app = launch("SOL=201", after: "20")
        openPosition("SOL", in: app)
        ScriptedMoment.move.play()
        expect("SOL take profit filled", "+$34.63, result after fees", in: app, timeout: 40)
        XCTAssertTrue(app.descendants(matching: .any)["Price, $200.64"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["Back to available, $104.81"].exists)
        leave("closed.done", screenshot: "ending-take-profit", in: app)
    }

    @MainActor
    func testAStopLossOnItsOwnScreen() {
        let app = launch("SOL=173", after: "20")
        openPosition("SOL", in: app)
        ScriptedMoment.move.play()
        expect("SOL stop loss filled", nil, in: app, timeout: 40)
        XCTAssertTrue(app.descendants(matching: .any)["Price, $173.28"].exists)
        leave("closed.done", screenshot: "ending-stop-loss", in: app)
    }

    @MainActor
    func testALiquidationOnItsOwnScreen() {
        let app = launch("DOGE=0.2100", after: "20")
        openPosition("DOGE", in: app)
        ScriptedMoment.move.play()
        expect("DOGE long liquidated", "\u{2212}$200.00, margin lost", in: app, timeout: 40)
        XCTAssertTrue(app.staticTexts["Your other funds were not affected."].exists)
        leave("closed.done", screenshot: "ending-liquidated", in: app)
    }

    /// The price passes the stop while "Long SOL opened" is on screen: that screen says how it ended, once.
    @MainActor
    func testAnOpeningTurnsIntoItsStopLoss() {
        let app = launch("SOL=184.00", after: "45")
        openSOL(["autoClose.sl.price": "185"], in: app)
        waitUntilOpened(app)
        ScriptedMoment.move.play()
        // The example position keeps its own stop, at $173.28.
        expect("SOL stop loss filled", nil, in: app, timeout: 50, overAnother: true)
        leave("result.done", screenshot: "opened-turns-stop-loss", in: app)
    }

    @MainActor
    func testAnOpeningTurnsIntoItsTakeProfit() {
        let app = launch("SOL=190.00", after: "45")
        openSOL(["autoClose.tp.price": "189"], in: app)
        waitUntilOpened(app)
        ScriptedMoment.move.play()
        expect("SOL take profit filled", nil, in: app, timeout: 50, overAnother: true)
        leave("result.done", screenshot: "opened-turns-take-profit", in: app)
    }

    /// At 25X the liquidation price is $180.47. The example position is far from its own.
    @MainActor
    func testAnOpeningTurnsIntoItsLiquidation() {
        let app = launch("SOL=180.00", after: "45")
        openSOL([:], leverage: "Max", in: app)
        waitUntilOpened(app)
        ScriptedMoment.move.play()
        expect("SOL long liquidated", "\u{2212}$70.00, margin lost", in: app, timeout: 50, overAnother: true)
        leave("result.done", screenshot: "opened-turns-liquidated", in: app)
    }

    // MARK: Helpers

    /// The opening plays whole, at its own pace, before anything happens to the position.
    @MainActor
    private func waitUntilOpened(_ app: XCUIApplication) {
        XCTAssertTrue(app.staticTexts["Long SOL opened"].appears(within: 10))
        XCTAssertTrue(app.descendants(matching: .any)["Margin, $70.00"].appears(within: 5))
        XCTAssertTrue(app.buttons["result.done"].waitUntilSettled())
        sleep(1)
    }

    @MainActor
    private func expect(
        _ title: String, _ figure: String?, in app: XCUIApplication, timeout: TimeInterval, overAnother: Bool = false
    ) {
        XCTAssertTrue(app.staticTexts[title].appears(within: timeout))
        if let figure { XCTAssertEqual(app.descendants(matching: .any)["ending.figure"].label, figure) }
        // Nothing goes on saying how far it was, nothing tells it twice, and there is one way out.
        XCTAssertTrue(app.descendants(matching: .any)["result.toLiquidation"].disappears(within: 3))
        XCTAssertFalse(app.buttons["result.view"].exists)
        // The result of an opening lies over the ticket it came from. The app takes that one away from VoiceOver and
        // from the finger, but a test still finds it, so there its Back says nothing.
        if !overAnother { XCTAssertFalse(app.buttons["Back"].exists) }
        XCTAssertFalse(app.buttons["banner.event"].exists)
    }

    /// Done goes to Positions, where no banner is left to say it again, and Home has no line for it.
    @MainActor
    private func leave(_ done: String, screenshot: String, in app: XCUIApplication) {
        let button = app.buttons[done]
        XCTAssertTrue(button.waitUntilSettled())
        XCTAssertTrue(button.isHittable)
        keepScreenshot(named: screenshot)
        button.tap()
        XCTAssertTrue(app.staticTexts["positions.summary"].appears(within: 5))
        XCTAssertFalse(app.buttons["banner.event"].appears(within: 2))
        app.buttons["Home"].tap()
        XCTAssertTrue(app.buttons["home.action.trade"].appears(within: 5))
        XCTAssertFalse(app.descendants(matching: .any)["home.awayLine"].exists)
    }

    @MainActor
    private func openPosition(_ ticker: String, in app: XCUIApplication) {
        app.buttons["Positions"].tap()
        XCTAssertTrue(app.buttons["positions.row.\(ticker)"].appears(within: 5))
        app.buttons["positions.row.\(ticker)"].tap()
        XCTAssertTrue(app.buttons["position.close"].appears(within: 5))
    }

    /// A SOL long of $70, with the prices typed in Auto close.
    @MainActor
    private func openSOL(_ prices: [String: String], leverage: String? = nil, in app: XCUIApplication) {
        app.buttons["dock.trade"].tap()
        XCTAssertTrue(app.buttons["picker.market.SOL"].appears(within: 5))
        app.buttons["picker.market.SOL"].tap()
        XCTAssertTrue(app.buttons["ticket.review"].appears(within: 5))
        for digit in "70" { app.buttons[String(digit)].tap() }
        if let leverage {
            app.buttons["ticket.leverage"].tap()
            XCTAssertTrue(app.buttons["leverage.chip.\(leverage)"].appears(within: 5))
            app.buttons["leverage.chip.\(leverage)"].tap()
            app.buttons["leverage.done"].tap()
        }
        if !prices.isEmpty {
            app.switches["ticket.autoClose"].tap()
            XCTAssertTrue(app.buttons["autoClose.set"].appears(within: 5))
            for (field, price) in prices {
                app.buttons[field].tap()
                for digit in price { app.buttons["autoClose.key.\(digit)"].tap() }
            }
            app.buttons["autoClose.set"].tap()
        }
        app.buttons["ticket.review"].tap()
        XCTAssertTrue(app.buttons["review.confirm"].appears(within: 5))
        app.buttons["review.confirm"].tap()
    }

    @MainActor
    private func launch(_ move: String, after seconds: String) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-home-state", "standard", "-fixture-move", move, "-fixture-after", seconds]
        app.launchOffline()
        XCTAssertTrue(app.buttons["dock.trade"].appears(within: 10))
        return app
    }
}
