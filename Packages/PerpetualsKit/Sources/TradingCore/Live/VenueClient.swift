import Foundation

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Sends a body to the venue's info endpoint and returns the answer.
public protocol VenueHTTP: Sendable {
    func post(_ body: Data) async throws -> Data
}

/// One open WebSocket connection to the venue.
public protocol VenueSocket: Sendable {
    func send(_ text: String) async throws
    /// The next text message. Throws when the connection closes.
    func receive() async throws -> String
    func close()
}

/// Opens WebSocket connections to the venue.
public protocol VenueSocketFactory: Sendable {
    func connect() async throws -> any VenueSocket
}

public enum VenueClientError: Error, Hashable, Sendable {
    case badURL
    case httpStatus(Int)
}

/// What the client reports while live mode runs.
public enum VenueClientEvent: Hashable, Sendable {
    /// A REST snapshot: at open, on every reconnect and every 60 seconds.
    case snapshot(VenueSnapshot, at: Int64)
    case assetContext(coin: String, context: VenueAssetContext, at: Int64)
    /// The connection failed or closed. The next attempt starts after `retryInSeconds`.
    case disconnected(at: Int64, retryInSeconds: Int)
}

/// Read only client for Hyperliquid's public data: one REST snapshot, one socket with one
/// `activeAssetCtx` subscription per market, reconnect with backoff.
public struct HyperliquidClient: Sendable {
    public static let snapshotRefreshSeconds = 60
    public static let pingSeconds = 50

    private let http: any VenueHTTP
    private let sockets: any VenueSocketFactory
    private let now: @Sendable () -> Int64
    private let sleep: @Sendable (Int) async throws -> Void

