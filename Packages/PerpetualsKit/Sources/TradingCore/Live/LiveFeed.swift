import Foundation

/// Live prices as the screens read them. The venue can send many prices a second; the screens draw at most twice a
/// second, so the feed gathers what arrives and hands over one view at a time.
///
/// It also starts a visit (`start`), keeps the candles of the charts that were opened, and reports a liquidation the
/// gap check finds before it hands over the price that ended the gap.
@MainActor
public final class LiveFeed {
    /// At most two draws a second.
    nonisolated public static let drawMilliseconds = 500
    /// How long a visit waits for live prices before it says they did not answer.
    nonisolated public static let startSeconds = 6
    /// A chart request that has not answered in this long has failed.
    nonisolated public static let chartSeconds = 8

    /// What the screens draw.
    public struct View: Sendable {
        public fileprivate(set) var markets: [LiveMarket] = []
        /// The markets as of the last snapshot, once a minute: what lists are ordered by, so rows do not jump.
        public fileprivate(set) var ranking: [LiveMarket] = []
        public fileprivate(set) var lastUpdate: [String: Date] = [:]
        /// Markets with no valid price for 10 seconds, on a lost connection, or waiting for their gap check.
        public fileprivate(set) var stale: Set<String> = []
        /// The charts that were opened, by symbol.
        public fileprivate(set) var charts: [String: MarketChart] = [:]
    }

    /// Called with each new view, after `show`.
    public var onView: @MainActor (View) -> Void = { _ in }
    /// The open positions of the visit, for the gap check.
    public var openPositions: @MainActor () -> [Position] = { [] }
    /// A position reached its liquidation price while prices were delayed: which, at what price, and when.
    public var onLiquidation: @MainActor (_ positionID: String, _ price: Decimal, _ at: Date) -> Void = { _, _, _ in }

    private struct Candles {
        var status = MarketChart.Status.loading
        var hour: [PricePoint] = []
        var day: [PricePoint] = []
        var high24h: Decimal?
        /// Prices were delayed since: asked for again when the chart is next opened, or at once if it is open.
        var isOutdated = false
    }

    private let client: HyperliquidClient
    private let now: @Sendable () -> Date
    private let sleep: @Sendable (_ milliseconds: Int) async throws -> Void
    private var session: LiveMarketData?
    private var view = View()
    private var trails: [String: [PricePoint]] = [:]
    private var candles: [String: Candles] = [:]
    private var requests: [String: Task<Void, Never>] = [:]
    private var openSymbol: String?
    private var running: Task<Void, Never>?
    private var drawing: Task<Void, Never>?
    private var drawnAt = Date.distantPast
    /// Nothing is drawn before the visit starts: its first view then has every market.
    private var isShown = false

    public init(
        client: HyperliquidClient,
        now: @escaping @Sendable () -> Date = { Date() },
        sleep: @escaping @Sendable (_ milliseconds: Int) async throws -> Void = {
            try await Task.sleep(nanoseconds: UInt64(max($0, 0)) * 1_000_000)
        }
    ) {
        self.client = client
        self.now = now
        self.sleep = sleep
    }

    /// The markets with their last prices.
    public var markets: [LiveMarket] { view.markets }

    // MARK: Starting

    /// Asks for live prices. True once the snapshot and a price from the socket have both arrived, so a network that
    /// lets one through and blocks the other never opens a visit that would freeze. An error, an answer that cannot be
    /// read, a closed socket, an example market missing or below its leverage, or 6 seconds without both is a failure,
    /// and the connection is closed.
    public func start() async -> Bool {
        stop()
        let seconds: @Sendable (Int) async throws -> Void = {
            try await Task.sleep(nanoseconds: UInt64($0) * 1_000_000_000)
        }
        let session = LiveMarketData(
            client: client, now: { [now] in Int64(now().timeIntervalSince1970 * 1_000) }, sleep: seconds,
            openPositions: { [weak self] symbol in await self?.positions(in: symbol) ?? [] })
        self.session = session
        let (answers, answer) = AsyncStream.makeStream(of: Bool.self)
        running = Task { [weak self] in
            for await event in session.events() {
                guard let self, !Task.isCancelled else { break }
                receive(event)
                if case .disconnected = event { answer.yield(false) }
                if case .price = event, await session.hasDelivered { answer.yield(true) }
            }
            answer.yield(false)
        }
        let limit = Task { [sleep] in
            try? await sleep(Self.startSeconds * 1_000)
            if !Task.isCancelled { answer.yield(false) }
        }
        defer {
            limit.cancel()
            answer.finish()
        }
        let hasPrices = await withTaskCancellationHandler {
            await Self.first(of: answers)
        } onCancel: {
            answer.yield(false)
        }
        let isReady = hasPrices && !Task.isCancelled && ExamplePositions.placed(on: markets) != nil
        if !isReady { stop() }
        return isReady
    }

    nonisolated private static func first(of answers: AsyncStream<Bool>) async -> Bool {
        for await answer in answers { return answer }
        return false
    }

    private func positions(in symbol: String) -> [Position] {
        openPositions().filter { $0.marketSymbol == symbol }
    }

    /// The visit starts: the first view, with the prices the account was placed around.
    public func show() {
        isShown = true
        flush()
    }

    /// Closes the connection and drops what was asked for.
    public func stop() {
        running?.cancel()
        running = nil
        drawing?.cancel()
        drawing = nil
        for request in requests.values { request.cancel() }
        requests = [:]
        if let session { Task { await session.stop() } }
        session = nil
    }

    // MARK: Prices

