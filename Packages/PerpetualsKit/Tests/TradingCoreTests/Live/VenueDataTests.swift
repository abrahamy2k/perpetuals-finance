import Foundation
import XCTest

@testable import TradingCore

/// Parsing of the venue's documented shapes, on doc derived fixtures.
final class VenueDataTests: XCTestCase {
    func testFixturesAreMarkedDocDerived() throws {
        for name in ["meta-and-asset-ctxs", "active-asset-ctx", "candle-snapshot"] {
            XCTAssertTrue(try Fixtures.isDocDerived(name), name)
        }
    }

    func testSnapshotReadsUniverseTablesAndContexts() throws {
        let snapshot = try JSONDecoder().decode(VenueSnapshot.self, from: Fixtures.response("meta-and-asset-ctxs"))
        XCTAssertEqual(
            snapshot.meta.universe.map(\.name), ["BTC", "ETH", "SOL", "DOGE", "LOOM", "ARB", "kPENGU", "HYPE"])
        XCTAssertEqual(snapshot.meta.universe.first { $0.name == "LOOM" }?.isDelisted, true)
        let btc = try XCTUnwrap(snapshot.meta.universe.first)
        XCTAssertEqual(
            snapshot.meta.marginRule(for: btc).tiers,
            [MarginTier(lowerBound: 0, maxLeverage: 40), MarginTier(lowerBound: 150_000_000, maxLeverage: 20)]
        )
        let sol = try XCTUnwrap(snapshot.assets.first { $0.asset.name == "SOL" })
        XCTAssertEqual(sol.context.markPrice, .exact("187.01"))
        XCTAssertEqual(sol.context.previousDayPrice, .exact("188.42"))
        XCTAssertEqual(sol.context.funding, .exact("0.000041"))
        let loom = try XCTUnwrap(snapshot.assets.first { $0.asset.name == "LOOM" })
        XCTAssertNil(loom.context.midPrice)
    }

    func testAContextCountThatDoesNotMatchTheUniverseIsRejected() {
        let body = #"[{"universe":[{"name":"SOL","maxLeverage":20}]},[]]"#
        XCTAssertThrowsError(try JSONDecoder().decode(VenueSnapshot.self, from: Data(body.utf8)))
    }

    func testVenueDecimalsAreReadExactlyAndStrictly() {
        XCTAssertEqual(Decimal.venue("187.01"), .exact("187.01"))
        XCTAssertEqual(Decimal.venue("-0.000041"), .exact("-0.000041"))
        XCTAssertEqual(Decimal.venue("310000000"), 310_000_000)
        for text in ["", "not a number", "12abc", "1.2.3", ".5", "5.", "1e5", "-"] {
            XCTAssertNil(Decimal.venue(text), text)
        }
    }

    func testSocketMessagesAreTypedAndAnInvalidMarkIsUnusable() throws {
        let messages = try Fixtures.messages("active-asset-ctx").compactMap(VenueMessage.parse)
        XCTAssertEqual(messages.count, 4)
        XCTAssertEqual(messages[0], .subscribed(coin: "SOL"))
        guard case .assetContext(let coin, let context) = messages[1] else { return XCTFail("Expected a context") }
        XCTAssertEqual(coin, "SOL")
        XCTAssertEqual(context.validMark, .exact("187.34"))
        guard case .assetContext(_, let btc) = messages[2] else { return XCTFail("Expected a context") }
        XCTAssertNil(btc.midPrice)
        guard case .assetContext(_, let invalid) = messages[3] else { return XCTFail("Expected a context") }
        XCTAssertNil(invalid.validMark)
        XCTAssertEqual(VenueMessage.parse(#"{"channel":"pong"}"#), .pong)
        XCTAssertEqual(VenueMessage.parse(#"{"channel":"trades","data":[]}"#), .other(channel: "trades"))
        XCTAssertNil(VenueMessage.parse("not json"))
    }

    func testCandlesAndTheDayHigh() throws {
        let candles = try JSONDecoder().decode([VenueCandle].self, from: Fixtures.response("candle-snapshot"))
        XCTAssertEqual(candles.count, 5)
        XCTAssertEqual(candles[0].openTime, 1_797_516_000_000)
        XCTAssertEqual(candles[0].closeTime, 1_797_516_059_999)
        XCTAssertEqual(candles[3].low, .exact("185.40"))
        XCTAssertEqual(LiveMarkets.high24h(candles), .exact("188.10"))
        XCTAssertNil(LiveMarkets.high24h([]))
    }

    func testRequestsAndSubscriptions() throws {
        XCTAssertEqual(
            String(bytes: HyperliquidAPI.metaAndAssetContextsBody(), encoding: .utf8), #"{"type":"metaAndAssetCtxs"}"#)
        let body = HyperliquidAPI.candleSnapshotBody(coin: "SOL", interval: .oneMinute, start: 1, end: 2)
        XCTAssertEqual(
            String(bytes: body, encoding: .utf8),
            #"{"req":{"coin":"SOL","endTime":2,"interval":"1m","startTime":1},"type":"candleSnapshot"}"#
        )
        let day = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: HyperliquidAPI.dayCandlesBody(coin: "SOL", now: 86_400_000))
                as? [String: Any]
        )
        let request = try XCTUnwrap(day["req"] as? [String: Any])
        XCTAssertEqual(request["interval"] as? String, "15m")
        XCTAssertEqual((request["startTime"] as? NSNumber)?.int64Value, 0)
        XCTAssertEqual(
            HyperliquidAPI.subscribeMessage(coin: "SOL"),
            #"{"method":"subscribe","subscription":{"coin":"SOL","type":"activeAssetCtx"}}"#
        )
        XCTAssertEqual(HyperliquidAPI.pingMessage, #"{"method":"ping"}"#)
    }

    /// The venue keeps 5,000 candles: a gap longer than 5,000 minutes asks for 15 minute candles.
    func testGapIntervalSwitchesPastFiveThousandMinutes() {
        XCTAssertEqual(HyperliquidAPI.gapInterval(staleSince: 0, restoredAt: 5_000 * 60_000), .oneMinute)
        XCTAssertEqual(HyperliquidAPI.gapInterval(staleSince: 0, restoredAt: 5_000 * 60_000 + 1), .fifteenMinutes)
    }
}
