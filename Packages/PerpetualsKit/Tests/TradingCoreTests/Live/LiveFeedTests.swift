import Foundation
import XCTest

@testable import TradingCore

/// A visit on live prices: how it starts or fails to, what the screens are given and when, its charts, and a
/// liquidation found when prices return. Fakes only, no network.
@MainActor
final class LiveFeedTests: XCTestCase {
    private let begin: Int64 = 1_797_516_300_000
    nonisolated static let solMark = mark("SOL", "187.34")

    nonisolated private static func mark(_ coin: String, _ price: String) -> String {
        #"{"channel":"activeAssetCtx","data":{"coin":"\#(coin)","ctx":{"markPx":"\#(price)","prevDayPx":"188.42"}}}"#
    }

    private func feed(
        _ scripts: [[SocketStep]],
        clock: FakeClock,
        endpoint: FakeEndpoint? = nil,
        sleep: @escaping @Sendable (Int) async throws -> Void = { _ in try await WaitLog.forever() }
    ) throws -> LiveFeed {
        let client = HyperliquidClient(
            http: try endpoint ?? FakeEndpoint(), sockets: ScriptedSockets(scripts, clock: clock),
            now: { clock.now },
            wait: { wait in
                if case .backoff = wait { return try await Task.sleep(nanoseconds: 20_000_000) }
                try await WaitLog.forever()
            })
        return LiveFeed(
            client: client, now: { Date(timeIntervalSince1970: Double(clock.now) / 1_000) }, sleep: sleep)
    }

    // MARK: Starting

    func testStartsWithTheSnapshotAndAPriceFromTheSocket() async throws {
        let clock = FakeClock(begin)
        let feed = try feed([[.message(Self.solMark), .hang]], clock: clock)
        let started = await feed.start()
        XCTAssertTrue(started)
        XCTAssertEqual(feed.markets.map(\.listing.baseAsset), ["BTC", "ETH", "SOL", "DOGE", "ARB"])
        let hasMark = await eventually {
            await feed.markets.first { $0.id == "SOL-USD" }?.markPrice == .exact("187.34")
        }
        XCTAssertTrue(hasMark)
        XCTAssertNotNil(DemoAccount.examples(on: feed.markets))
        feed.stop()
    }

    func testASocketThatClosesIsAFailure() async throws {
        let feed = try feed([[.drop]], clock: FakeClock(begin))
        let started = await feed.start()
        XCTAssertFalse(started)
    }

    func testARequestThatFailsIsAFailure() async throws {
        let feed = try feed([], clock: FakeClock(begin), endpoint: FakeEndpoint(failSnapshotFromCall: 1))
        let started = await feed.start()
        XCTAssertFalse(started)
    }

    /// The request answers and the socket says nothing: 6 seconds, then a failure. Trying again can work.
    func testASilentSocketFailsAfterSixSeconds() async throws {
        let log = SleepLog()
        let feed = try feed(
            [[.hang], [.message(Self.solMark), .hang]], clock: FakeClock(begin),
            sleep: { milliseconds in
                if log.add(milliseconds) > 1 { try await WaitLog.forever() }
                try await Task.sleep(nanoseconds: 50_000_000)
            })
        let started = await feed.start()
        XCTAssertFalse(started)
        XCTAssertEqual(log.all, [6_000])
        let again = await feed.start()
        XCTAssertTrue(again)
        feed.stop()
    }

    // MARK: Drawing

    func testDrawsAtMostTwiceASecond() async throws {
        let clock = FakeClock(begin)
        let log = SleepLog()
        let feed = try feed(
            [[.message(Self.solMark), .hang]], clock: clock,
            sleep: { if log.add($0) > 0, $0 > 1_000 { try await WaitLog.forever() } })
        let views = Views()
        feed.onView = { views.all.append($0) }
        _ = await feed.start()
        XCTAssertEqual(views.all.count, 0, "Nothing is drawn before the visit starts")
        feed.show()
        XCTAssertEqual(views.all.count, 1)
        XCTAssertEqual(views.all.last?.ranking.count, 5)
        XCTAssertEqual(views.all.last?.stale, [])
        // Asked for within the half second: it waits for the rest of it.
        clock.advance(200)
        feed.openChart("SOL-USD")
        let drawn = await eventually { await views.count == 2 }
        XCTAssertTrue(drawn)
        XCTAssertTrue(log.all.contains(300), "\(log.all)")
        feed.stop()
    }

    // MARK: Charts

