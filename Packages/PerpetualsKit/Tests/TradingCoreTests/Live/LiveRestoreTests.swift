import Foundation
import XCTest

@testable import TradingCore

/// Restored in the live session: the gap check before the price, candles only for open positions,
/// at most 5 seconds of waiting, and other markets never held.
final class LiveRestoreTests: XCTestCase, LiveSessionTesting {
    /// Restored and the gap check of every open position come before the restored price.
    func testTheGapCheckComesBeforeTheRestoredPrice() async throws {
        let endpoint = try FakeEndpoint()
        let data = try session(positions: [solLong, solShort], endpoint: endpoint)
        _ = await data.apply(.snapshot(try snapshot(), at: start))
        _ = await data.apply(.disconnected(at: start + 1_000, retryInSeconds: 1))
        let stream = await listen(data)
        let collected = collectMarketEvents(stream) { events in events.contains { $0.isPrice(of: "SOL-USD") } }
        let immediate = await data.apply(.assetContext(coin: "SOL", context: try context("187.00"), at: restoredAt))
        XCTAssertEqual(immediate, [], "The restored price waits for the gap check")
        let events = await collected.value.fromRestored

        let solValue = await data.market("SOL-USD")
        let line = solLong.liquidationPrice(rules: try XCTUnwrap(solValue).rules)
        XCTAssertEqual(NumberFormat.liquidationPrice(line, direction: .long), "$186.00")
        guard case .restored(let symbol, let gap) = events.first else { return XCTFail("Expected Restored first") }
        XCTAssertEqual(symbol, "SOL-USD")
        XCTAssertEqual(gap.staleSince, start)
        XCTAssertEqual(gap.restoredAt, restoredAt)
        XCTAssertEqual(gap.candles.count, 5)
        XCTAssertEqual(
            Array(events.dropFirst().prefix(2)),
            [
                .gapChecked(
                    positionID: "sol-long", symbol: "SOL-USD",
                    outcome: .liquidated(price: line, at: 1_797_516_180_000, basis: .candle)
                ),
                .gapChecked(positionID: "sol-short", symbol: "SOL-USD", outcome: .notLiquidated),
            ]
        )
        XCTAssertTrue(events[3].isPrice(of: "SOL-USD"))
        let candleCalls = await endpoint.candleCalls
        XCTAssertEqual(candleCalls, 1)
        let writable = await data.canWrite("SOL-USD")
        XCTAssertTrue(writable)
    }

    /// The app was asleep, so no clock turned the market Stale before its first mark. The screens hear it at once: no
    /// write goes through at the old price while the gap check runs.
    func testAGapFoundAfterASleepIsDelayedWhileItIsChecked() async throws {
        let endpoint = try FakeEndpoint(holdCandles: true)
        let data = try session(positions: [solLong], endpoint: endpoint)
        _ = await data.apply(.snapshot(try snapshot(), at: start))
        let events = await data.apply(.assetContext(coin: "SOL", context: try context("187.00"), at: restoredAt))
        XCTAssertEqual(events, [.stale(symbol: "SOL-USD", since: start)])
        // The same when the connection is lost before the candles answer: every market is delayed, SOL too.
        let lost = await data.apply(.disconnected(at: restoredAt + 100, retryInSeconds: 1))
        let delayed = Set((events + lost).compactMap { if case .stale(let symbol, _) = $0 { symbol } else { nil } })
        XCTAssertTrue(delayed.contains("SOL-USD"))
        XCTAssertEqual(delayed.count, 5)
        await endpoint.releaseCandles()
    }

    /// A market with no open position needs no candles, and its price follows Restored at once.
    func testNoCandlesWithoutOpenPositions() async throws {
        let endpoint = try FakeEndpoint()
        let data = try session(endpoint: endpoint)
        _ = await data.apply(.snapshot(try snapshot(), at: start))
        _ = await data.apply(.disconnected(at: start + 1_000, retryInSeconds: 1))
        let events = await data.apply(.snapshot(try snapshot(), at: restoredAt))
        let restored = events.filter { if case .restored = $0 { true } else { false } }
        XCTAssertEqual(restored.count, 5)
        guard case .restored(_, let gap) = restored.first else { return XCTFail("Expected Restored") }
        XCTAssertEqual(gap.candles, [])
        XCTAssertEqual(events.filter { $0.isPrice(of: nil) }.count, 5)
        let candleCalls = await endpoint.candleCalls
        XCTAssertEqual(candleCalls, 0)
    }

