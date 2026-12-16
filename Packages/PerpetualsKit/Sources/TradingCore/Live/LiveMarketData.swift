import Foundation

/// Shown while writes are disabled in live mode (PM ruling, 16 Dec 2026).
public let pricesDelayedMessage = "Prices delayed. Trading resumes when prices update."

/// What a live session reports to the screens and to the position checks.
public enum MarketDataEvent: Hashable, Sendable {
    /// The markets shown, in the spec's order: only those the venue lists. Sent with every snapshot.
    case markets([LiveMarket])
    /// A fresh valid mark for a listed market.
    case price(LiveMarket, at: Int64)
    /// No valid mark for 10 seconds, or the connection closed: the last reading stays, writes and fills stop.
    case stale(symbol: String, since: Int64)
    /// Prices are back for a market, with the gap and the venue's candles that cover it.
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

/// One live mode session: the venue client, the market list and the feed states in one object.
///
/// It enforces the live rules itself instead of trusting its caller: markets come only from the
/// venue's snapshot (the spec's markets the venue lists, never a demo price), a market with no valid
/// mark for 10 seconds or a closed connection goes Stale with writes and fills off, and a fresh mark
/// after Stale reads the gap's candles and runs the liquidation check on every open position in that
/// market. There is no demo walk here; demo mode uses `DemoPriceFeed` and the two never mix.
public actor LiveMarketData {
    /// Freshness is checked once a second.
    public static let checkSeconds = 1

    private let client: HyperliquidClient
    private let catalogue: [MarketListing]
    private let now: @Sendable () -> Int64
    private let sleep: @Sendable (Int) async throws -> Void
    private let openPositions: @Sendable (String) async -> [Position]

    private var listed: [String: LiveMarket] = [:]
    private var feed = FeedStateMachine(symbols: [])
    private var loaded = false
    private var listeners: [Int: AsyncStream<MarketDataEvent>.Continuation] = [:]
    private var nextListener = 0
    private var run: Task<Void, Never>?
    /// Bumped on every start, so a stopped run cannot end a newer one.
    private var generation = 0

    /// - Parameters:
    ///   - openPositions: the simulated open positions of a market, for the gap check on Restored.
    public init(
        client: HyperliquidClient,
        catalogue: [MarketListing] = LiveMarkets.catalogue,
        now: @escaping @Sendable () -> Int64 = { Int64(Date().timeIntervalSince1970 * 1_000) },
        sleep: @escaping @Sendable (Int) async throws -> Void = {
            try await Task.sleep(nanoseconds: UInt64($0) * 1_000_000_000)
        },
        openPositions: @escaping @Sendable (String) async -> [Position] = { _ in [] }
    ) {
        self.client = client
        self.catalogue = catalogue
        self.now = now
        self.sleep = sleep
        self.openPositions = openPositions
    }

    // MARK: Reading

    /// Markets shown, in the spec's order: only those the venue lists.
    public func markets() -> [LiveMarket] {
        catalogue.compactMap { listed[$0.symbol] }
    }

    public func market(_ symbol: String) -> LiveMarket? {
        listed[symbol]
    }

    /// Loading before the first snapshot. A market the venue does not list (or stopped listing) reads Stale.
    public func state(_ symbol: String) -> FeedStatus {
        guard loaded else { return .loading }
        guard listed[symbol] != nil, let status = feed[symbol]?.status else { return .stale }
        return status
    }

    /// False unless the market's price is live: no ticket, close, add margin or auto close edit.
    public func canWrite(_ symbol: String) -> Bool {
        state(symbol) == .live
    }

    /// Resting limit orders and auto close trigger only on a live price.
    public func canFill(_ symbol: String) -> Bool {
        state(symbol) == .live
    }

    // MARK: Running

    /// Listens to the session. The first listener starts it: one client and one socket, however many
    /// listen. The stream ends when the session stops.
    nonisolated public func events() -> AsyncStream<MarketDataEvent> {
        let (stream, continuation) = AsyncStream.makeStream(of: MarketDataEvent.self)
        let id = Task { await self.add(continuation) }
        continuation.onTermination = { _ in
            Task {
                await self.remove(await id.value)
            }
        }
        return stream
    }

    /// Starts the session if it is not running: the client's events, and the Stale clock once a second.
    public func start() {
        guard run == nil else { return }
        generation += 1
        let current = generation
        run = Task {
            await self.runSession()
            self.finished(current)
        }
    }

    nonisolated private func runSession() async {
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.consumeClient() }
            group.addTask { await self.runClock() }
            // The client stream ends only when it stops for good; the clock stops with it.
            await group.next()
            group.cancelAll()
        }
    }

    /// Stops the session: the socket closes and every listener's stream ends.
    public func stop() {
        run?.cancel()
        run = nil
        finishListeners()
    }

    private func add(_ continuation: AsyncStream<MarketDataEvent>.Continuation) -> Int {
        let id = nextListener
        nextListener += 1
        listeners[id] = continuation
        start()
        return id
    }

    private func remove(_ id: Int) {
        listeners[id] = nil
    }

    private func finished(_ ended: Int) {
        guard ended == generation, run != nil else { return }
        run = nil
        finishListeners()
    }

    private func finishListeners() {
        let ending = listeners.values
        listeners = [:]
        for continuation in ending { continuation.finish() }
    }

    private func emit(_ events: [MarketDataEvent]) {
        for event in events {
            for continuation in listeners.values { continuation.yield(event) }
        }
    }

    nonisolated private func consumeClient() async {
        let catalogue = catalogue
        let stream = client.events { snapshot in
            LiveMarkets.listed(in: snapshot, catalogue: catalogue).map(\.listing.baseAsset)
        }
        for await event in stream {
            await emit(await apply(event))
        }
    }

    nonisolated private func runClock() async {
        while !Task.isCancelled {
            do { try await sleep(Self.checkSeconds) } catch { return }
            await emit(await tick(at: now()))
        }
    }

    // MARK: Rules

    /// Applies one client event and returns what the session reports.
    public func apply(_ event: VenueClientEvent) async -> [MarketDataEvent] {
        switch event {
        case .snapshot(let snapshot, let time):
            return await applySnapshot(snapshot, at: time)
        case .assetContext(let coin, let context, let time):
            let symbol = "\(coin)-USD"
            // Only a market the venue lists counts; an unusable or late mark keeps the last reading.
            guard let market = listed[symbol], let updated = market.updated(with: context) else { return [] }
            if let last = feed[symbol]?.lastMarkAt, time < last { return [] }
            listed[symbol] = updated
            return await outputs(
                feed.receiveMark(updated.markPrice, symbol: symbol, at: time), price: updated, at: time)
        case .disconnected(_, let retry):
            return feed.socketClosed().compactMap(stale) + [.disconnected(retryInSeconds: retry)]
        case .refreshFailed:
            return [.refreshFailed]
        case .venueError(let message, _):
            return [.venueError(message)]
        }
    }

    /// The clock moved: markets without a valid mark for 10 seconds go Stale.
    public func tick(at time: Int64) -> [MarketDataEvent] {
        feed.advance(to: time).compactMap(stale)
    }

    private func applySnapshot(_ snapshot: VenueSnapshot, at time: Int64) async -> [MarketDataEvent] {
        let markets = LiveMarkets.listed(in: snapshot, catalogue: catalogue)
        listed = Dictionary(uniqueKeysWithValues: markets.map { ($0.id, $0) })
        loaded = true
        feed.track(markets.map(\.id))
        var results: [MarketDataEvent] = [.markets(markets)]
        for market in markets {
            let changes = feed.receiveMark(market.markPrice, symbol: market.id, at: time)
            results += await outputs(changes, price: market, at: time)
        }
        return results
    }

    private func outputs(_ changes: [FeedEvent], price market: LiveMarket, at time: Int64) async -> [MarketDataEvent] {
        var results: [MarketDataEvent] = [.price(market, at: time)]
        for change in changes {
            guard case .restored(let symbol, let gap) = change else { continue }
            results += await restored(symbol: symbol, market: market, gap: gap)
        }
        return results
    }

    /// Prices are back: read the gap's candles, then run the liquidation check on every open position.
    private func restored(symbol: String, market: LiveMarket, gap: StaleGap) async -> [MarketDataEvent] {
        let coin = market.listing.baseAsset
        let candles = (try? await client.candles(gap.candleRequestBody(coin: coin))) ?? []
        let covered = StaleGap(
            staleSince: gap.staleSince,
            restoredAt: gap.restoredAt,
            firstRestoredMark: gap.firstRestoredMark,
            candles: candles
        )
        var results: [MarketDataEvent] = [.restored(symbol: symbol, gap: covered)]
        for position in await openPositions(symbol) {
            let outcome = try? StaleGapCheck.liquidationDuringGap(
                direction: position.direction,
                liquidationPrice: position.liquidationPrice(rules: market.rules),
                gap: covered
            )
            results.append(.gapChecked(positionID: position.id, symbol: symbol, outcome: outcome ?? .notLiquidated))
        }
        return results
    }

    private func stale(_ change: FeedEvent) -> MarketDataEvent? {
        guard case .stale(let symbol, let since) = change else { return nil }
        return .stale(symbol: symbol, since: since)
    }
}

// MARK: Price feed

/// Live prices behind the same `PriceFeed` protocol as the demo walk, so screens do not change.
///
/// Every caller shares the session's one client and one socket. Ticks carry only valid venue marks
/// of listed markets; freshness, including Stale at once when the socket closes, comes from the
/// session (`state`, `canWrite`) and from `stale(for:)`. The demo walk is never mixed in.
public struct VenueFeed: PriceFeed {
    public let session: LiveMarketData

    public init(session: LiveMarketData) {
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
