import Foundation
import XCTest

@testable import TradingCore

/// Feed states of live mode: Stale after 10 seconds, writes and fills off, Restored with its gap.
final class FeedStateTests: XCTestCase {
    func testLoadingThenLiveThenStaleAfterTenSeconds() {
        var feed = FeedStateMachine(symbols: ["SOL-USD", "ETH-USD"])
        XCTAssertEqual(feed["SOL-USD"]?.status, .loading)
        XCTAssertEqual(feed["SOL-USD"]?.writesEnabled, false)
        let opened = feed.receiveSnapshot(["SOL-USD": .exact("187.01"), "ETH-USD": .exact("3790.12")], at: 0)
        XCTAssertEqual(opened, [.live(symbol: "ETH-USD"), .live(symbol: "SOL-USD")])
        XCTAssertEqual(feed.receiveMark(.exact("3791.00"), symbol: "ETH-USD", at: 4_000), [])
        XCTAssertEqual(feed.advance(to: 9_999), [])
        XCTAssertEqual(feed.advance(to: 10_000), [.stale(symbol: "SOL-USD", since: 0)])
        XCTAssertEqual(feed["SOL-USD"]?.status, .stale)
        XCTAssertEqual(feed["SOL-USD"]?.lastMark, .exact("187.01"))
        XCTAssertEqual(feed["SOL-USD"]?.writesEnabled, false)
        XCTAssertEqual(feed["SOL-USD"]?.fillsEnabled, false)
        XCTAssertTrue(feed.anyStale(["SOL-USD", "ETH-USD"]))
        XCTAssertEqual(feed["ETH-USD"]?.writesEnabled, true)
        XCTAssertEqual(feed.advance(to: 14_000), [.stale(symbol: "ETH-USD", since: 4_000)])
    }

    func testAFreshMarkIsLiveAgainAndReportsTheGap() {
        var feed = FeedStateMachine(symbols: ["SOL-USD"])
        _ = feed.receiveMark(.exact("187.01"), symbol: "SOL-USD", at: 1_000)
        _ = feed.advance(to: 11_000)
        let restored = feed.receiveMark(.exact("152.00"), symbol: "SOL-USD", at: 30_000)
        let gap = StaleGap(staleSince: 1_000, restoredAt: 30_000, firstRestoredMark: .exact("152.00"))
        XCTAssertEqual(restored, [.restored(symbol: "SOL-USD", gap: gap)])
        XCTAssertEqual(feed["SOL-USD"]?.status, .live)
        XCTAssertEqual(feed["SOL-USD"]?.writesEnabled, true)
        XCTAssertEqual(feed.receiveMark(.exact("152.10"), symbol: "SOL-USD", at: 33_000), [])
    }

    func testInvalidLateAndUnknownMarksAreIgnored() {
        var feed = FeedStateMachine(symbols: ["SOL-USD"])
        XCTAssertEqual(feed.receiveMark(0, symbol: "SOL-USD", at: 0), [])
        XCTAssertEqual(feed.receiveMark(-1, symbol: "SOL-USD", at: 0), [])
        XCTAssertEqual(feed.receiveMark(1, symbol: "BTC-USD", at: 0), [])
        XCTAssertEqual(feed["SOL-USD"]?.status, .loading)
        _ = feed.receiveMark(.exact("187.01"), symbol: "SOL-USD", at: 5_000)
        XCTAssertEqual(feed.receiveMark(.exact("180.00"), symbol: "SOL-USD", at: 4_000), [])
        XCTAssertEqual(feed["SOL-USD"]?.lastMark, .exact("187.01"))
    }

    func testAClosedSocketMakesEveryReadingStaleAtOnce() {
        var feed = FeedStateMachine(symbols: ["SOL-USD", "ETH-USD", "BTC-USD"])
        _ = feed.receiveMark(.exact("187.01"), symbol: "SOL-USD", at: 1_000)
        _ = feed.receiveMark(.exact("3790.12"), symbol: "ETH-USD", at: 2_000)
        XCTAssertEqual(
            feed.socketClosed(),
            [.stale(symbol: "ETH-USD", since: 2_000), .stale(symbol: "SOL-USD", since: 1_000)]
        )
        XCTAssertEqual(feed["BTC-USD"]?.status, .loading)
    }

    func testReconnectBackoff() {
        XCTAssertEqual((1...8).map(ReconnectBackoff.delaySeconds(attempt:)), [1, 2, 4, 8, 16, 30, 30, 30])
    }

    func testAMarkAfterASilenceTheClockNeverSawIsARestoredGap() {
        var feed = FeedStateMachine(symbols: ["SOL-USD"])
        _ = feed.receiveMark(100, symbol: "SOL-USD", at: 0)
        XCTAssertEqual(feed.receiveMark(99, symbol: "SOL-USD", at: 9_999), [])
        XCTAssertEqual(
            feed.receiveMark(50, symbol: "SOL-USD", at: 609_999),
            [
                .restored(
                    symbol: "SOL-USD",
                    gap: StaleGap(staleSince: 9_999, restoredAt: 609_999, firstRestoredMark: 50))
            ])
        XCTAssertEqual(feed["SOL-USD"]?.status, .live)
    }

    func testAnAnswerNeverFillsOnADelayedPrice() {
        let now = Date(timeIntervalSince1970: 1_000)
        XCTAssertTrue(PriceFreshness.canFill(isStale: false, lastUpdate: now.addingTimeInterval(-9), now: now))
        XCTAssertFalse(PriceFreshness.canFill(isStale: false, lastUpdate: now.addingTimeInterval(-10), now: now))
        XCTAssertFalse(PriceFreshness.canFill(isStale: true, lastUpdate: now, now: now))
        XCTAssertTrue(PriceFreshness.canFill(isStale: false, lastUpdate: nil, now: now))
    }
}
