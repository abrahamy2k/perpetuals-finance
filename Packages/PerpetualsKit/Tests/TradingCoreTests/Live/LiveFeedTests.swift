import Foundation
import XCTest

@testable import TradingCore

/// The feed between the session and the screens: when a visit may start, what it draws, its charts and its gaps.
@MainActor
final class LiveFeedTests: XCTestCase {
    private let tick =
        #"{"channel":"activeAssetCtx","data":{"coin":"SOL","ctx":{"markPx":"188.00","prevDayPx":"188.42"}}}"#

    private func feed(
        _ scripts: [[SocketStep]], endpoint: FakeEndpoint? = nil, clock: FakeClock = FakeClock(1_797_516_000_000)
    ) throws -> LiveFeed {
        let client = HyperliquidClient(
            http: try endpoint ?? FakeEndpoint(),
            sockets: ScriptedSockets(scripts, clock: clock),
            now: { clock.now },
            wait: { wait in
                guard case .backoff = wait else { return try await WaitLog.forever() }
            }
        )
        return LiveFeed(client: client) { Date(timeIntervalSince1970: Double(clock.now) / 1_000) }
    }

    /// What a visit gets from the feed.
    private final class Screen {
        var views: [LiveFeed.View] = []
        var liquidated: [String] = []
        var positions: [Position] = []

        var visit: LiveFeed.Visit {
            LiveFeed.Visit(
                positions: { self.positions },
                liquidated: { id, _, _ in
                    self.liquidated.append(id)
                    self.positions.removeAll { $0.id == id }
                },
                draw: { self.views.append($0) }
            )
        }
    }

