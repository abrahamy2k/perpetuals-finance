import Foundation
import XCTest

@testable import TradingCore

final class PriceHistoryTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    private func history(_ symbol: String) throws -> PriceHistory {
        PriceHistory(market: try XCTUnwrap(DemoData.market(symbol)), endingAt: now)
    }

    /// Three SOL prices taken from the web demo's own code: after a minute, 12 hours and 23 hours.
    func testDrawsTheSamePathAsTheWebDemo() throws {
        let points = try history("SOL-USD").points
        XCTAssertEqual(points.count, 1_441)
        XCTAssertEqual(points[1].price, 188.488_652_722_715_05, accuracy: 1e-9)
        XCTAssertEqual(points[720].price, 186.605_716_794_611_77, accuracy: 1e-9)
        XCTAssertEqual(points[1_380].price, 186.793_124_641_213, accuracy: 1e-9)
    }

    func testRunsFromThePriceADayAgoToTheMark() throws {
        for market in DemoData.specMarkets {
            let points = PriceHistory(market: market, endingAt: now).points
            let price = NSDecimalNumber(decimal: market.price).doubleValue
            let change = NSDecimalNumber(decimal: market.change24h).doubleValue
            XCTAssertEqual(points.first?.price ?? 0, price / (1 + change), accuracy: price * 1e-9, market.symbol)
            XCTAssertEqual(points.last?.price, price, market.symbol)
            XCTAssertEqual(points.first?.time, now.addingTimeInterval(-86_400))
            XCTAssertEqual(points.last?.time, now)
        }
    }

    /// The same counts as web, each with its left anchor.
    func testEachRangeShowsThatMuchTime() throws {
        XCTAssertEqual(ChartRange.allCases.map(\.rawValue), ["1m", "15m", "1h", "4h", "1d"])
        let history = try history("SOL-USD")
        XCTAssertEqual(
            ChartRange.allCases.map { history.points(in: $0, now: now).count }, [3, 17, 62, 242, 1_441])
        for range in ChartRange.allCases {
            XCTAssertEqual(history.points(in: range, now: now).last?.price ?? 0, 187.01, accuracy: 1e-9)
        }
    }

    /// Six minutes without prices: the path stops at the last mark, and the shortest range keeps two points.
    func testStopsWhenPricesStop() throws {
        let history = try history("SOL-USD")
        let later = now.addingTimeInterval(360)
        XCTAssertEqual(
            ChartRange.allCases.map { history.points(in: $0, now: later).count }, [2, 11, 56, 236, 1_436])
        XCTAssertEqual(history.points(in: .oneHour, now: later).last?.time, now)
    }

    func testAlwaysEndsAtTheMarkAndStaysOneDayLong() throws {
        var history = try history("SOL-USD")
        for step in 1...3_000 {
            history.append(mark: .exact("187.50"), at: now.addingTimeInterval(TimeInterval(step * 3)))
        }
        let last = try XCTUnwrap(history.points.last)
        XCTAssertEqual(last.price, 187.5, accuracy: 1e-9)
        XCTAssertEqual(last.time, now.addingTimeInterval(9_000))
        XCTAssertLessThanOrEqual(last.time.timeIntervalSince(history.points[1].time), 86_400)
        XCTAssertLessThan(history.points.count, 1_441 + 3_000)
    }

    /// Two minutes of marks every three seconds draw as two more points of the hour, not forty at its edge.
    func testLiveMarksNeverPileUpAtTheEdge() throws {
        var history = try history("SOL-USD")
        for step in 1...40 {
            history.append(mark: .exact(step.isMultiple(of: 2) ? "188.00" : "186.00"), at: now + Double(step * 3))
        }
        let later = now + 120
        // One point a minute up to the hour, one every five minutes past it, the edges on top.
        let most: [ChartRange: Int] = [.fifteenMinutes: 17, .oneHour: 62, .fourHours: 50, .oneDay: 290]
        for (range, count) in most {
            let drawn = history.drawn(in: range, now: later)
            XCTAssertLessThanOrEqual(drawn.count, count, range.rawValue)
            XCTAssertGreaterThanOrEqual(drawn.count, count - 3, range.rawValue)
            XCTAssertEqual(drawn.last, history.points.last)
            XCTAssertTrue(drawn.allSatisfy(history.points.contains), "Every drawn point is a real one")
            let candle = try XCTUnwrap(range.candle)
            for (point, next) in zip(drawn.dropFirst(), drawn.dropFirst(2)).suffix(1) {
                XCTAssertGreaterThanOrEqual(next.time.timeIntervalSince(point.time), candle / 2, range.rawValue)
            }
        }
        // A minute shows every price.
        XCTAssertEqual(history.drawn(in: .oneMinute, now: later), history.points(in: .oneMinute, now: later))
    }

    /// What a finger reads: the point, and the change up to it from where the range starts.
    func testAReadingCarriesItsChangeFromTheStart() throws {
        let points = [(0.0, 200.0), (60, 210), (120, 190)].map { PricePoint(time: now + $0.0, price: $0.1) }
        XCTAssertEqual(ChartReading(index: 0, in: points)?.change, 0)
        XCTAssertEqual(ChartReading(index: 1, in: points)?.change, .exact("0.05"))
        XCTAssertEqual(ChartReading(index: 2, in: points)?.change, .exact("-0.05"))
        XCTAssertNil(ChartReading(index: 3, in: points))
        XCTAssertNil(ChartReading(index: 0, in: []))
    }

    func testAFingerReadsTheNearestPoint() throws {
        let points = try history("SOL-USD").drawn(in: .oneHour, now: now)
        XCTAssertEqual(PriceHistory.index(nearest: points[10].time + 20, in: points), 10)
        XCTAssertEqual(PriceHistory.index(nearest: now + 500, in: points), points.count - 1)
        XCTAssertNil(PriceHistory.index(nearest: now, in: []))
    }

    func testSummaryNamesTheRangeWithItsPrices() throws {
        let history = try history("SOL-USD")
        let day = history.points(in: .oneDay, now: now)
        XCTAssertEqual(
            PriceHistory.summary(symbol: "SOL-USD", range: .oneDay, points: day),
            "SOL-USD price, 1d: from $188.42 to $187.01.")
        let bounds = try XCTUnwrap(PriceHistory.bounds(day))
        XCTAssertLessThan(bounds.low, .exact("186.61"))
        XCTAssertGreaterThan(bounds.high, .exact("188.64"))
        XCTAssertEqual(PriceHistory.summary(symbol: "SOL-USD", range: .oneDay, points: []), "SOL-USD price")
    }
}
