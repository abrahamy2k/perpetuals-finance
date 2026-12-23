import Foundation
import XCTest

@testable import TradingCore

/// Liquidation across a Stale gap, mirroring the web core's cases.
final class StaleGapTests: XCTestCase {
    private func candle(_ open: Int64, low: String, high: String, length: Int64 = 60_000) -> VenueCandle {
        VenueCandle(
            openTime: open, closeTime: open + length - 1, open: .exact(low), high: .exact(high),
            low: .exact(low), close: .exact(high)
        )
    }

    private func check(_ direction: Direction, _ line: String, _ gap: StaleGap) throws -> GapOutcome {
        try StaleGapCheck.liquidationDuringGap(direction: direction, liquidationPrice: .exact(line), gap: gap)
    }

    func testALongIsLiquidatedByTheFirstCandleWhoseLowReachesTheLine() throws {
        let candles = try JSONDecoder().decode([VenueCandle].self, from: Fixtures.response("candle-snapshot"))
        let gap = StaleGap(
            staleSince: 1_797_516_000_000, restoredAt: 1_797_516_300_000, firstRestoredMark: .exact("187.00"),
            candles: candles
        )
        XCTAssertEqual(
            try check(.long, "186.00", gap), .liquidated(price: .exact("186.00"), at: 1_797_516_180_000, basis: .candle)
        )
        XCTAssertEqual(try check(.long, "185.00", gap), .notLiquidated)
    }

    func testAShortIsLiquidatedByAHighAndTouchingTheLineCounts() throws {
        let gap = StaleGap(
            staleSince: 0, restoredAt: 180_000, firstRestoredMark: .exact("100"),
            candles: [candle(120_000, low: "99", high: "105"), candle(60_000, low: "99", high: "104")]
        )
        XCTAssertEqual(try check(.short, "104", gap), .liquidated(price: 104, at: 60_000, basis: .candle))
    }

    func testWithoutCandlesTheFirstRestoredMarkDecides() throws {
        let gap = StaleGap(staleSince: 0, restoredAt: 90_000, firstRestoredMark: .exact("150.00"))
        XCTAssertEqual(
            try check(.long, "150.55", gap), .liquidated(price: .exact("150.55"), at: 90_000, basis: .restoredMark))
        XCTAssertEqual(try check(.long, "149.00", gap), .notLiquidated)
        XCTAssertEqual(try check(.short, "150.00", gap), .liquidated(price: 150, at: 90_000, basis: .restoredMark))
        XCTAssertEqual(try check(.short, "151.00", gap), .notLiquidated)
    }

    func testCandlesOutsideTheGapAreIgnoredAndAStraddlingOneIsClamped() throws {
        let gap = StaleGap(
            staleSince: 100_000, restoredAt: 200_000, firstRestoredMark: 120,
            candles: [
                candle(0, low: "90", high: "130", length: 60_000),
                candle(250_000, low: "90", high: "130"),
                candle(80_000, low: "95", high: "130"),
            ]
        )
        XCTAssertEqual(try check(.long, "100", gap), .liquidated(price: 100, at: 100_000, basis: .candle))
    }

    func testAGapThatEndsBeforeItStartsIsRejected() {
        let gap = StaleGap(staleSince: 2, restoredAt: 1, firstRestoredMark: 1)
        XCTAssertThrowsError(try check(.long, "1", gap)) { XCTAssertEqual($0 as? StaleGapError, .endsBeforeStart) }
    }

    func testTheGapAsksForTheCandlesThatCoverIt() throws {
        let gap = StaleGap(staleSince: 1_000, restoredAt: 61_000, firstRestoredMark: 1)
        let body = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: gap.candleRequestBody(coin: "SOL")) as? [String: Any])
        let request = try XCTUnwrap(body["req"] as? [String: Any])
        XCTAssertEqual(request["interval"] as? String, "1m")
        XCTAssertEqual((request["startTime"] as? NSNumber)?.int64Value, 1_000)
        XCTAssertEqual((request["endTime"] as? NSNumber)?.int64Value, 61_000)
    }

    func testThePricesFromBeforeThePositionOpenedDoNotLiquidateIt() throws {
        let opening = VenueCandle(openTime: 0, closeTime: 59_999, open: 101, high: 101, low: 90, close: 100)
        let after = candle(60_000, low: "99", high: "101")
        func outcome(_ candles: [VenueCandle]) throws -> GapOutcome {
            try StaleGapCheck.liquidationDuringGap(
                direction: .long, liquidationPrice: 95,
                gap: StaleGap(staleSince: 50_000, restoredAt: 130_000, firstRestoredMark: 100, candles: candles),
                openedAt: 40_000)
        }
        XCTAssertEqual(try outcome([opening, after]), .notLiquidated)
        XCTAssertEqual(
            try outcome([opening, candle(60_000, low: "94", high: "101")]),
            .liquidated(price: 95, at: 60_000, basis: .candle))
        let closedUnder = VenueCandle(openTime: 0, closeTime: 59_999, open: 101, high: 101, low: 90, close: 94)
        XCTAssertEqual(try outcome([closedUnder, after]), .liquidated(price: 95, at: 50_000, basis: .candle))
    }
}