    public init(
        http: any VenueHTTP,
        sockets: any VenueSocketFactory,
        now: @escaping @Sendable () -> Int64 = { Int64(Date().timeIntervalSince1970 * 1_000) },
        sleep: @escaping @Sendable (Int) async throws -> Void = {
            try await Task.sleep(nanoseconds: UInt64($0) * 1_000_000_000)
        }
    ) {
        self.http = http
        self.sockets = sockets
        self.now = now
        self.sleep = sleep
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

    /// Runs live mode for `coins` until the stream's consumer stops: a snapshot, then the socket,
    /// reconnecting after 1, 2, 4, 8, 16 and then every 30 seconds, with a snapshot first each time.
    public func events(coins: [String]) -> AsyncStream<VenueClientEvent> {
        AsyncStream { continuation in
            let task = Task {
                var attempt = 0
                while !Task.isCancelled {
                    if await runConnection(coins: coins, continuation: continuation) { attempt = 0 }
                    guard !Task.isCancelled else { break }
                    attempt += 1
                    let delay = ReconnectBackoff.delaySeconds(attempt: attempt)
                    continuation.yield(.disconnected(at: now(), retryInSeconds: delay))
                    do { try await sleep(delay) } catch { break }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// One connection, until it fails. Returns true when the socket was subscribed.
    private func runConnection(
        coins: [String],
        continuation: AsyncStream<VenueClientEvent>.Continuation
    ) async -> Bool {
        var subscribed = false
        do {
            continuation.yield(.snapshot(try await snapshot(), at: now()))
            let socket = try await sockets.connect()
            defer { socket.close() }
            for coin in coins {
                try await socket.send(HyperliquidAPI.subscribeMessage(coin: coin))
            }
            subscribed = true
            try await withThrowingTaskGroup(of: Void.self) { group in
                group.addTask { try await receiveLoop(socket, continuation: continuation) }
                group.addTask {
                    try await repeating(every: Self.pingSeconds) { try await socket.send(HyperliquidAPI.pingMessage) }
                }
                group.addTask {
                    try await repeating(every: Self.snapshotRefreshSeconds) {
                        continuation.yield(.snapshot(try await snapshot(), at: now()))
                    }
                }
                // The first task to end, normally the receive loop on a closed socket, ends the connection.
                try await group.next()
                group.cancelAll()
            }
        } catch {
            return subscribed
        }
        return subscribed
    }

    private func receiveLoop(
        _ socket: any VenueSocket,
        continuation: AsyncStream<VenueClientEvent>.Continuation
    ) async throws {
        while !Task.isCancelled {
            let text = try await socket.receive()
            if case .assetContext(let coin, let context) = VenueMessage.parse(text) {
                continuation.yield(.assetContext(coin: coin, context: context, at: now()))
            }
        }
    }

    private func repeating(every seconds: Int, _ action: @Sendable () async throws -> Void) async throws {
        while !Task.isCancelled {
            try await sleep(seconds)
            try await action()
        }
    }
}

// MARK: URLSession

/// `POST /info` over URLSession. URLSession is safe to use from any thread.
public final class URLSessionVenueHTTP: VenueHTTP, @unchecked Sendable {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func post(_ body: Data) async throws -> Data {
        guard let url = HyperliquidAPI.infoURL else { throw VenueClientError.badURL }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        let session = session
        return try await withCheckedThrowingContinuation { continuation in
            session.dataTask(with: request) { data, response, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let status = (response as? HTTPURLResponse)?.statusCode, status != 200 {
                    continuation.resume(throwing: VenueClientError.httpStatus(status))
                } else {
                    continuation.resume(returning: data ?? Data())
                }
            }
            .resume()
        }
    }
}

/// The venue socket over `URLSessionWebSocketTask`. URLSession is safe to use from any thread.
public final class URLSessionVenueSockets: VenueSocketFactory, @unchecked Sendable {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func connect() async throws -> any VenueSocket {
        guard let url = HyperliquidAPI.socketURL else { throw VenueClientError.badURL }
        let task = session.webSocketTask(with: url)
        task.resume()
        return URLSessionVenueSocket(task: task)
    }
}

/// Wraps the task, which the platform manages on its own queue.
private final class URLSessionVenueSocket: VenueSocket, @unchecked Sendable {
    private let task: URLSessionWebSocketTask

    init(task: URLSessionWebSocketTask) {
        self.task = task
    }

    func send(_ text: String) async throws {
        try await task.send(.string(text))
    }

    func receive() async throws -> String {
        let message = try await task.receive()
        if case .string(let text) = message { return text }
        if case .data(let data) = message { return String(bytes: data, encoding: .utf8) ?? "" }
        return ""
    }

    func close() {
        task.cancel(with: .normalClosure, reason: nil)
    }
}

// MARK: Price feed

/// Live prices behind the same `PriceFeed` protocol as the demo walk, so screens do not change.
/// The demo walk is never mixed in: a market without fresh marks simply emits nothing (Stale).
public struct VenueFeed: PriceFeed {
    public let client: HyperliquidClient
    public let markets: [Market]

    public init(client: HyperliquidClient, markets: [Market]) {
        self.client = client
        self.markets = markets
    }

    public func ticks(for symbols: [String]) -> AsyncStream<PriceTick> {
        let selected = markets.filter { symbols.contains($0.symbol) }
        let symbolByCoin = Dictionary(
            selected.map { (LiveMarkets.venueName(for: $0), $0.symbol) }, uniquingKeysWith: { first, _ in first }
        )
        let events = client.events(coins: selected.map(LiveMarkets.venueName(for:)))
        return AsyncStream { continuation in
            let task = Task {
                var sequence = 0
                for await event in events {
                    for (coin, mark) in Self.marks(in: event) {
                        guard let symbol = symbolByCoin[coin] else { continue }
                        sequence += 1
                        continuation.yield(PriceTick(symbol: symbol, price: mark, sequence: sequence))
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Valid marks carried by one client event, by venue coin.
    static func marks(in event: VenueClientEvent) -> [(coin: String, mark: Decimal)] {
        switch event {
        case .snapshot(let snapshot, _):
            snapshot.assets.compactMap { entry in entry.context.validMark.map { (entry.asset.name, $0) } }
        case .assetContext(let coin, let context, _):
            context.validMark.map { [(coin, $0)] } ?? []
        case .disconnected:
            []
        }
    }
}
