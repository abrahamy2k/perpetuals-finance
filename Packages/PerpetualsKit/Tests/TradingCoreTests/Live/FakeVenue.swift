import Foundation
import XCTest

@testable import TradingCore

/// Test doubles for the venue: a clock, an endpoint and sockets that play a script. No network.

struct Stop: Error {}

/// A clock the tests move by hand.
final class FakeClock: @unchecked Sendable {
    private let lock = NSLock()
    private var time: Int64

    init(_ start: Int64 = 0) {
        time = start
    }

    var now: Int64 {
        lock.lock()
        defer { lock.unlock() }
        return time
    }

    func advance(_ milliseconds: Int64) {
        lock.lock()
        time += milliseconds
        lock.unlock()
    }
}

/// Records every pause the client asks for and decides what each one does.
final class WaitLog: @unchecked Sendable {
    private let lock = NSLock()
    private var log: [ClientWait] = []

    var waits: [ClientWait] {
        lock.lock()
        defer { lock.unlock() }
        return log
    }

    var backoffs: [Int] {
        waits.compactMap { wait in
            if case .backoff(let seconds) = wait { return seconds }
            return nil
        }
    }

    func record(_ wait: ClientWait) -> Int {
        lock.lock()
        defer { lock.unlock() }
        log.append(wait)
        return log.filter { $0 == wait }.count
    }

    /// Suspends until the task is cancelled.
    static func forever() async throws {
        try await Task.sleep(nanoseconds: 3_600_000_000_000)
    }
}

/// The info endpoint: the snapshot fixture (or a failure from a given call on) and the candle fixture.
/// It counts requests, can move the clock while a snapshot is in flight, and can hold candle answers
/// until released.
actor FakeEndpoint: VenueHTTP {
    private let snapshot: Data
    private let candles: Data
    private let failSnapshotFromCall: Int?
    private let clock: FakeClock?
    private let snapshotTakes: Int64
    private(set) var snapshotCalls = 0
    private(set) var candleCalls = 0
    private var holdCandles: Bool
    private var heldCandles: [CheckedContinuation<Void, Never>] = []

    init(
        failSnapshotFromCall: Int? = nil,
        clock: FakeClock? = nil,
        snapshotTakes: Int64 = 0,
        holdCandles: Bool = false
    ) throws {
        snapshot = try Fixtures.response("meta-and-asset-ctxs")
        candles = try Fixtures.response("candle-snapshot")
        self.failSnapshotFromCall = failSnapshotFromCall
        self.clock = clock
        self.snapshotTakes = snapshotTakes
        self.holdCandles = holdCandles
    }

    func post(_ body: Data) async throws -> Data {
        if String(bytes: body, encoding: .utf8)?.contains("candleSnapshot") == true {
            candleCalls += 1
            if holdCandles { await withCheckedContinuation { heldCandles.append($0) } }
            return candles
        }
        snapshotCalls += 1
        clock?.advance(snapshotTakes)
        if let fail = failSnapshotFromCall, snapshotCalls >= fail { throw URLError(.cannotConnectToHost) }
        return snapshot
    }

    /// Lets every held and future candle request answer.
    func releaseCandles() {
        holdCandles = false
        for waiting in heldCandles { waiting.resume() }
        heldCandles = []
    }
}

enum SocketStep: Sendable {
    case message(String)
    /// Moves the clock, then goes on.
    case advance(Int64)
    /// Nothing more happens until the test opens the gate.
    case hold(Gate)
    /// The venue closes the connection.
    case drop
    /// Nothing arrives until the socket is closed. Ignores task cancellation on purpose.
    case hang
}

/// Holds a script until the test is ready for what comes next.
actor Gate {
    private var isOpen = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func pass() async {
        guard !isOpen else { return }
        await withCheckedContinuation { waiting.append($0) }
    }

    func open() {
        isOpen = true
        for one in waiting { one.resume() }
        waiting = []
    }
}

/// One socket that plays its script, then hangs.
actor ScriptedSocket: VenueSocket {
    private var steps: [SocketStep]
    private let clock: FakeClock
    private(set) var sent: [String] = []
    private(set) var isClosed = false
    private var waiting: CheckedContinuation<Void, Never>?

    init(steps: [SocketStep], clock: FakeClock) {
        self.steps = steps
        self.clock = clock
    }

    func send(_ text: String) async throws {
        guard !isClosed else { throw URLError(.networkConnectionLost) }
        sent.append(text)
    }

    func receive() async throws -> String {
        while !isClosed {
            let step = steps.isEmpty ? .hang : steps.removeFirst()
            switch step {
            case .message(let text):
                return text
            case .advance(let milliseconds):
                clock.advance(milliseconds)
            case .hold(let gate):
                await gate.pass()
            case .drop:
                isClosed = true
            case .hang:
                await withCheckedContinuation { waiting = $0 }
            }
        }
        throw URLError(.networkConnectionLost)
    }

    nonisolated func close() {
        Task { await self.markClosed() }
    }

    private func markClosed() {
        isClosed = true
        waiting?.resume()
        waiting = nil
    }
}

/// Hands out one scripted socket per connection; past the scripts, sockets that hang.
actor ScriptedSockets: VenueSocketFactory {
    private var scripts: [[SocketStep]]
    private let clock: FakeClock
    private(set) var opened: [ScriptedSocket] = []

    init(_ scripts: [[SocketStep]], clock: FakeClock) {
        self.scripts = scripts
        self.clock = clock
    }

    func connect() async throws -> any VenueSocket {
        let socket = ScriptedSocket(steps: scripts.isEmpty ? [.hang] : scripts.removeFirst(), clock: clock)
        opened.append(socket)
        return socket
    }
}

/// Waits until `condition` holds, polling, for at most about two seconds.
func eventually(_ condition: @Sendable () async -> Bool) async -> Bool {
    for _ in 0..<200 {
        if await condition() { return true }
        try? await Task.sleep(nanoseconds: 10_000_000)
    }
    return false
}

/// Runs a client in its own task and collects its events until the stream ends.
func collectEvents(_ client: HyperliquidClient, coins: [String] = ["SOL", "BTC"]) -> Task<[VenueClientEvent], Never> {
    let stream = client.events(coins: coins)
    return Task {
        var events: [VenueClientEvent] = []
        for await event in stream {
            events.append(event)
        }
        return events
    }
}