    private func receive(_ event: MarketDataEvent) {
        switch event {
        case .markets(let markets):
            for market in markets { place(market) }
            view.ranking = markets
            // A market the venue stopped listing keeps its last price, as delayed.
            view.stale.formUnion(Set(view.markets.map(\.id)).subtracting(markets.map(\.id)))
        case .price(let market, let time):
            let at = Date(timeIntervalSince1970: Double(time) / 1_000)
            place(market)
            view.stale.remove(market.id)
            view.lastUpdate[market.id] = at
            extendTrail(of: market, at: at)
        case .stale(let symbol, _):
            view.stale.insert(symbol)
        case .gapChecked(let id, _, .liquidated(let price, let time, _)):
            // Before the fresh price: the position is gone when the screens draw it.
            onLiquidation(id, price, Date(timeIntervalSince1970: Double(time) / 1_000))
        case .restored(let symbol, _):
            guard candles[symbol] != nil else { break }
            candles[symbol]?.isOutdated = true
            if openSymbol == symbol { load(symbol) }
        case .gapChecked, .disconnected, .refreshFailed, .venueError:
            return
        }
        draw()
    }

    /// Keeps the venue's markets in the product's order.
    private func place(_ market: LiveMarket) {
        if let index = view.markets.firstIndex(where: { $0.id == market.id }) {
            view.markets[index] = market
            return
        }
        let order = LiveMarkets.catalogue.map(\.symbol)
        view.markets.append(market)
        view.markets.sort { (order.firstIndex(of: $0.id) ?? 0) < (order.firstIndex(of: $1.id) ?? 0) }
    }

    private func extendTrail(of market: LiveMarket, at time: Date) {
        var trail = trails[market.id] ?? []
        if let last = trail.last {
            guard time >= last.time else { return }
            // Only the last price between two draws is ever on screen, so only that one is kept.
            if last.time == time || (isShown && last.time > drawnAt) { trail.removeLast() }
        }
        let price = NSDecimalNumber(decimal: market.markPrice).doubleValue
        trails[market.id] = PriceTrail.adding(PricePoint(time: time, price: price), to: trail)
    }

    /// Now if the last draw is old enough, otherwise when it will be.
    private func draw() {
        guard isShown, drawing == nil else { return }
        let wait = Self.drawMilliseconds - Int(now().timeIntervalSince(drawnAt) * 1_000)
        guard wait > 0 else { return flush() }
        drawing = Task { [weak self, sleep] in
            try? await sleep(wait)
            guard !Task.isCancelled else { return }
            self?.flush()
        }
    }

    private func flush() {
        drawing = nil
        drawnAt = now()
        view.charts = candles.reduce(into: [:]) { charts, item in
            charts[item.key] = chart(item.value, trail: trails[item.key] ?? [])
        }
        onView(view)
    }

    private func chart(_ candles: Candles, trail: [PricePoint]) -> MarketChart {
        guard candles.status == .ready else { return MarketChart(status: candles.status) }
        return MarketChart(
            status: .ready, history: PriceHistory(hour: candles.hour, day: candles.day, visit: trail),
            high24h: candles.high24h)
    }

    // MARK: Charts

    /// The chart on screen, or none. Its candles are kept for the visit and asked for again only after a gap or a
    /// failure.
    public func openChart(_ symbol: String?) {
        openSymbol = symbol
        guard let symbol else { return }
        let known = candles[symbol]
        if known == nil || known?.status == .failed || known?.isOutdated == true { load(symbol) }
    }

    private func load(_ symbol: String) {
        guard requests[symbol] == nil, let coin = view.markets.first(where: { $0.id == symbol })?.listing.baseAsset
        else { return }
        // After a gap the points it already has stay on screen until the new ones arrive.
        let hadPoints = candles[symbol]?.status == .ready
        if !hadPoints { candles[symbol] = Candles() }
        let asked = now()
        requests[symbol] = Task { [weak self, client, sleep] in
            let answer = await Self.candles(coin, at: asked, client: client, sleep: sleep)
            guard !Task.isCancelled, let self else { return }
            requests[symbol] = nil
            if let answer {
                candles[symbol] = answer
            } else if !hadPoints {
                candles[symbol] = Candles(status: .failed)
            }
            draw()
        }
        draw()
    }

    /// Both answers of a chart, or `nil` after an error, an empty answer or 8 seconds.
    private static func candles(
        _ coin: String,
        at time: Date,
        client: HyperliquidClient,
        sleep: @escaping @Sendable (Int) async throws -> Void
    ) async -> Candles? {
        let milliseconds = Int64(time.timeIntervalSince1970 * 1_000)
        return await withTaskGroup(of: Candles?.self) { group in
            group.addTask {
                async let minutes = client.candles(HyperliquidAPI.hourCandlesBody(coin: coin, now: milliseconds))
                async let fives = client.candles(HyperliquidAPI.dayCandlesBody(coin: coin, now: milliseconds))
                guard let hour = try? await minutes, let day = try? await fives, !hour.isEmpty, !day.isEmpty else {
                    return nil
                }
                return Candles(
                    status: .ready, hour: PriceTrail.closes(hour, now: time), day: PriceTrail.closes(day, now: time),
                    high24h: LiveMarkets.high24h(day))
            }
            group.addTask {
                try? await sleep(chartSeconds * 1_000)
                return nil
            }
            defer { group.cancelAll() }
            guard let first = await group.next() else { return nil }
            return first
        }
    }
}

/// A market's chart on live prices.
public struct MarketChart: Hashable, Sendable {
    public enum Status: Hashable, Sendable {
        case loading
        case ready
        case failed
    }

    public let status: Status
    public let history: PriceHistory?
    public let high24h: Decimal?

    public init(status: Status, history: PriceHistory? = nil, high24h: Decimal? = nil) {
        self.status = status
        self.history = history
        self.high24h = high24h
    }
}
