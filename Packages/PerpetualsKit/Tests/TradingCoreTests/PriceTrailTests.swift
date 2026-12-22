import Foundation
import XCTest

@testable import TradingCore

final class PriceTrailTests: XCTestCase {
    private func point(_ seconds: Double, _ price: Double = 1) -> PricePoint {
        PricePoint(time: Date(timeIntervalSince1970: seconds), price: price)
    }

    private func candle(_ minute: Int64, close: Decimal) -> VenueCandle {
        VenueCandle(
            openTime: minute * 60_000, closeTime: minute * 60_000 + 59_999, open: 1, high: 9, low: 1, close: close)
    }

    /// Each close at the end of its candle, the open one now, and none that has not begun.
    func testClosesInOrder() {
        let now = Date(timeIntervalSince1970: 150)
        let points = PriceTrail.closes([candle(2, close: 3), candle(1, close: 2), candle(3, close: 4)], now: now)
        XCTAssertEqual(points, [point(120, 2), point(150, 3)])
    }

    /// Every price of the last two minutes, one a minute before that, and nothing older than a day.
    func testThinsOldPrices() {
        var trail = [point(-90_000)]
        for second in stride(from: 0.0, through: 600, by: 10) { trail = PriceTrail.adding(point(second), to: trail) }
        XCTAssertEqual(
            trail.filter { $0.time < Date(timeIntervalSince1970: 480) }.map(\.time.timeIntervalSince1970),
            [
                50, 110, 170, 230, 290, 350, 410, 470,
            ])
        XCTAssertEqual(trail.filter { $0.time >= Date(timeIntervalSince1970: 480) }.count, 13)
    }

    /// New prices move the end of the line; they never pile up beside each other.
    func testOnePointACandle() {
        let points = [point(60), point(120), point(130, 2), point(170, 3)]
        XCTAssertEqual(PriceTrail.byCandle(points, minutes: 1), [point(60), point(120), point(170, 3)])
        // A candle that has just begun takes the place of the one before.
        XCTAssertEqual(
            PriceTrail.byCandle([point(60), point(120), point(130, 2)], minutes: 1), [point(60), point(130, 2)])
    }

    /// Candles and marks never meet as a step.
    func testTheLastMinutesLeaveOutTheCloseBesideTheFirstMark() {
        let minutes = PriceTrail.lastMinutes([point(60), point(120)], with: [point(125, 2), point(126, 3)])
        XCTAssertEqual(minutes, [point(60), point(125, 2), point(126, 3)])
        XCTAssertEqual(PriceTrail.extended([point(60)], with: [point(50), point(70, 2)]), [point(60), point(70, 2)])
    }
}
