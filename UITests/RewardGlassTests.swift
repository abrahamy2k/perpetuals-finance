import XCTest

/// The rewards and the banner are one lens over the light of Home, which stands still: what a card shows at its edge
/// depends on where the card is, on both axes.
final class RewardGlassTests: XCTestCase {
    @MainActor
    func testTheGlassBendsAnotherPartOfTheLightAsItMoves() {
        let app = launch([])
        let card = app.buttons["home.reward.JUP"]
        let rest = edge(of: card)
        let top = card.frame.minY
        drag(app, by: CGVector(dx: 0, dy: -160), from: card)
        XCTAssertLessThan(card.frame.minY, top - 80, "The page did not move")
        XCTAssertGreaterThan(difference(rest, edge(of: card)), 12, "The page moved and the glass shows the same")
        drag(app, by: CGVector(dx: 0, dy: 160), from: card)
        let back = edge(of: card)
        drag(app, by: CGVector(dx: -120, dy: 0), from: card)
        XCTAssertGreaterThan(difference(back, edge(of: card)), 12, "The carousel moved and the glass shows the same")
    }

    @MainActor
    func testTheBannerBendsTheLightAsTheRewardsDo() {
        let app = launch([])
        let card = app.buttons["home.reward.JUP"]
        let banner = app.buttons["home.banner"]
        drag(app, by: CGVector(dx: 0, dy: -240), from: card)
        XCTAssertTrue(banner.isHittable)
        capture("banner-low")
        let low = edge(of: banner)
        drag(app, by: CGVector(dx: 0, dy: -200), from: banner)
        capture("banner-middle")
        // The banner reads the light at half its height, so it changes by less than a reward does.
        XCTAssertGreaterThan(difference(low, edge(of: banner)), 6, "The page moved and the glass shows the same")
        drag(app, by: CGVector(dx: 0, dy: -160), from: banner)
        capture("banner-high")
    }

    @MainActor
    func testTheCardIsSolidWithReduceTransparency() {
        let app = launch(["-reduce-transparency"])
        let card = app.buttons["home.reward.JUP"]
        let rest = edge(of: card)
        drag(app, by: CGVector(dx: -120, dy: 0), from: card)
        XCTAssertLessThan(difference(rest, edge(of: card)), 3)
    }

    // MARK: Helpers

    /// Kept with the results, to look at.
    @MainActor
    private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    @MainActor
    private func launch(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-home-state", "standard"] + arguments
        app.launch()
        XCTAssertTrue(app.buttons["home.action.trade"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor
    private func drag(_ app: XCUIApplication, by offset: CGVector, from element: XCUIElement) {
        let start = element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(
            forDuration: 0.05, thenDragTo: start.withOffset(offset), withVelocity: .slow, thenHoldForDuration: 0.4)
    }

    /// The largest change of any colour between two readings.
    private func difference(_ one: [Double], _ other: [Double]) -> Double {
        XCTAssertEqual(one.count, 3)
        XCTAssertEqual(other.count, 3)
        return zip(one, other).map { abs($0 - $1) }.max() ?? 0
    }

    /// The mean red, green and blue of a strip inside the card's leading edge, clear of its rim and its picture.
    @MainActor
    private func edge(of card: XCUIElement) -> [Double] {
        sleep(1)
        let shot = XCUIScreen.main.screenshot().image
        let frame = card.frame
        let scale = shot.scale
        let strip = CGRect(
            x: (frame.minX + 2) * scale, y: (frame.midY - 12) * scale, width: 4 * scale, height: 24 * scale)
        guard let cut = shot.cgImage?.cropping(to: strip) else { return [] }
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = CGContext(
            data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.interpolationQuality = .high
        context?.draw(cut, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return pixel.prefix(3).map(Double.init)
    }
}
