import Foundation

/// Demo mode: the deterministic walk over the 22 markets of the demo dataset, for the case's scripted scenarios.
/// Demo data, not real prices. Never mixed with live prices: a session is demo or live from the start.
/// Prices never go Stale here, so writes and fills are always allowed on a shown market.
public actor DemoMarketData: MarketData {
    nonisolated public let source = MarketDataSource.demo

    private var current: [String: LiveMarket]
    private let order: [String]
    private var walk: DemoPriceWalk
    private let now: @Sendable () -> Int64
    private let sleep: @Sendable (Int) async throws -> Void
    private let stepSeconds: Int
    private var listeners = Listeners()
    private var run: Task<Void, Never>?

    public init(
        seed: UInt64,
        markets: [Market] = DemoData.specMarkets,
        stepSeconds: Int = 1,
        now: @escaping @Sendable () -> Int64 = { Int64(Date().timeIntervalSince1970 * 1_000) },
        sleep: @escaping @Sendable (Int) async throws -> Void = {
            try await Task.sleep(nanoseconds: UInt64($0) * 1_000_000_000)
        }
    ) {
        current = Dictionary(
            markets.map { market in
                (
                    market.symbol,
                    LiveMarket(
                        listing: MarketListing(baseAsset: market.baseAsset, name: market.name),
                        markPrice: market.price,
                        change24h: market.change24h,
                        maxLeverage: market.maxLeverage,
                        margin: VenueMarginRule(maxLeverage: market.maxLeverage),
                        rules: DemoData.rules
                    )
                )
            },
            uniquingKeysWith: { first, _ in first }
        )
        order = markets.map(\.symbol)
        walk = DemoPriceWalk(markets: markets, seed: seed)
        self.now = now
        self.sleep = sleep
        self.stepSeconds = max(stepSeconds, 1)
    }

    public func markets() -> [LiveMarket] {
        order.compactMap { current[$0] }
    }

    public func market(_ symbol: String) -> LiveMarket? {
        current[symbol]
    }

    public func state(_ symbol: String) -> FeedStatus {
        current[symbol] == nil ? .stale : .live
    }

    public func canWrite(_ symbol: String) -> Bool {
        current[symbol] != nil
    }

    public func canFill(_ symbol: String) -> Bool {
        canWrite(symbol)
    }

    nonisolated public func events() -> AsyncStream<MarketDataEvent> {
        let (stream, continuation) = AsyncStream.makeStream(of: MarketDataEvent.self)
        let id = Task { await self.add(continuation) }
        continuation.onTermination = { _ in
            Task { await self.remove(await id.value) }
        }
        return stream
    }

    public func start() {
        guard run == nil else { return }
        run = Task { await self.walkPrices() }
    }

    public func stop() {
        run?.cancel()
        run = nil
        listeners.finishAll()
    }

    /// One step of the walk: every market moves, and each new price is reported.
    func step() -> [MarketDataEvent] {
        let at = now()
        return walk.next().compactMap { tick in
            guard let market = current[tick.symbol] else { return nil }
            let moved = market.moved(to: tick.price)
            current[tick.symbol] = moved
            return .price(moved, at: at)
        }
    }

    private func add(_ continuation: AsyncStream<MarketDataEvent>.Continuation) -> Int {
        let id = listeners.add(continuation)
        continuation.yield(.markets(markets()))
        start()
        return id
    }

    private func remove(_ id: Int) {
        listeners.remove(id)
        if listeners.isEmpty {
            run?.cancel()
            run = nil
        }
    }

    nonisolated private func walkPrices() async {
        while !Task.isCancelled {
            do { try await sleep(stepSeconds) } catch { return }
            await emitStep()
        }
    }

    private func emitStep() {
        listeners.yield(step())
    }
}
