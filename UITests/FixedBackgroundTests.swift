import XCTest

/// The light behind a screen is pinned to it: the content passes over it, and nothing moves it. Read on the pixels of
/// the left edge, where a screen draws its background and nothing else.
final class FixedBackgroundTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = true
    }

    @MainActor
    func testHomeStaysAsItsContentAndItsCarouselMove() {
        let app = launch()
        let rest = margin()
        let card = app.buttons["home.reward.JUP"]
        let (top, bottom) = (Int(card.frame.minY) - Self.top - 8, Int(card.frame.maxY) - Self.top + 8)
        card.swipeLeft()
        // The cards now cross the margin: the light is read above and below them.
        let moved = margin()
        assertStill(rest[..<top], moved[..<top], "Home, above the carousel")
        assertStill(rest[bottom...], moved[bottom...], "Home, under the carousel")
        app.buttons["home.reward.ETH"].swipeRight()
        assertStill(rest, "Home, with the carousel back")
        app.swipeUp(velocity: .slow)
        assertStill(rest, "Home, scrolled")
        app.swipeUp()
        app.swipeUp()
        assertStill(rest, "Home, at its end")
    }

    @MainActor
    func testTheOtherTabsStayAsTheirContentMoves() {
        let app = launch()
        for tab in ["Markets", "Positions", "Wallet"] {
            app.buttons[tab].tap()
            assertStillOnScroll(app, tab)
        }
    }

    @MainActor
    func testTheScreensAboveStayAsTheirContentMoves() {
        let app = launch()
        app.buttons["Markets"].tap()
        app.buttons["markets.market.SOL"].tap()
        XCTAssertTrue(app.buttons["market.long"].waitForExistence(timeout: 5))
        assertStillOnScroll(app, "Market")
        app.buttons["market.long"].tap()
        XCTAssertTrue(app.buttons["ticket.review"].waitForExistence(timeout: 5))
        for digit in "70" { app.buttons[String(digit)].tap() }
        assertStillOnScroll(app, "Ticket", from: app.buttons["ticket.leverage"])
        app.buttons["ticket.review"].tap()
        XCTAssertTrue(app.buttons["review.confirm"].waitUntilSettled())
        app.buttons["review.confirm"].tap()
        XCTAssertTrue(app.buttons["result.done"].waitForExistence(timeout: 10))
        assertStillOnScroll(app, "Result")
        app.buttons["result.done"].tap()
        app.buttons["positions.row.DOGE"].tap()
        XCTAssertTrue(app.buttons["position.close"].waitForExistence(timeout: 5))
        assertStillOnScroll(app, "Position")
    }

    // MARK: Reading the margin

    private static let top = 130
    private static let height = 570

    @MainActor
    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-home-state", "standard"]
        app.launch()
        XCTAssertTrue(app.buttons["home.action.trade"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor
    private func assertStillOnScroll(_ app: XCUIApplication, _ screen: String, from element: XCUIElement? = nil) {
        let rest = margin()
        (element ?? app).swipeUp(velocity: .slow)
        assertStill(rest, screen + ", scrolled")
        (element ?? app).swipeDown(velocity: .slow)
        assertStill(rest, screen + ", back")
    }

    @MainActor
    private func assertStill(_ rest: [Double], _ place: String, line: UInt = #line) {
        assertStill(rest[...], margin()[...], place, line: line)
    }

    private func assertStill(_ rest: ArraySlice<Double>, _ now: ArraySlice<Double>, _ place: String, line: UInt = #line)
    {
        XCTAssertFalse(rest.isEmpty, place, line: line)
        XCTAssertEqual(now.count, rest.count, place, line: line)
        let change = zip(now, rest).map { abs($0 - $1) }.max() ?? 0
        XCTAssertLessThan(change, 4, "\(place): the background moved", line: line)
    }

    /// The mean light of each point of the left 4, clear of the halo of the coins, under the top scroll edge
    /// and above the pinned bars.
    @MainActor
    private func margin() -> [Double] {
        sleep(1)
        let shot = XCUIScreen.main.screenshot().image
        guard let image = shot.cgImage else { return [] }
        let scale = shot.scale
        let strip = CGRect(
            x: 0, y: CGFloat(Self.top) * scale, width: 4 * scale, height: CGFloat(Self.height) * scale)
        guard let cut = image.cropping(to: strip) else { return [] }
        // Drawn at one pixel a point, which also evens out the grain.
        let (width, height) = (4, Self.height)
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let context = CGContext(
            data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.draw(cut, in: CGRect(x: 0, y: 0, width: width, height: height))
        return (0..<height).map { row in
            let start = row * width * 4
            let sum = stride(from: start, to: start + width * 4, by: 4).reduce(0.0) {
                $0 + Double(pixels[$1]) + Double(pixels[$1 + 1]) + Double(pixels[$1 + 2])
            }
            return sum / Double(width * 3)
        }
    }
}