    func testAChartLoadsItsCandlesOnceAndGivesTheHigh() async throws {
        let clock = FakeClock(begin)
        let endpoint = try FakeEndpoint()
        let feed = try feed([[.message(Self.solMark), .hang]], clock: clock, endpoint: endpoint, sleep: shortDraws)
        let views = Views()
        feed.onView = { views.all.append($0) }
        _ = await feed.start()
        feed.show()
        feed.openChart("SOL-USD")
        let isReady = await eventually { await views.chart("SOL-USD")?.status == .ready }
        XCTAssertTrue(isReady)
        XCTAssertEqual(views.chart("SOL-USD")?.high24h, .exact("188.10"))
        let end = Date(timeIntervalSince1970: Double(begin) / 1_000)
        XCTAssertEqual(views.chart("SOL-USD")?.history?.points(in: .oneHour, now: end).count, 5)
        feed.openChart(nil)
        feed.openChart("SOL-USD")
        let calls = await endpoint.candleCalls
        XCTAssertEqual(calls, 2)
        feed.stop()
    }

    func testAChartThatFailsCanBeAskedForAgain() async throws {
        let endpoint = try FakeEndpoint(failCandles: true)
        let feed = try feed(
            [[.message(Self.solMark), .hang]], clock: FakeClock(begin), endpoint: endpoint, sleep: shortDraws)
        let views = Views()
        feed.onView = { views.all.append($0) }
        _ = await feed.start()
        feed.show()
        feed.openChart("SOL-USD")
        let hasFailed = await eventually { await views.chart("SOL-USD")?.status == .failed }
        XCTAssertTrue(hasFailed)
        feed.openChart("SOL-USD")
        let asked = await eventually { await endpoint.candleCalls == 4 }
        XCTAssertTrue(asked)
        feed.stop()
    }

    // MARK: Prices that come back

    /// The connection drops for five minutes. The candles of the gap reach the liquidation price: the position is
    /// reported, at that price and time, before the view that has the fresh price.
    func testALiquidationInAGapComesBeforeTheFreshPrice() async throws {
        let clock = FakeClock(begin - 300_000)
        let feed = try feed(
            [[.message(Self.solMark), .advance(300_000), .drop], [.message(Self.mark("SOL", "187.50")), .hang]],
            clock: clock, sleep: shortDraws)
        let views = Views()
        let seen = Views()
        // Liquidated at $185.50 or so, and the third candle's low is $186.10, the fourth's $185.40.
        let position = Position(
            id: "sol-long", marketSymbol: "SOL-USD", direction: .long, leverage: 20, margin: 100, size: 3_000,
            entryPrice: .exact("187.01"))
        feed.openPositions = { [position] }
        feed.onView = { views.all.append($0) }
        feed.onLiquidation = { id, price, at in
            seen.liquidations.append(Liquidation(id: id, price: price, at: at))
            seen.all = views.all
        }
        _ = await feed.start()
        feed.show()
        let isFound = await eventually { await seen.liquidations.count == 1 }
        XCTAssertTrue(isFound)
        let found = try XCTUnwrap(seen.liquidations.first)
        XCTAssertEqual(found.id, "sol-long")
        XCTAssertLessThan(found.at, Date(timeIntervalSince1970: Double(begin) / 1_000))
        XCTAssertFalse(seen.all.contains { $0.markets.first { $0.id == "SOL-USD" }?.markPrice == .exact("187.5") })
        let isBack = await eventually { await views.all.last?.stale.contains("SOL-USD") == false }
        XCTAssertTrue(isBack)
        feed.stop()
    }

    /// Draws come at once; the limits of a start and a chart never pass.
    nonisolated private var shortDraws: @Sendable (Int) async throws -> Void {
        { milliseconds in
            if milliseconds > 1_000 { try await WaitLog.forever() }
        }
    }
}

private struct Liquidation {
    let id: String
    let price: Decimal
    let at: Date
}

@MainActor
private final class Views {
    var all: [LiveFeed.View] = []
    var liquidations: [Liquidation] = []
    var count: Int { all.count }

    func chart(_ symbol: String) -> MarketChart? { all.last?.charts[symbol] }
}

/// The waits a feed asks for.
private final class SleepLog: @unchecked Sendable {
    private let lock = NSLock()
    private var waits: [Int] = []

    var all: [Int] {
        lock.lock()
        defer { lock.unlock() }
        return waits
    }

    /// Records a wait and returns how many there have been.
    func add(_ milliseconds: Int) -> Int {
        lock.lock()
        defer { lock.unlock() }
        waits.append(milliseconds)
        return waits.count
    }
}
