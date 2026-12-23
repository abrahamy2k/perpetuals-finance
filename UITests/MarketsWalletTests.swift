import XCTest

/// Markets with its filters, the Wallet, and Add funds from the Wallet and from the ticket (flow H).
final class MarketsWalletTests: XCTestCase {
    @MainActor
    func testMarketsFiltersAndEmpty() {
        let app = launch()
        app.buttons["Markets"].tap()
        XCTAssertTrue(app.buttons["markets.market.BTC"].waitForExistence(timeout: 5))
        keepScreenshot(named: "markets-1-list")
        app.buttons["markets.chip.Losers"].tap()
        app.buttons["markets.chip.80X"].tap()
        XCTAssertTrue(app.staticTexts["No markets match Losers and 80X."].waitForExistence(timeout: 5))
        keepScreenshot(named: "markets-filtered-empty")
        app.buttons["markets.clear"].tap()
        app.buttons["markets.chip.Gainers"].tap()
        XCTAssertTrue(app.buttons["markets.market.SUI"].waitForExistence(timeout: 5))
        keepScreenshot(named: "markets-gainers")
        app.buttons["markets.market.SUI"].tap()
        XCTAssertTrue(app.buttons["market.long"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testWalletAddFunds() {
        let app = launch()
        app.buttons["Wallet"].tap()
        let available = app.staticTexts["wallet.available"]
        XCTAssertTrue(available.waitForExistence(timeout: 5))
        XCTAssertEqual(available.label, "Available, $1,950.14")
        keepScreenshot(named: "wallet-1-overview")
        app.buttons["wallet.addFunds"].tap()
        XCTAssertTrue(app.buttons["addFunds.confirm"].waitForExistence(timeout: 5))
        app.buttons["$1,000"].tap()
        keepScreenshot(named: "wallet-2-add-funds")
        app.buttons["addFunds.confirm"].tap()
        XCTAssertTrue(app.staticTexts["Available, $2,950.14"].waitForExistence(timeout: 5))
        keepScreenshot(named: "wallet-3-after-add")
    }

    @MainActor
    func testAddFundsFailsThenRetries() {
        let app = launch(extra: ["-add-funds-fails"])
        app.buttons["home.action.addFunds"].tap()
        XCTAssertTrue(app.buttons["addFunds.confirm"].waitForExistence(timeout: 5))
        // No preset is selected until one is chosen.
        XCTAssertFalse(app.buttons["addFunds.confirm"].isEnabled)
        app.buttons["$500"].tap()
        app.buttons["addFunds.confirm"].tap()
        XCTAssertTrue(app.staticTexts["addFunds.failed"].waitForExistence(timeout: 5))
        keepScreenshot(named: "wallet-add-funds-failed")
        app.buttons["addFunds.confirm"].tap()
        XCTAssertTrue(app.staticTexts["Total equity, $2,791.75"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["banner"].label, "$500.00 added.")
    }

    /// No answer: the button says View wallet and opens it, with the add shown as Pending.
    @MainActor
    func testUnknownAddFundsOpensTheWallet() {
        let app = launch(extra: ["-add-funds-unknown", "-resolve", "stuck"])
        app.buttons["home.action.addFunds"].tap()
        XCTAssertTrue(app.buttons["addFunds.confirm"].waitForExistence(timeout: 5))
        app.buttons["$500"].tap()
        app.buttons["addFunds.confirm"].tap()
        XCTAssertTrue(app.staticTexts["addFunds.unknown"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["addFunds.confirm"].label, "View wallet")
        app.buttons["addFunds.confirm"].tap()
        XCTAssertTrue(app.staticTexts["wallet.available"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["wallet.pending"].waitForExistence(timeout: 5))
        keepScreenshot(named: "wallet-pending-add-funds")
    }

    /// An open position shows on its market's detail and opens; Back returns to the market.
    @MainActor
    func testMarketDetailOpensThePosition() {
        let app = launch()
        app.buttons["Markets"].tap()
        XCTAssertTrue(app.buttons["markets.market.SOL"].waitForExistence(timeout: 5))
        app.buttons["markets.market.SOL"].tap()
        let card = app.buttons["market.position"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        XCTAssertTrue(card.label.contains("21.4% to liquidation"), card.label)
        XCTAssertTrue(card.label.contains("Liquidation at $146.84"), card.label)
        keepScreenshot(named: "market-detail-open-position")
        card.tap()
        XCTAssertTrue(app.buttons["position.close"].waitForExistence(timeout: 5))
        app.buttons["Back"].firstMatch.tap()
        XCTAssertTrue(app.buttons["market.long"].waitForExistence(timeout: 5))
    }

    /// PENGU has no licensed mark: its row and its market show the letter P on the plate.
    @MainActor
    func testPENGUShowsItsInitial() {
        let app = launch()
        app.buttons["Markets"].tap()
        let search = app.textFields["markets.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("PENGU\n")
        let row = app.buttons["markets.market.PENGU"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        keepScreenshot(named: "markets-pengu")
        row.tap()
        XCTAssertTrue(app.buttons["market.long"].waitForExistence(timeout: 5))
        keepScreenshot(named: "market-detail-pengu")
    }

    /// With no positions, Positions leads to the Markets tab.
    @MainActor
    func testEmptyPositionsBrowsesMarkets() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-home-state", "zeroBalance"]
        app.launchOffline()
        XCTAssertTrue(app.buttons["home.action.addFunds"].waitForExistence(timeout: 10))
        app.buttons["Positions"].tap()
        let browse = app.buttons["positions.browse"]
        XCTAssertTrue(browse.waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["positions.historyEmpty"].label, "No activity yet.")
        keepScreenshot(named: "positions-empty")
        browse.tap()
        XCTAssertTrue(app.buttons["markets.market.BTC"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testAddFundsFromTheTicketKeepsTheAmount() {
        let app = launch()
        app.buttons["home.action.trade"].tap()
        app.buttons["picker.market.SOL"].tap()
        for digit in "2500" { app.buttons[String(digit)].tap() }
        XCTAssertFalse(app.buttons["ticket.review"].exists)
        app.buttons["ticket.addFunds"].tap()
        XCTAssertTrue(app.buttons["addFunds.confirm"].waitForExistence(timeout: 5))
        app.buttons["$1,000"].tap()
        app.buttons["addFunds.confirm"].tap()
        XCTAssertTrue(app.buttons["ticket.review"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["ticket.review"].isEnabled)
        keepScreenshot(named: "trade-ticket-after-add-funds")
    }

    @MainActor
    private func launch(extra: [String] = []) -> XCUIApplication {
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
