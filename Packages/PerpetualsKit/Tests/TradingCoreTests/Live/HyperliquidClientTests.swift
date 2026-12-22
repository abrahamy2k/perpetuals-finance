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

    /// A socket that opens and closes without a valid mark never resets the backoff.
    func testAFlappingSocketBacksOffAllTheWay() async throws {
        let clock = FakeClock()
        let sockets = ScriptedSockets(Array(repeating: [SocketStep.drop], count: 8), clock: clock)
        let log = WaitLog()
        _ = await Self.run(try client(sockets, clock: clock, wait: stopAfterBackoffs(7, log: log)))
        XCTAssertEqual(log.backoffs, [1, 2, 4, 8, 16, 30, 30])
        let opened = await sockets.opened.count
        XCTAssertEqual(opened, 7)
    }

    /// The backoff resets only once a connection holds: a valid mark and 30 seconds open.
    func testTheBackoffResetsOnlyAfterTheConnectionHolds() async throws {
        let clock = FakeClock()
        let sockets = ScriptedSockets(
            [
                [.drop], [.drop], [.message(#"{"channel":"pong"}"#), .drop],
                [.message(solMark), .drop],
                [.message(solMark), .advance(30_000), .drop],
                [.drop],
            ],
            clock: clock
        )
        let log = WaitLog()
        _ = await Self.run(try client(sockets, clock: clock, wait: stopAfterBackoffs(6, log: log)))
        XCTAssertEqual(log.backoffs, [1, 2, 4, 8, 1, 2])
    }

    /// A socket with no frame of any kind is replaced exactly 100 seconds after its last frame.
    func testASilentSocketIsReplacedAtExactlyOneHundredSeconds() async throws {
        let clock = FakeClock()
        let sockets = ScriptedSockets([[.advance(7_000), .message(#"{"channel":"pong"}"#), .hang]], clock: clock)
        let log = WaitLog()
        let events = await Self.run(
            try client(sockets, clock: clock) { wait in
                _ = log.record(wait)
                switch wait {
                case .liveness(let milliseconds):
                    // Let the scripted frames arrive first, then move to the deadline asked for.
                    try await Task.sleep(nanoseconds: 50_000_000)
                    clock.advance(milliseconds)
                case .backoff:
                    throw Stop()
                case .ping, .refresh, .answer:
                    try await WaitLog.forever()
                }
            }
        )
        let socketValue = await sockets.opened.first
        let socket = try XCTUnwrap(socketValue)
        let closed = await socket.isClosed
        XCTAssertTrue(closed)
        // The pong at 7 s moved the deadline to 107 s; nothing arrived after it.
        XCTAssertEqual(events.last, .disconnected(at: 107_000, retryInSeconds: 1))
    }

    /// A snapshot is reported with the time it was requested, not the time it answered.
    func testSnapshotsAreStampedAtRequestTime() async throws {
        let clock = FakeClock(1_000)
        let sockets = ScriptedSockets([[.drop]], clock: clock)
        let endpoint = try FakeEndpoint(clock: clock, snapshotTakes: 2_500)
        let log = WaitLog()
        let events = await Self.run(
            try client(sockets, clock: clock, endpoint: endpoint, wait: stopAfterBackoffs(1, log: log))
        )
        guard case .snapshot(_, let stamped) = events.first else { return XCTFail("Expected a snapshot first") }
        XCTAssertEqual(stamped, 1_000)
        XCTAssertEqual(clock.now, 3_500)
    }

    /// Stopping closes the socket even when `receive()` ignores task cancellation.
    func testStoppingClosesTheSocketMidReceive() async throws {
        let clock = FakeClock()
        let sockets = ScriptedSockets([[.hang]], clock: clock)
        let client = try client(sockets, clock: clock) { _ in try await WaitLog.forever() }
        let task = collectEvents(client)
        let connected = await eventually { await sockets.opened.count == 1 }
        XCTAssertTrue(connected)
        task.cancel()
        let socketValue = await sockets.opened.first

        let socket = try XCTUnwrap(socketValue)
        let closed = await eventually { await socket.isClosed }
        XCTAssertTrue(closed)
        _ = await task.value
    }

    /// A failed periodic snapshot is reported and the socket kept.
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

    /// A reconnection whose request hangs is lost after 15 seconds, and the next one runs.
    func testAnAttemptThatNeverAnswersIsLost() async throws {
        let clock = FakeClock()
        let sockets = ScriptedSockets([[.message(solMark), .drop]], clock: clock)
        let endpoint = try FakeEndpoint(hangSnapshotFromCall: 2)
        let log = WaitLog()
        let events = await Self.run(
            try client(sockets, clock: clock, endpoint: endpoint) { wait in
                let seen = log.record(wait)
                switch wait {
                case .backoff: if seen + log.backoffs.count > 5 { throw Stop() }
                case .answer:
                    // The first attempt opens at once; the ones that hang are given their time.
                    try await Task.sleep(nanoseconds: 60_000_000)
                default: try await WaitLog.forever()
                }
            })
        XCTAssertEqual(ClientWait.answer.milliseconds, 15_000)
        XCTAssertGreaterThanOrEqual(log.backoffs.count, 3)
        let asked = await endpoint.snapshotCalls
        XCTAssertGreaterThanOrEqual(asked, 3)
        XCTAssertEqual(events.filter { if case .snapshot = $0 { true } else { false } }.count, 1)
    }

    /// A refresh that never answers is dropped, the socket is kept, and the next refresh runs.
    func testARefreshThatNeverAnswersIsDropped() async throws {
        let clock = FakeClock()
        let sockets = ScriptedSockets([[.hang]], clock: clock)
        let endpoint = try FakeEndpoint(hangSnapshotFromCall: 2)
        let log = WaitLog()
        let client = try client(sockets, clock: clock, endpoint: endpoint) { wait in
            let seen = log.record(wait)
            if wait == .refresh, seen <= 2 { return }
            if wait == .answer { return try await Task.sleep(nanoseconds: 60_000_000) }
            try await WaitLog.forever()
        }
        var failures = 0
        for await event in client.events(coins: ["SOL"]) {
            if case .refreshFailed = event { failures += 1 }
            if case .disconnected = event { return XCTFail("The socket must be kept") }
            if failures == 2 { break }
        }
        let opened = await sockets.opened.count
        XCTAssertEqual(opened, 1)
    }

    /// An error the venue sends is reported.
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
