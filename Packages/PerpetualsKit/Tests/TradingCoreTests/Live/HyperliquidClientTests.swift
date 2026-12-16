import Foundation
import XCTest

@testable import TradingCore

/// The client against scripted sockets: backoff, liveness, cancellation, refresh failure, venue errors.
final class HyperliquidClientTests: XCTestCase {
    private let solMark =
        #"{"channel":"activeAssetCtx","data":{"coin":"SOL","ctx":{"markPx":"187.34","prevDayPx":"188.42"}}}"#

    private func client(
        _ sockets: ScriptedSockets,
        clock: FakeClock,
        endpoint: FakeEndpoint? = nil,
        wait: @escaping @Sendable (ClientWait) async throws -> Void
    ) throws -> HyperliquidClient {
        HyperliquidClient(http: try endpoint ?? FakeEndpoint(), sockets: sockets, now: { clock.now }, wait: wait)
    }

    /// Collects events until the stream ends.
    private static func run(_ client: HyperliquidClient, coins: [String] = ["SOL", "BTC"]) async -> [VenueClientEvent] {
        var events: [VenueClientEvent] = []
        for await event in client.events(coins: coins) {
            events.append(event)
        }
        return events
    }

    /// Ends the run after `count` backoffs; every other pause lasts until cancelled.
    private func stopAfterBackoffs(_ count: Int, log: WaitLog) -> @Sendable (ClientWait) async throws -> Void {
        { wait in
            _ = log.record(wait)
            guard case .backoff = wait else { return try await WaitLog.forever() }
            if log.backoffs.count >= count { throw Stop() }
        }
    }

    func testSnapshotThenSubscriptionsThenContextsThenBackoff() async throws {
        let clock = FakeClock()
        let scripted = ScriptedSockets(
            [try Fixtures.messages("active-asset-ctx").map(SocketStep.message) + [.drop]], clock: clock
        )
        let log = WaitLog()
        let events = await Self.run(try client(scripted, clock: clock, wait: stopAfterBackoffs(1, log: log)))
        let socketValue = await scripted.opened.first

        let socket = try XCTUnwrap(socketValue)
        let sent = await socket.sent
        XCTAssertEqual(
            sent, [HyperliquidAPI.subscribeMessage(coin: "SOL"), HyperliquidAPI.subscribeMessage(coin: "BTC")])
        guard case .snapshot(let snapshot, 0) = events.first else { return XCTFail("Expected a snapshot first") }
        XCTAssertEqual(snapshot.meta.universe.count, 8)
        let coins = events.compactMap { event -> String? in
            if case .assetContext(let coin, _, _) = event { return coin }
            return nil
        }
        XCTAssertEqual(coins, ["SOL", "BTC", "SOL"])
        XCTAssertEqual(events.last, .disconnected(at: 0, retryInSeconds: 1))
    }

    /// B1: a socket that opens and closes without a valid mark never resets the backoff.
    func testAFlappingSocketBacksOffAllTheWay() async throws {
        let clock = FakeClock()
        let sockets = ScriptedSockets(Array(repeating: [SocketStep.drop], count: 8), clock: clock)
        let log = WaitLog()
        _ = await Self.run(try client(sockets, clock: clock, wait: stopAfterBackoffs(7, log: log)))
        XCTAssertEqual(log.backoffs, [1, 2, 4, 8, 16, 30, 30])
        let opened = await sockets.opened.count
        XCTAssertEqual(opened, 7)
    }