    /// While one market waits for its candles, other markets' prices keep flowing.
    func testAPendingGapCheckDoesNotHoldOtherMarkets() async throws {
        let endpoint = try FakeEndpoint(holdCandles: true)
        let data = try session(positions: [solLong], endpoint: endpoint)
        _ = await data.apply(.snapshot(try snapshot(), at: start))
        _ = await data.apply(.disconnected(at: start + 1_000, retryInSeconds: 1))
        let stream = await listen(data)
        let collected = collectMarketEvents(stream) { events in events.contains { $0.isPrice(of: "SOL-USD") } }

        let sol = await data.apply(.assetContext(coin: "SOL", context: try context("187.00"), at: restoredAt))
        XCTAssertEqual(sol, [])
        let btc = await data.apply(.assetContext(coin: "BTC", context: try context("118150"), at: restoredAt + 1))
        XCTAssertTrue(btc.contains { $0.isPrice(of: "BTC-USD") })
        let solWritable = await data.canWrite("SOL-USD")
        let solState = await data.state("SOL-USD")
        XCTAssertFalse(solWritable, "No write until the gap check is done")
        XCTAssertEqual(solState, .stale, "Stale while the candles load")
        let later = await data.apply(.assetContext(coin: "SOL", context: try context("187.20"), at: restoredAt + 2))
        XCTAssertEqual(later, [])

        await endpoint.releaseCandles()
        await data.settleRestores()
        let events = await collected.value.fromRestored
        guard case .price(let latest, _) = events.last else { return XCTFail("Expected the held price last") }
        XCTAssertEqual(latest.markPrice, .exact("187.20"))
        let writable = await data.canWrite("SOL-USD")
        XCTAssertTrue(writable)
    }

    /// Candles that take longer than 5 seconds are not waited for; the restored mark decides.
    func testCandlesAreWaitedForAtMostFiveSeconds() async throws {
        let endpoint = try FakeEndpoint(holdCandles: true)
        let waits = WaitLog()
        let client = HyperliquidClient(
            http: endpoint, sockets: ScriptedSockets([], clock: FakeClock()), now: { 0 },
            wait: { _ in try await WaitLog.forever() }
        )
        let data = LiveMarketData(
            client: client, now: { 0 },
            sleep: { seconds in
                _ = waits.record(.backoff(seconds: seconds))
                guard seconds == LiveMarketData.candleWaitSeconds else { return try await WaitLog.forever() }
            },
            openPositions: { [solLong] symbol in symbol == "SOL-USD" ? [solLong] : [] }
        )
        _ = await data.apply(.snapshot(try snapshot(), at: start))
        _ = await data.apply(.disconnected(at: start + 1_000, retryInSeconds: 1))
        let stream = await listen(data)
        let collected = collectMarketEvents(stream) { events in events.contains { $0.isPrice(of: "SOL-USD") } }
        _ = await data.apply(.assetContext(coin: "SOL", context: try context("150.00"), at: restoredAt))
        await data.settleRestores()
        let events = await collected.value.fromRestored
        guard case .restored(_, let gap) = events.first else { return XCTFail("Expected Restored first") }
        XCTAssertEqual(gap.candles, [])
        XCTAssertEqual(waits.backoffs, [5])
        guard case .gapChecked(_, _, .liquidated(_, let at, .restoredMark)) = events[1] else {
            return XCTFail("Expected the restored mark to decide")
        }
        XCTAssertEqual(at, restoredAt)
        await endpoint.releaseCandles()
    }

    /// A lost connection drops the pending gap check, and the next restore covers the whole gap.
    func testALostConnectionDropsThePendingGapCheck() async throws {
        let endpoint = try FakeEndpoint(holdCandles: true)
        let data = try session(positions: [solLong], endpoint: endpoint)
        _ = await data.apply(.snapshot(try snapshot(), at: start))
        _ = await data.apply(.disconnected(at: start + 1_000, retryInSeconds: 1))
        _ = await data.apply(.assetContext(coin: "SOL", context: try context("187.00"), at: restoredAt))
        let lost = await data.apply(.disconnected(at: restoredAt + 1_000, retryInSeconds: 1))
        XCTAssertEqual(lost, [.disconnected(retryInSeconds: 1)])
        let state = await data.state("SOL-USD")
        XCTAssertEqual(state, .stale)
        let stream = await listen(data)
        await endpoint.releaseCandles()
        let collected = collectMarketEvents(stream) { events in events.contains { $0.isPrice(of: "SOL-USD") } }
        _ = await data.apply(.assetContext(coin: "SOL", context: try context("187.10"), at: restoredAt + 9_000))
        await data.settleRestores()
        guard case .restored(_, let gap) = await collected.value.fromRestored.first else {
            return XCTFail("Expected one Restored for the whole gap")
        }
        XCTAssertEqual(gap.staleSince, start)
        XCTAssertEqual(gap.restoredAt, restoredAt + 9_000)
    }
}
