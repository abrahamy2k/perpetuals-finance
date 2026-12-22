import Foundation

/// What the client reports while live mode runs.
public enum VenueClientEvent: Hashable, Sendable {
    /// A REST snapshot: at open, on every reconnect and every 60 seconds.
    case snapshot(VenueSnapshot, at: Int64)
    case assetContext(coin: String, context: VenueAssetContext, at: Int64)
    /// The connection failed, closed or went silent. The next attempt starts after `retryInSeconds`.
    case disconnected(at: Int64, retryInSeconds: Int)
    /// The 60 second snapshot failed. The socket and its marks are kept.
    case refreshFailed(at: Int64)
    /// The venue answered a request with an error, for example a rejected subscription.
    case venueError(String, at: Int64)
}

/// A pause the client takes. Injected so tests can run the timing without real time.
public enum ClientWait: Hashable, Sendable {
    case backoff(seconds: Int)
    case ping
    case refresh
    /// The longest a connection may take to open, or a refresh to answer.
    case answer
    /// Until the liveness deadline: 100 seconds after the last frame.
    case liveness(milliseconds: Int64)

    public var milliseconds: Int64 {
        switch self {
        case .backoff(let seconds): Int64(seconds) * 1_000
        case .ping: Int64(HyperliquidClient.pingSeconds) * 1_000
        case .refresh: Int64(HyperliquidClient.snapshotRefreshSeconds) * 1_000
        case .answer: Int64(HyperliquidClient.answerSeconds) * 1_000
        case .liveness(let milliseconds): milliseconds
        }
    }
}

/// Read only client for Hyperliquid's public data: one REST snapshot, one socket with one
/// `activeAssetCtx` subscription per market, reconnect with backoff.
///
/// The rules match the product specification and the web client:
/// - Backoff: 1, 2, 4, 8, 16, then every 30 seconds. It resets only after the connection holds: it
///   delivered a valid asset context and stayed open for 30 seconds. A socket that opens and closes
///   at once, or drops after one mark, still backs off (at most about 6 connections a minute, under
///   the venue's 30).
/// - Liveness: a ping every 50 seconds; a socket with no frame of any kind, pong included, is closed
///   and replaced exactly 100 seconds after its last frame.
/// - A snapshot is stamped with the time it was requested, so a socket mark that arrived while it was
///   in flight stays the newer reading.
/// - An attempt that has not got its snapshot and opened its socket within 15 seconds is lost, and the next one runs.
///   The periodic snapshot has the same 15 seconds. Neither can hold a visit on delayed prices.
/// - A failed periodic snapshot is reported and retried at the next minute; it never closes the socket.
/// - Stopping (cancelling the consumer) closes the socket at once, whether or not `receive()` honours
///   task cancellation, and cancels any request in flight.
public struct HyperliquidClient: Sendable {
    public static let pingSeconds = 50
    public static let snapshotRefreshSeconds = 60
    /// Twice the ping interval.
    public static let silenceLimitSeconds = 100
    /// How long an attempt, or a periodic snapshot, waits for the venue.
    public static let answerSeconds = 15
    /// How long a connection must stay open, after a valid mark, before the backoff resets.
    public static let holdSeconds = 30

    private let http: any VenueHTTP
    private let sockets: any VenueSocketFactory
    private let now: @Sendable () -> Int64
    private let wait: @Sendable (ClientWait) async throws -> Void

    public init(
        http: any VenueHTTP,
        sockets: any VenueSocketFactory,
        now: @escaping @Sendable () -> Int64 = { Int64(Date().timeIntervalSince1970 * 1_000) },
        wait: @escaping @Sendable (ClientWait) async throws -> Void = {
            try await Task.sleep(nanoseconds: UInt64(max($0.milliseconds, 0)) * 1_000_000)
        }
    ) {
        self.http = http
        self.sockets = sockets
        self.now = now
        self.wait = wait
    }