    private func wait(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<300 {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return false
    }

    func testStartsOnTheSnapshotAndAPriceFromTheSocket() async throws {
        let feed = try feed([[.message(tick), .hang]])
        let started = await feed.start()
        XCTAssertTrue(started)
        let screen = Screen()
        let account = try XCTUnwrap(feed.opening())
        XCTAssertEqual(account.positions.map(\.id), ["demo-sol-long", "demo-eth-short", "demo-doge-long"])
        feed.show(screen.visit)
        let view = try XCTUnwrap(screen.views.first)
        XCTAssertEqual(view.markets.count, view.ranking.count)
        XCTAssertTrue(view.stale.isEmpty)
        let priced = await wait { screen.views.last?.markets.first { $0.id == "SOL-USD" }?.markPrice == 188 }
        XCTAssertTrue(priced)
        feed.stop()
    }

    /// A network that lets the request through and blocks the socket would open an app that freezes.
    func testTheSnapshotAloneDoesNotStart() async throws {
        let feed = try feed([[.hang]])
        let started = await feed.start(within: 0.2)
        XCTAssertFalse(started)
    }

    func testAFailedRequestDoesNotStart() async throws {
        let feed = try feed([[.hang]], endpoint: FakeEndpoint(failSnapshotFromCall: 1))
        let started = await feed.start()
        XCTAssertFalse(started)
    }

    func testTheChartLoadsItsCandlesAndGoesOnWithTheMarks() async throws {
        let endpoint = try FakeEndpoint(holdCandles: true)
        let feed = try feed([[.message(tick), .hang]], endpoint: endpoint)
        _ = await feed.start()
        let screen = Screen()
        feed.show(screen.visit)
        feed.open(chart: "SOL-USD")
        let loading = await wait { screen.views.last?.charts["SOL-USD"]?.status == .loading }
        XCTAssertTrue(loading)
        let asked = await eventually { await endpoint.candleCalls == 2 }
        XCTAssertTrue(asked)
        await endpoint.releaseCandles()
        let ready = await wait { screen.views.last?.charts["SOL-USD"]?.history != nil }
        XCTAssertTrue(ready)
        XCTAssertEqual(screen.views.last?.charts["SOL-USD"]?.history?.points.last?.amount, 188)
        feed.stop()
    }

    /// The connection drops and comes back: the market is delayed, then the candles of the gap show that the mark had
    /// reached the liquidation price.
    func testAGapLiquidatesBeforeTheFreshPrice() async throws {
        let clock = FakeClock(1_797_516_000_000)
        // The connection drops only once the visit has its account, as it is after Home opens.
        let shown = Gate()
        let feed = try feed(
            [[.message(tick), .hold(shown), .advance(300_000), .drop], [.message(tick), .hang]], clock: clock)
        let screen = Screen()
        screen.positions = [
            Position(
                id: "tight", marketSymbol: "SOL-USD", direction: .long, leverage: 20, margin: 100, size: 2_000,
                entryPrice: 196)
        ]
        let started = await feed.start()
        XCTAssertTrue(started)
        feed.show(screen.visit)
        await shown.open()
        let ended = await wait { !screen.liquidated.isEmpty }
        XCTAssertTrue(ended)
        XCTAssertEqual(screen.liquidated.first, "tight")
        let live = await wait {
            screen.views.last?.stale.isEmpty == true && screen.views.last?.markets.isEmpty == false
        }
        XCTAssertTrue(live)
        feed.stop()
    }

    // MARK: Pieces

    // These need no actor. On Linux, XCTest lists a synchronous test as a plain function, and one bound to the
    // main actor stops the whole run before the first test.

    nonisolated func testTheTrailKeepsTwoMinutesWholeAndThenOneMarkAMinute() {
        var trail = PriceTrail()
        for second in 0..<600 {
            trail.append(PricePoint(time: Date(timeIntervalSince1970: Double(second)), price: 1), drawnAt: nil)
        }
        let old = trail.points.filter { $0.time < Date(timeIntervalSince1970: 479) }
        XCTAssertEqual(old.count, 8)
        XCTAssertEqual(trail.points.count - old.count, 121)
    }

    nonisolated func testOnlyTheLastMarkBetweenTwoDrawsIsKept() {
        var trail = PriceTrail()
        for second in 1...4 {
            trail.append(
                PricePoint(time: Date(timeIntervalSince1970: Double(second)), price: Double(second)),
                drawnAt: Date(timeIntervalSince1970: 1))
        }
        XCTAssertEqual(trail.points.map(\.price), [1, 4])
    }

    nonisolated func testEachRangeReadsItsOwnCandles() {
        let minute: Int64 = 60_000
        let now = 1_440 * minute
        func candle(_ from: Int64, _ length: Int64, _ price: Decimal) -> VenueCandle {
            VenueCandle(
                openTime: from, closeTime: from + length - 1, open: price, high: price + 1, low: price, close: price)
        }
        let candles = ChartCandles(
            hour: (0..<60).map { candle(now - 60 * minute + $0 * minute, minute, 100) },
            day: (0..<288).map { candle($0 * 5 * minute, 5 * minute, 90) }, now: now)
        XCTAssertEqual(candles.high24h, 91)
        let at = Date(timeIntervalSince1970: Double(now) / 1_000)
        let history = PriceHistory(candles: candles, visit: [PricePoint(time: at.addingTimeInterval(1), price: 101)])
        let read = at.addingTimeInterval(2)
        XCTAssertEqual(history.points(in: .oneHour, now: read).dropLast().last?.price, 100)
        XCTAssertEqual(history.points(in: .oneDay, now: read).dropLast().last?.price, 90)
        // The last close and the first mark never meet as a step.
        XCTAssertEqual(history.points(in: .oneMinute, now: read).map(\.price), [100, 101])
        XCTAssertEqual(ChartSeries(status: .loading).highText(mark: 1), "Loading")
        XCTAssertEqual(ChartSeries(status: .failed).highText(mark: 1), "Not available")
        XCTAssertEqual(ChartSeries(status: .ready(history), high24h: 91).highText(mark: 95), "$95.00")
    }

    nonisolated func testTheSavedMarketsReadByTheVenuesRules() throws {
        let markets = SavedMarkets.load()
        XCTAssertEqual(markets.count, 22)
        let sol = try XCTUnwrap(markets.first { $0.id == "SOL-USD" })
        XCTAssertEqual(sol.maxLeverage, 20)
        XCTAssertEqual(sol.rules.feeRate, TradingRules.liveFeeRate)
        XCTAssertNotNil(DemoAccount.opening { id in markets.first { $0.id == id } })
    }

    nonisolated func testALiquidationInAGapSaysWhenAndThatPricesWereDelayed() {
        var account = DemoAccount()
        let at = Date(timeIntervalSince1970: 1_000)
        XCTAssertTrue(account.liquidate(positionID: "demo-doge-long", price: 0.2, whileDelayedAt: at))
        XCTAssertEqual(account.closed["demo-doge-long"]?.whileDelayed, true)
        XCTAssertEqual(account.activity(positionID: "demo-doge-long").first { $0.at == at }?.amount, -200)
        XCTAssertFalse(account.liquidate(positionID: "demo-doge-long", price: 0.2, whileDelayedAt: at))
    }

    nonisolated func testTheHighCountsWhatTheVisitHasSeen() {
        let candle = VenueCandle(openTime: 0, closeTime: 59_999, open: 100, high: 101, low: 99, close: 100)
        let candles = ChartCandles(hour: [candle], day: [candle], now: 60_000)
        let visit = [PricePoint(at: 100_000, price: 110), PricePoint(at: 200_000, price: 105)]
        XCTAssertEqual(candles.high24h(with: visit, now: Date(timeIntervalSince1970: 300)), 110)
        XCTAssertEqual(candles.high24h(with: [], now: Date(timeIntervalSince1970: 300)), 101)
        XCTAssertEqual(candles.high24h(with: visit, now: Date(timeIntervalSince1970: 200_000)), 101)
    }
}
