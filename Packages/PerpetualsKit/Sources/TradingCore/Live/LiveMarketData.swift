import Foundation

/// One live mode session: the venue client, the market list and the feed states in one object.
///
/// It enforces the live rules itself instead of trusting its caller:
/// - markets come only from the venue's snapshot: the spec's markets the venue lists, never a demo price;
/// - a snapshot counts as of the time it was requested, so a newer socket mark stays, while the
///   venue's leverage and tiers from the snapshot still apply;
/// - a market with no valid mark for 10 seconds, or a closed connection, goes Stale with writes and fills off;
/// - when prices return, the session reports `restored`, then the gap check of each open position, then
///   the price. A market with open positions stays Stale while the gap's candles load, for at most
///   5 seconds; past that, or if they fail, the first restored mark decides. That work runs beside the
///   event path, so other markets' prices keep flowing; a market with no open position needs no
///   candles and is never held.
/// There is no demo walk here; `DemoMarketData` is the other source and the two never mix.
public actor LiveMarketData: MarketData {
    /// Freshness is checked once a second.
    public static let checkSeconds = 1
    /// The longest a restored market with open positions waits for the gap's candles.
    public static let candleWaitSeconds = 5

    nonisolated public let source = MarketDataSource.live

    private let client: HyperliquidClient
    private let catalogue: [MarketListing]
    private let now: @Sendable () -> Int64
    private let sleep: @Sendable (Int) async throws -> Void
    private let openPositions: @Sendable (String) async -> [Position]
    private let openedAt: @Sendable (String) async -> Int64?

    private var listed: [String: LiveMarket] = [:]
    private var feed = FeedStateMachine(symbols: [])
    private var loaded = false
    /// The socket has sent a price: the snapshot alone does not show that prices will go on arriving.
    public private(set) var isDelivering = false
    private var listeners = Listeners()
    /// True while anyone listens.
    var hasListeners: Bool { !listeners.isEmpty }
    private var run: Task<Void, Never>?
    /// Bumped on every start, so a stopped run cannot end a newer one.
    private var generation = 0
    /// Markets whose gap check is running: their latest price waits for it.
    private(set) var restoring: [String: (market: LiveMarket, at: Int64)] = [:]
    /// Identifies each pending restore, so only its own answer can finish it.
    private var restoreTokens: [String: Int] = [:]
    private var restoreCount = 0
    /// Where each pending gap started, so a lost connection can put the market back as it was.
    private var restoringSince: [String: Int64] = [:]
    private var restoreTasks: [String: [Task<Void, Never>]] = [:]

    /// - Parameters:
    ///   - openPositions: the simulated open positions of a market, for the gap check on Restored.
    ///   - openedAt: when the position with an id opened, epoch milliseconds.
    public init(
        client: HyperliquidClient,
        catalogue: [MarketListing] = LiveMarkets.catalogue,
        now: @escaping @Sendable () -> Int64 = { Int64(Date().timeIntervalSince1970 * 1_000) },
        sleep: @escaping @Sendable (Int) async throws -> Void = {
            try await Task.sleep(nanoseconds: UInt64($0) * 1_000_000_000)
        },
        openPositions: @escaping @Sendable (String) async -> [Position] = { _ in [] },
        openedAt: @escaping @Sendable (String) async -> Int64? = { _ in nil }
    ) {
        self.client = client
        self.catalogue = catalogue
        self.now = now
        self.sleep = sleep
        self.openPositions = openPositions
        self.openedAt = openedAt
    }

    // MARK: Reading

    public func markets() -> [LiveMarket] {
        catalogue.compactMap { listed[$0.symbol] }
    }

    public func market(_ symbol: String) -> LiveMarket? {
        listed[symbol]
    }

    /// Loading before the first snapshot. A market the venue does not list (or stopped listing), or one
    /// waiting for its gap check, reads Stale.
    public func state(_ symbol: String) -> FeedStatus {
        guard loaded else { return .loading }
        guard listed[symbol] != nil, restoring[symbol] == nil, let status = feed[symbol]?.status else { return .stale }
        return status
    }

    public func canWrite(_ symbol: String) -> Bool {
        state(symbol) == .live
    }

    public func canFill(_ symbol: String) -> Bool {
        canWrite(symbol)
    }

    /// The candles of a market's chart, from two requests at once.
    public func chart(_ symbol: String) async throws -> ChartCandles {
        guard let coin = listed[symbol]?.listing.baseAsset else { throw VenueClientError.badURL }
        let time = now()
        async let hour = client.candles(HyperliquidAPI.hourCandlesBody(coin: coin, now: time))
        async let day = client.candles(HyperliquidAPI.dayCandlesBody(coin: coin, now: time))
        return ChartCandles(hour: try await hour, day: try await day, now: time)
    }

    // MARK: Running

    nonisolated public func events() -> AsyncStream<MarketDataEvent> {
        events(autostart: true)
    }

    /// With `autostart` off the listener only listens, for tests that drive `apply` themselves.
    nonisolated func events(autostart: Bool) -> AsyncStream<MarketDataEvent> {
        let (stream, continuation) = AsyncStream.makeStream(of: MarketDataEvent.self)
        let id = Task { await self.add(continuation, autostart: autostart) }
        continuation.onTermination = { _ in
            Task { await self.remove(await id.value) }
        }
        return stream
    }

    public func start() {
        guard run == nil else { return }
        generation += 1
        let current = generation
        run = Task {
            await self.runSession()
            self.finished(current)
        }
    }

    /// Stops the session: the socket closes, pending gap checks are cancelled and every stream ends.
    public func stop() {
        stopRunning()
        listeners.finishAll()
    }

    private func stopRunning() {
        run?.cancel()
        run = nil
        for task in restoreTasks.values.joined() { task.cancel() }
        restoreTasks = [:]
        restoring = [:]
        restoringSince = [:]
    }

    /// A listener joins: it first gets the current state, then live events.
    private func add(_ continuation: AsyncStream<MarketDataEvent>.Continuation, autostart: Bool) -> Int {
        let id = listeners.add(continuation)
        for event in replay() { continuation.yield(event) }
        if autostart { start() }
        return id
    }

    /// The last listener leaving stops the session and closes the socket.
    private func remove(_ id: Int) {
        listeners.remove(id)
        if listeners.isEmpty { stopRunning() }
    }

    private func replay() -> [MarketDataEvent] {
        guard loaded else { return [] }
        var events: [MarketDataEvent] = [.markets(markets())]
        for market in markets() {
            guard let reading = feed[market.id], let at = reading.lastMarkAt else { continue }
            if state(market.id) == .stale {
                events.append(.stale(symbol: market.id, since: at))
            } else {
                events.append(.price(market, at: at))
            }
        }
        return events
    }

    private func finished(_ ended: Int) {
        guard ended == generation, run != nil else { return }
        run = nil
        listeners.finishAll()
    }

    private func emit(_ events: [MarketDataEvent]) {
        listeners.yield(events)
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

    /// Applies one client event and returns what the session reports at once. Gap checks that need
    /// candles report later, to the listeners.
    public func apply(_ event: VenueClientEvent) async -> [MarketDataEvent] {
        switch event {
        case .snapshot(let snapshot, let requestedAt):
            return await applySnapshot(snapshot, requestedAt: requestedAt)
        case .assetContext(let coin, let context, let time):
            let symbol = "\(coin)-USD"
            // Only a market the venue lists counts; an unusable or late mark keeps the last reading.
            guard let market = listed[symbol], let updated = market.updated(with: context) else { return [] }
            if let last = feed[symbol]?.lastMarkAt, time < last { return [] }
            listed[symbol] = updated
            isDelivering = true
            return await arrived(updated, at: time)
        case .disconnected(_, let retry):
            dropPendingRestores()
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

    private func applySnapshot(_ snapshot: VenueSnapshot, requestedAt time: Int64) async -> [MarketDataEvent] {
        let venue = LiveMarkets.listed(in: snapshot, catalogue: catalogue)
        var next: [String: LiveMarket] = [:]
        var fresh: [LiveMarket] = []
        for market in venue {
            // A snapshot older than the price shown keeps that price and takes the venue's rules.
            if let known = listed[market.id], let last = feed[market.id]?.lastMarkAt, last > time {
                next[market.id] = known.keepingFigures(withRulesOf: market)
            } else {
                next[market.id] = market
                fresh.append(market)
            }
        }
        listed = next
        loaded = true
        feed.track(venue.map(\.id))
        var results: [MarketDataEvent] = [.markets(markets())]
        for market in fresh {
            results += await arrived(market, at: time)
        }
        return results
    }

    /// A valid mark: Live, or Restored first when it ends a Stale gap. The price waits for the gap check.
    private func arrived(_ market: LiveMarket, at time: Int64) async -> [MarketDataEvent] {
        let symbol = market.id
        let changes = feed.receiveMark(market.markPrice, symbol: symbol, at: time)
        if let held = restoring[symbol] {
            // The gap check is still running: keep the newest mark for when it ends.
            if time >= held.at { restoring[symbol] = (market, time) }
            return []
        }
        guard let gap = changes.lazy.compactMap(Self.restoredGap).first else {
            return [.price(market, at: time)]
        }
        let positions = await openPositions(symbol)
        guard !positions.isEmpty else {
            return [.restored(symbol: symbol, gap: gap), .price(market, at: time)]
        }
        var watched: [(Position, Int64?)] = []
        for position in positions { watched.append((position, await openedAt(position.id))) }
        restoring[symbol] = (market, time)
        restoringSince[symbol] = gap.staleSince
        restoreCount += 1
        let token = restoreCount
        restoreTokens[symbol] = token
        // The candles and a 5 second limit race; the first to finish runs the gap check.
        let client = client
        let sleep = sleep
        let body = gap.candleRequestBody(coin: market.listing.baseAsset)
        let fetch = Task { [watched] in
            let candles = (try? await client.candles(body)) ?? []
            self.finishRestore(symbol, token: token, gap: gap, candles: candles, positions: watched)
        }
        let limit = Task { [watched] in
            do { try await sleep(Self.candleWaitSeconds) } catch { return }
            self.finishRestore(symbol, token: token, gap: gap, candles: [], positions: watched)
        }
        restoreTasks[symbol] = [fetch, limit]
        return []
    }

    /// The gap check is done: report Restored and each position's outcome, then the latest price.
    private func finishRestore(
        _ symbol: String, token: Int, gap: StaleGap, candles: [VenueCandle], positions: [(Position, Int64?)]
    ) {
        // A late answer from a dropped or earlier restore of the same market changes nothing.
        guard restoreTokens[symbol] == token, let held = restoring.removeValue(forKey: symbol) else { return }
        restoreTokens[symbol] = nil
        restoringSince[symbol] = nil
        for task in restoreTasks.removeValue(forKey: symbol) ?? [] { task.cancel() }
        let covered = StaleGap(
            staleSince: gap.staleSince,
            restoredAt: gap.restoredAt,
            firstRestoredMark: gap.firstRestoredMark,
            candles: candles
        )
        var events: [MarketDataEvent] = [.restored(symbol: symbol, gap: covered)]
        let rules = listed[symbol]?.rules ?? held.market.rules
        for (position, opened) in positions {
            let outcome = try? StaleGapCheck.liquidationDuringGap(
                direction: position.direction,
                liquidationPrice: position.liquidationPrice(rules: rules),
                gap: covered,
                openedAt: opened
            )
            events.append(.gapChecked(positionID: position.id, symbol: symbol, outcome: outcome ?? .notLiquidated))
        }
        if feed[symbol]?.status == .live {
            events.append(.price(held.market, at: held.at))
        }
        emit(events)
    }

    /// The connection was lost while gap checks waited for candles: drop them, and keep each market
    /// Stale from the start of its original gap, so the next restore checks the whole gap at once.
    private func dropPendingRestores() {
        for (symbol, since) in restoringSince {
            for task in restoreTasks.removeValue(forKey: symbol) ?? [] { task.cancel() }
            feed.markStale(symbol, since: since)
        }
        restoring = [:]
        restoringSince = [:]
    }

    private static func restoredGap(_ change: FeedEvent) -> StaleGap? {
        guard case .restored(_, let gap) = change else { return nil }
        return gap
    }

    private func stale(_ change: FeedEvent) -> MarketDataEvent? {
        guard case .stale(let symbol, let since) = change else { return nil }
        return .stale(symbol: symbol, since: since)
    }
}
