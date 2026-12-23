import XCTest

/// The field of the brand stays where it is, whatever moves over it. It is read in a strip of the left margin, where no
/// content ever is at rest.
final class FieldTests: XCTestCase {
    /// Rewards swiped sideways, the page scrolled, and another tab: the field is the same to the pixel.
    @MainActor
    func testTheFieldStaysWhileContentMoves() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-home-state", "standard"]
        app.launchOffline()
        let reward = app.buttons["home.reward.XRP"]
        XCTAssertTrue(reward.appears(within: 10))
        app.buttons["Wallet"].waitUntilSettled()
        // From beside the clock, where the edge is a second piece of the field once the page has scrolled, to the dock.
        let every = 20..<Int(app.buttons["Wallet"].frame.minY - 60)
        let still = try margin(every)
        XCTAssertGreaterThan(Set(still).count, 1, "The strip shows no field")

        app.swipeUp(velocity: .slow)
        app.buttons["home.banner"].waitUntilSettled()
        XCTAssertLessThan(difference(try margin(every), still), 3, "It scrolled with the page")
        keepScreenshot(named: "home-field-scrolled")

        app.buttons["Markets"].tap()
        XCTAssertTrue(app.staticTexts["screen.title"].waitUntilSettled())
        XCTAssertLessThan(difference(try margin(every), still), 3, "It jumped with the tab")
        app.buttons["Home"].tap()
        XCTAssertTrue(reward.appears(within: 5))

        let row = reward.frame
        reward.swipeLeft(velocity: .slow)
        app.buttons["home.reward.JUP"].waitUntilSettled()
        XCTAssertLessThan(reward.frame.minX, row.minX, "The rewards did not move")
        // The cards themselves cross the margin now.
        for part in [every.lowerBound..<Int(row.minY) - 12, Int(row.maxY) + 12..<every.upperBound] {
            let before = Array(still[(part.lowerBound - every.lowerBound)..<(part.upperBound - every.lowerBound)])
            XCTAssertLessThan(difference(try margin(part), before), 3, "It moved with the rewards")
        }
        keepScreenshot(named: "home-field-rewards-swiped")
    }

    /// The largest difference between two strips, of 255.
    private func difference(_ one: [[Int]], _ other: [[Int]]) -> Int {
        guard one.count == other.count else { return 255 }
        return zip(one, other).flatMap { pair in zip(pair.0, pair.1).map { abs($0 - $1) } }.max() ?? 255
    }

    /// Red, green and blue 4 pt from the left edge, one for each point of height.
    @MainActor
    private func margin(_ rows: Range<Int>) throws -> [[Int]] {
        let screen = XCUIScreen.main.screenshot().image
        let image = try XCTUnwrap(screen.cgImage)
        let scale = CGFloat(image.width) / XCUIApplication().frame.width
        let strip = CGRect(
            x: 4 * scale, y: CGFloat(rows.lowerBound) * scale, width: 1, height: CGFloat(rows.count) * scale)
        let cropped = try XCTUnwrap(image.cropping(to: strip))
        var bytes = [UInt8](repeating: 0, count: rows.count * 4)
        let isDrawn = bytes.withUnsafeMutableBytes { buffer in
            guard
                let context = CGContext(
                    data: buffer.baseAddress, width: 1, height: rows.count, bitsPerComponent: 8, bytesPerRow: 4,
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            context.draw(cropped, in: CGRect(x: 0, y: 0, width: 1, height: rows.count))
            return true
        }
        XCTAssertTrue(isDrawn)
        return stride(from: 0, to: bytes.count, by: 4).map { start in
            [Int(bytes[start]), Int(bytes[start + 1]), Int(bytes[start + 2])]
        }
    }
}
