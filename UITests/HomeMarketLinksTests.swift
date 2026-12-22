import XCTest

/// Everything on Home that names a market opens it, and Back returns to Home (flows.md §2 and §7).
final class HomeMarketLinksTests: XCTestCase {
    @MainActor
    func testRewardMoversBannerAndRowOpenTheirMarket() {
        let app = launch()
        let links = [
            ("home.reward.XRP", "+5 USDC, Trade XRP", "XRP"),
            ("home.mover.AVAX", "AVAX-USD, +14.20% in 24 hours", "Avalanche"),
            ("home.mover.LDO", "LDO-USD, \u{2212}14.91% in 24 hours", "Lido DAO"),
            ("home.banner", "Trade ETH perpetuals. Long or short ETH-USD from $10 of margin.", "Ethereum"),
            ("home.market.BTC", "Bitcoin, BTC, up to 80X", "Bitcoin"),
        ]
        for (identifier, label, market) in links {
            let link = app.buttons[identifier]
            XCTAssertTrue(link.waitForExistence(timeout: 5), identifier)
            XCTAssertTrue(link.label.hasPrefix(label), link.label)
            scrollIntoView(link, in: app)
            link.tap()
            XCTAssertTrue(app.buttons["market.long"].waitForExistence(timeout: 5), identifier)
            let title = app.descendants(matching: .any)
                .matching(NSPredicate(format: "label CONTAINS %@", market)).firstMatch
            XCTAssertTrue(title.exists, market)
            app.buttons["Back"].firstMatch.tap()
            XCTAssertTrue(app.buttons["home.action.trade"].waitForExistence(timeout: 5), identifier)
        }
    }

    @MainActor
    func testViewAllOpensTheMarketsTab() {
        let app = launch()
        let link = app.buttons["home.viewAll"]
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        XCTAssertEqual(link.label, "View all markets")
        scrollIntoView(link, in: app)
        keepScreenshot(named: "home-movers-banner")
        link.tap()
        XCTAssertTrue(app.buttons["markets.market.BTC"].waitForExistence(timeout: 5))
    }

    /// Three movers across at 402 pt, the last one whole: its change ends inside the 16 pt side.
    @MainActor
    func testMoversFitAcross() {
        let app = launch()
        let right = app.windows.firstMatch.frame.maxX
        for (first, last) in [("SUI", "NEAR"), ("RENDER", "TIA")] {
            let start = app.buttons["home.mover.\(first)"]
            let end = app.buttons["home.mover.\(last)"]
            XCTAssertTrue(end.waitForExistence(timeout: 5))
            XCTAssertEqual(start.frame.midY, end.frame.midY, accuracy: 1, last)
            XCTAssertLessThanOrEqual(end.frame.maxX, right - 15, last)
        }
    }

    // MARK: Helpers

    /// Scrolls until the element is clear of the dock.
    @MainActor
    private func scrollIntoView(_ element: XCUIElement, in app: XCUIApplication) {
        let fold = app.windows.firstMatch.frame.maxY - 140
        var swipes = 0
        while element.frame.maxY > fold, swipes < 6 {
            app.swipeUp(velocity: .slow)
            swipes += 1
        }
        // A tap on a list still moving only stops it.
        element.waitUntilSettled()
    }

    @MainActor
    private func launch() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-home-state", "standard"]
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