    /// Universe, margin tables and every asset context.
    public func snapshot() async throws -> VenueSnapshot {
        let data = try await http.post(HyperliquidAPI.metaAndAssetContextsBody())
        return try JSONDecoder().decode(VenueSnapshot.self, from: data)
    }

    /// Candles for one request body from `HyperliquidAPI`.
    public func candles(_ body: Data) async throws -> [VenueCandle] {
        try JSONDecoder().decode([VenueCandle].self, from: try await http.post(body))
    }

    /// Runs live mode for fixed `coins` until the stream's consumer stops.
    public func events(coins: [String]) -> AsyncStream<VenueClientEvent> {
        events { _ in coins }
    }

    /// Runs live mode, subscribing the coins `select` picks from each snapshot, until the consumer
    /// stops. A coin that a later snapshot adds is subscribed on the open socket.
    public func events(
        subscribing select: @escaping @Sendable (VenueSnapshot) -> [String]
    ) -> AsyncStream<VenueClientEvent> {
        AsyncStream { continuation in
            let task = Task {
                var attempt = 0
                while !Task.isCancelled {
                    if await runConnection(select: select, continuation: continuation) { attempt = 0 }
                    guard !Task.isCancelled else { break }
                    attempt += 1
                    let delay = ReconnectBackoff.delaySeconds(attempt: attempt)
                    continuation.yield(.disconnected(at: now(), retryInSeconds: delay))
                    do { try await wait(.backoff(seconds: delay)) } catch { break }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// One connection, until it fails. Returns true when it held, which resets the backoff.
    private func runConnection(
        select: @escaping @Sendable (VenueSnapshot) -> [String],
        continuation: AsyncStream<VenueClientEvent>.Continuation
    ) async -> Bool {
        let coins = SubscribedCoins()
        var opened: (any VenueSocket)?
        do {
            // With nothing to subscribe, no socket: refresh the snapshot until a market is listed.
            while true {
                opened = try await limited { try await open(coins, select: select, continuation: continuation) }
                guard opened == nil else { break }
                try await wait(.refresh)
            }
        } catch {
            return false
        }
        guard let socket = opened else { return false }
        let health = ConnectionHealth(openedAt: now())
        defer { socket.close() }
        do {
            try await withTaskCancellationHandler {
                try await withThrowingTaskGroup(of: Void.self) { group in
                    group.addTask { try await receiveLoop(socket, health: health, continuation: continuation) }
                    group.addTask {
                        try await repeating(.ping) { try await socket.send(HyperliquidAPI.pingMessage) }
                    }
                    group.addTask {
                        try await repeating(.refresh) {
                            try await refresh(socket: socket, coins: coins, select: select, continuation: continuation)
                        }
                    }
                    group.addTask { try await watchdog(health) }
                    // The first task to end ends the connection. Close before waiting for the others,
                    // so a receive that ignores cancellation is released.
                    defer {
                        socket.close()
                        group.cancelAll()
                    }
                    try await group.next()
                }
            } onCancel: {
                socket.close()
            }
        } catch {
            // Closed, failed or silent: the caller reconnects with backoff.
        }
        return await health.held(at: now())
    }

    /// The snapshot, then a socket subscribed to its markets; no socket when there is nothing to subscribe. Closed
    /// again if it fails or takes too long, which also releases a send the venue never takes.
    private func open(
        _ coins: SubscribedCoins,
        select: @Sendable (VenueSnapshot) -> [String],
        continuation: AsyncStream<VenueClientEvent>.Continuation
    ) async throws -> (any VenueSocket)? {
        let wanted = select(try await stampedSnapshot(continuation))
        guard !wanted.isEmpty else { return nil }
        let socket = try await sockets.connect()
        do {
            try await withTaskCancellationHandler {
                try await coins.subscribe(wanted, on: socket)
                try Task.checkCancellation()
            } onCancel: {
                socket.close()
            }
        } catch {
            socket.close()
            throw error
        }
        return socket
    }

    /// `work`, or an error once the venue has had its 15 seconds.
    private func limited<Value: Sendable>(
        _ work: @escaping @Sendable () async throws -> Value
    ) async throws -> Value {
        try await withThrowingTaskGroup(of: Value.self) { group in
            group.addTask { try await work() }
            group.addTask {
                try await wait(.answer)
                throw VenueClientError.noAnswer
            }
            defer { group.cancelAll() }
            guard let value = try await group.next() else { throw VenueClientError.noAnswer }
            return value
        }
    }

    /// A snapshot, reported with the time it was requested.
    private func stampedSnapshot(
        _ continuation: AsyncStream<VenueClientEvent>.Continuation
    ) async throws -> VenueSnapshot {
        let requestedAt = now()
        let result = try await snapshot()
        continuation.yield(.snapshot(result, at: requestedAt))
        return result
    }

    private func receiveLoop(
        _ socket: any VenueSocket,
        health: ConnectionHealth,
        continuation: AsyncStream<VenueClientEvent>.Continuation
    ) async throws {
        while !Task.isCancelled {
            let text = try await socket.receive()
            await health.inbound(at: now())
            switch VenueMessage.parse(text) {
            case .assetContext(let coin, let context):
                if context.validMark != nil { await health.markArrived() }
                continuation.yield(.assetContext(coin: coin, context: context, at: now()))
            case .error(let message):
                continuation.yield(.venueError(message, at: now()))
            case .subscribed, .pong, .other, .none:
                break
            }
        }
    }

    /// Ends the connection exactly 100 seconds after its last frame, pong included.
    private func watchdog(_ health: ConnectionHealth) async throws {
        while !Task.isCancelled {
            let remaining = await health.silenceRemaining(at: now())
            if remaining <= 0 { throw VenueClientError.silentSocket }
            try await wait(.liveness(milliseconds: remaining))
        }
    }

    /// The 60 second snapshot. Its failure is reported and the socket kept: its marks are still live.
    private func refresh(
        socket: any VenueSocket,
        coins: SubscribedCoins,
        select: @Sendable (VenueSnapshot) -> [String],
        continuation: AsyncStream<VenueClientEvent>.Continuation
    ) async throws {
        let latest: VenueSnapshot
        do {
            latest = try await limited { try await stampedSnapshot(continuation) }
        } catch {
            if Task.isCancelled { throw CancellationError() }
            continuation.yield(.refreshFailed(at: now()))
            return
        }
        try await coins.subscribe(select(latest), on: socket)
    }

    private func repeating(_ pause: ClientWait, _ action: @Sendable () async throws -> Void) async throws {
        while !Task.isCancelled {
            try await wait(pause)
            try await action()
        }
    }
}

/// When one connection opened and last heard from the venue, and whether it delivered a valid mark.
private actor ConnectionHealth {
    private let openedAt: Int64
    private var lastInbound: Int64
    private var deliveredMark = false

    init(openedAt: Int64) {
        self.openedAt = openedAt
        self.lastInbound = openedAt
    }

    func inbound(at time: Int64) {
        lastInbound = max(lastInbound, time)
    }

    func markArrived() {
        deliveredMark = true
    }

    /// Milliseconds left before the liveness deadline, 100 seconds after the last frame.
    func silenceRemaining(at time: Int64) -> Int64 {
        lastInbound + Int64(HyperliquidClient.silenceLimitSeconds) * 1_000 - time
    }

    /// The connection delivered a valid mark and stayed open for the hold period.
    func held(at time: Int64) -> Bool {
        deliveredMark && time - openedAt >= Int64(HyperliquidClient.holdSeconds) * 1_000
    }
}

/// Coins already subscribed on one socket, so a refresh subscribes only the new ones.
private actor SubscribedCoins {
    private var coins: Set<String> = []

    func subscribe(_ wanted: [String], on socket: any VenueSocket) async throws {
        for coin in wanted where !coins.contains(coin) {
            try await socket.send(HyperliquidAPI.subscribeMessage(coin: coin))
            coins.insert(coin)
        }
    }
}
