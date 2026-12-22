import Foundation
import XCTest

@testable import TradingCore

final class ChartTouchTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_700_000_000)

    private func points(_ prices: [Double], every seconds: TimeInterval = 60) -> [PricePoint] {
        prices.enumerated().map { PricePoint(time: start.addingTimeInterval(TimeInterval($0) * seconds), price: $1) }
    }

    func testNearestIsAlwaysARealPoint() {
        let points = points([1, 2, 3, 4])
        let cases: [(TimeInterval, Int)] = [(-50, 0), (0, 0), (30, 0), (31, 1), (119, 2), (180, 3), (900, 3)]
        for (offset, index) in cases {
            XCTAssertEqual(ChartTouch.nearestIndex(points, at: start.addingTimeInterval(offset)), index, "\(offset)")
        }
        XCTAssertEqual(ChartTouch.nearestIndex([], at: start), 0)
    }

    func testFractionStaysInsideThePlot() {
        let points = points([1, 2, 3, 4, 5])
        XCTAssertEqual([-1, 0, 0.5, 0.9, 1, 3].map { ChartTouch.index(points, fraction: $0) }, [0, 0, 2, 4, 4, 4])
        XCTAssertEqual(ChartTouch.index([], fraction: 0.5), 0)
    }

    func testTimeNamesYesterdayAndSecondsOnTheMinute() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "UTC"))
        // 14 November 2023, 22:13:20.
        let text = { ChartTouch.timeText($0, now: self.start, range: $1, calendar: calendar) }
        XCTAssertEqual(text(start, .oneHour), "22:13")
        XCTAssertEqual(text(start, .oneMinute), "22:13:20")
        XCTAssertEqual(text(start.addingTimeInterval(-23 * 3_600), .oneDay), "Yesterday 23:13")
        XCTAssertEqual(ChartTouch.spoken(price: "$186.20", time: "14:32"), "$186.20 at 14:32")
        XCTAssertEqual(ChartTouch.spoken(price: "$186.20", time: "Yesterday 18:05"), "$186.20 yesterday at 18:05")
        XCTAssertEqual(ChartTouch.name(.oneHour), "Price over the last hour")
    }

    func testChangeRunsFromTheStartOfTheRange() {
        let points = points([200, 210, 190])
        XCTAssertEqual(ChartTouch.change(points, at: 0), 0)
        XCTAssertEqual(ChartTouch.change(points, at: 1), .exact("0.05"))
        XCTAssertEqual(ChartTouch.change(points, at: 2), .exact("-0.05"))
        XCTAssertNil(ChartTouch.change(points, at: 3))
    }

    func testTicksAreSpacedAndFirmOnTheEnds() {
        let points = points([5, 9, 6, 1, 4])
        XCTAssertEqual(points.indices.map { ChartTouch.isExtreme(points, at: $0) }, [false, true, false, true, false])
        var ticks = ChartTicks()
        XCTAssertEqual(ticks.tick(isExtreme: false, at: start), .light)
        XCTAssertNil(ticks.tick(isExtreme: false, at: start.addingTimeInterval(0.05)))
        XCTAssertEqual(ticks.tick(isExtreme: true, at: start.addingTimeInterval(0.055)), .firm)
        XCTAssertEqual(ticks.tick(isExtreme: false, at: start.addingTimeInterval(0.2)), .light)
    }
}
