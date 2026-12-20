import Foundation

/// Shown while writes are disabled in live mode (product decision, 16 Dec 2026).
public let pricesDelayedMessage = "Prices delayed. Trading resumes when prices update."

/// Where a session's prices come from. A session picks one when it starts and never mixes them.
public enum MarketDataSource: String, Hashable, Sendable {
    /// The venue's public data: Hyperliquid's info API and one WebSocket.
    case live
    /// The deterministic demo walk, for the case's scripted scenarios. Demo data, not real prices.
    case demo
}

/// What a session reports to the screens and to the position checks.
public enum MarketDataEvent: Hashable, Sendable {
    /// The markets shown, in the spec's order. In live mode only those the venue lists. Sent with every
    /// snapshot, and first to a listener that joins a running session.
    case markets([LiveMarket])
    /// A fresh valid mark for a shown market. After Stale it comes after `restored` and its gap checks.
    case price(LiveMarket, at: Int64)
    /// No valid mark for 10 seconds, or the connection closed: the last reading stays, writes and fills stop.
    case stale(symbol: String, since: Int64)
    /// Prices are back for a market, with the gap and, when positions are open there, the venue's candles.
    case restored(symbol: String, gap: StaleGap)
    /// The gap check for one open position in a restored market.
    case gapChecked(positionID: String, symbol: String, outcome: GapOutcome)
    /// The connection is down; the next attempt starts after `retryInSeconds`.
    case disconnected(retryInSeconds: Int)
    /// The 60 second refresh failed; the socket and its live marks are kept.
    case refreshFailed
    /// The venue reported an error, for example a rejected subscription.
    case venueError(String)
}

/// One source of market data per session: `LiveMarketData` or `DemoMarketData`, never mixed.
public protocol MarketData: Actor {
    nonisolated var source: MarketDataSource { get }
    /// Listens to the session. The first listener starts it, a listener that joins later first gets
    /// the current state, and the session stops when the last listener leaves.
    nonisolated func events() -> AsyncStream<MarketDataEvent>
    func start()
    func stop()
    /// Markets shown, in the spec's order.
    func markets() -> [LiveMarket]
    func market(_ symbol: String) -> LiveMarket?
    func state(_ symbol: String) -> FeedStatus
    /// False unless the market's price is live: no ticket, close, add margin or auto close edit.
    func canWrite(_ symbol: String) -> Bool
    /// Resting limit orders and auto close trigger only on a live price.
    func canFill(_ symbol: String) -> Bool
}

/// The session for one source. Live and demo never share a session.
public enum MarketDataSessions {
    public static func make(
        _ source: MarketDataSource,
        client: @autoclosure () -> HyperliquidClient,
        demoSeed: UInt64 = DemoData.seed,
        openPositions: @escaping @Sendable (String) async -> [Position] = { _ in [] }
    ) -> any MarketData {
        switch source {
        case .live: LiveMarketData(client: client(), openPositions: openPositions)
        case .demo: DemoMarketData(seed: demoSeed)
        }
    }
}

/// The listeners of one session, held by the session actor.
struct Listeners {
    private var continuations: [Int: AsyncStream<MarketDataEvent>.Continuation] = [:]
    private var next = 0

    var isEmpty: Bool { continuations.isEmpty }

    mutating func add(_ continuation: AsyncStream<MarketDataEvent>.Continuation) -> Int {
        let id = next
        next += 1
        continuations[id] = continuation
        return id
    }

    mutating func remove(_ id: Int) {
        continuations[id] = nil
    }

    func yield(_ events: [MarketDataEvent]) {
        for event in events {
            for continuation in continuations.values { continuation.yield(event) }
        }
    }

    mutating func finishAll() {
        let ending = continuations.values
        continuations = [:]
        for continuation in ending { continuation.finish() }
    }
}

// MARK: Price feed

/// Live prices behind the same `PriceFeed` protocol as the demo walk, so screens do not change.
///
/// Every caller shares the session's one client and one socket. Ticks carry only valid venue marks
/// of listed markets; freshness, including Stale at once when the socket closes, comes from the
/// session (`state`, `canWrite`) and from `stale(for:)`. The demo walk is never mixed in.
public struct VenueFeed: PriceFeed {
    public let session: any MarketData

    public init(session: any MarketData) {
        self.session = session
    }

    public func ticks(for symbols: [String]) -> AsyncStream<PriceTick> {
        let wanted = Set(symbols)
        let events = session.events()
        return AsyncStream { continuation in
            let task = Task {
                var sequence = 0
                for await event in events {
                    guard case .price(let market, _) = event, wanted.contains(market.id) else { continue }
                    sequence += 1
                    continuation.yield(PriceTick(symbol: market.id, price: market.markPrice, sequence: sequence))
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Symbols among `symbols` that go Stale: no valid mark for 10 seconds, or the socket closed.
    public func stale(for symbols: [String]) -> AsyncStream<String> {
        let wanted = Set(symbols)
        let events = session.events()
        return AsyncStream { continuation in
            let task = Task {
                for await event in events {
                    if case .stale(let symbol, _) = event, wanted.contains(symbol) { continuation.yield(symbol) }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