    /// B1: the backoff resets once a connection delivers a valid asset context, and only then.
    func testTheBackoffResetsAfterAValidMark() async throws {
        let clock = FakeClock()
        let sockets = ScriptedSockets(
            [[.drop], [.drop], [.message(#"{"channel":"pong"}"#), .drop], [.message(solMark), .drop], [.drop]],
            clock: clock
        )
        let log = WaitLog()
        _ = await Self.run(try client(sockets, clock: clock, wait: stopAfterBackoffs(5, log: log)))
        XCTAssertEqual(log.backoffs, [1, 2, 4, 1, 2])
    }

    /// B2: a socket with no frame of any kind for 100 seconds is closed and replaced.
    func testASilentSocketIsClosedAndReplaced() async throws {
        let clock = FakeClock()
        let sockets = ScriptedSockets([[.hang]], clock: clock)
        let log = WaitLog()
        let events = await Self.run(
            try client(sockets, clock: clock) { wait in
                _ = log.record(wait)
                switch wait {
                case .livenessCheck:
                    clock.advance(10_000)
                    await Task.yield()
                case .backoff:
                    throw Stop()
                case .ping, .refresh:
                    try await WaitLog.forever()
                }
            }
        )
        XCTAssertEqual(log.waits.filter { $0 == .livenessCheck }.count, 10)
        let socketValue = await sockets.opened.first

        let socket = try XCTUnwrap(socketValue)
        let closed = await socket.isClosed
        XCTAssertTrue(closed)
        XCTAssertEqual(events.last, .disconnected(at: 100_000, retryInSeconds: 1))
    }

    /// B2: pongs count as frames, so a quiet market on a live socket is not replaced.
    func testPongsKeepTheSocket() async throws {
        let clock = FakeClock()
        let pong = SocketStep.message(#"{"channel":"pong"}"#)
        let sockets = ScriptedSockets(
            [[.advance(50_000), pong, .advance(50_000), pong, .advance(50_000), pong]], clock: clock)
        let log = WaitLog()
        let client = try client(sockets, clock: clock) { wait in
            _ = log.record(wait)
            if wait == .livenessCheck, log.waits.filter({ $0 == .livenessCheck }).count == 1 {
                try await Task.sleep(nanoseconds: 200_000_000)
                return
            }
            try await WaitLog.forever()
        }
        let task = Task { await Self.run(client) }
        let checked = await eventually { log.waits.filter { $0 == .livenessCheck }.count >= 2 }
        XCTAssertTrue(checked)
        let opened = await sockets.opened.count
        XCTAssertEqual(opened, 1)
        task.cancel()
        let events = await task.value
        XCTAssertFalse(events.contains { if case .disconnected = $0 { true } else { false } })
    }

    /// B3: stopping closes the socket even when `receive()` ignores task cancellation.
    func testStoppingClosesTheSocketMidReceive() async throws {
        let clock = FakeClock()
        let sockets = ScriptedSockets([[.hang]], clock: clock)
        let client = try client(sockets, clock: clock) { _ in try await WaitLog.forever() }
        let task = Task { await Self.run(client) }
        let connected = await eventually { await sockets.opened.count == 1 }
        XCTAssertTrue(connected)
        task.cancel()
        let socketValue = await sockets.opened.first

        let socket = try XCTUnwrap(socketValue)
        let closed = await eventually { await socket.isClosed }
        XCTAssertTrue(closed)
        _ = await task.value
    }

    /// M1: a failed periodic snapshot is reported and the socket kept.
    func testAFailedRefreshKeepsTheSocket() async throws {
        let clock = FakeClock()
        let sockets = ScriptedSockets([[.hang]], clock: clock)
        let endpoint = try FakeEndpoint(failSnapshotFromCall: 2)
        let log = WaitLog()
        let client = try client(sockets, clock: clock, endpoint: endpoint) { wait in
            let seen = log.record(wait)
            if wait == .refresh, seen == 1 { return }
            try await WaitLog.forever()
        }
        var events: [VenueClientEvent] = []
        for await event in client.events(coins: ["SOL"]) {
            events.append(event)
            if case .refreshFailed = event { break }
        }
        XCTAssertFalse(events.contains { if case .disconnected = $0 { true } else { false } })
        let opened = await sockets.opened.count
        XCTAssertEqual(opened, 1)
    }

    /// M4: an error the venue sends is reported.
    func testVenueErrorsAreReported() async throws {
        let clock = FakeClock()
        let error = SocketStep.message(#"{"channel":"error","data":"Invalid subscription"}"#)
        let sockets = ScriptedSockets([[error, .drop]], clock: clock)
        let log = WaitLog()
        let events = await Self.run(try client(sockets, clock: clock, wait: stopAfterBackoffs(1, log: log)))
        XCTAssertTrue(events.contains(.venueError("Invalid subscription", at: 0)))
    }

    func testCandlesAreFetchedAndParsed() async throws {
        let clock = FakeClock()
        let candles = try await client(ScriptedSockets([], clock: clock), clock: clock) { _ in }
            .candles(HyperliquidAPI.dayCandlesBody(coin: "SOL", now: 1_797_516_300_000))
        XCTAssertEqual(candles.count, 5)
    }
}
