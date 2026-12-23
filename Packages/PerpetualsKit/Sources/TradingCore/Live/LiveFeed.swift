import Foundation

/// Live prices as the screens read them. The venue can send many prices a second and the screens draw at most twice a
/// second, so the feed gathers what arrives and hands over one view at a time. A visit that opened on live prices never
/// moves to example ones by itself.
@MainActor
public final class LiveFeed {
    /// How long a visit waits for live prices before it says they did not answer.
    nonisolated public static let startSeconds = 6.0
    /// At most two draws a second.
    nonisolated public static let drawSeconds = 0.5
    /// A chart request that has not answered in this long has failed.
    nonisolated public static let chartSeconds = 8.0

    /// The last reading of every market.
    public struct View: Sendable {
        /// In the catalogue's order.
        public var markets: [LiveMarket] = []
        /// The markets as of the last snapshot, once a minute: what lists are ordered by, so rows do not jump.
        public var ranking: [LiveMarket] = []
        public var lastUpdate: [String: Date] = [:]
        public var stale: Set<String> = []
        public var charts: [String: ChartSeries] = [:]

        public init() {}

        init(
            markets: [LiveMarket],
            ranking: [LiveMarket],
            lastUpdate: [String: Date],
            stale: Set<String>,
            charts: [String: ChartSeries]
        ) {
            self.markets = markets
            self.ranking = ranking
            self.lastUpdate = lastUpdate
            self.stale = stale
            self.charts = charts
        }
    }

    /// What the account does with the feed once the visit has started.
    public struct Visit {
        public let positions: () -> [Position]
        /// When the position with an id opened.
        public let openedAt: (String) -> Date?
        /// A position reached its liquidation price while prices were delayed: its price and when.
        public let liquidated: (String, Decimal, Date) -> Void
        public let draw: (View) -> Void

        public init(
            positions: @escaping () -> [Position],
            openedAt: @escaping (String) -> Date? = { _ in nil },
            liquidated: @escaping (String, Decimal, Date) -> Void,
            draw: @escaping (View) -> Void
        ) {
            self.positions = positions
            self.openedAt = openedAt
            self.liquidated = liquidated
            self.draw = draw
        }
    }

    private struct Chart {
        var candles: ChartCandles?
        var failed = false
        /// Prices were delayed since: asked again the next time the chart is opened, or at once if it is.
        var outdated = false
    }

    private let data: LiveMarketData
    private let link: AccountLink
    private let now: () -> Date
    private var visit: Visit?
    private var starting: CheckedContinuation<Bool, Never>?
    private var tasks: [Task<Void, Never>] = []
    private var drawing: Task<Void, Never>?
    private var drawnAt: Date?

    private var markets: [String: LiveMarket] = [:]
    private var ranking: [LiveMarket] = []
    private var lastUpdate: [String: Date] = [:]
    private var stale: Set<String> = []
    private var trails: [String: PriceTrail] = [:]
    private var charts: [String: Chart] = [:]
    private var requests: [String: Task<Void, Never>] = [:]
    private var openChart: String?

    public convenience init() {
        self.init(client: HyperliquidClient(http: URLSessionVenueHTTP(), sockets: URLSessionVenueSockets()))
    }

    init(client: HyperliquidClient, now: @escaping @Sendable () -> Date = { Date() }) {
        let link = AccountLink()
        self.link = link
        self.now = now
        data = LiveMarketData(
            client: client,
            now: { Int64(now().timeIntervalSince1970 * 1_000) },
            openPositions: { symbol in await link.positions(in: symbol) },
            openedAt: { id in await link.opening(of: id) }
        )
    }

    // MARK: Starting

    /// Asks for live prices once. True when the snapshot and a price from the socket have both arrived, so a network
    /// that lets one through and blocks the other never opens an app that would freeze. Any error, a missing example
    /// market or `seconds` without both is a failure, and the feed stops.
    public func start(within seconds: Double = startSeconds) async -> Bool {
        let events = data.events()
        let started = await withCheckedContinuation { continuation in
            starting = continuation
            tasks.append(
                Task { [weak self] in
                    for await event in events { await self?.receive(event) }
                    self?.settle(false)
                })
            tasks.append(
                Task { [weak self] in
                    try? await Task.sleep(for: .seconds(seconds))
                    self?.settle(false)
                })
        }
        if !started { stop() }
        return started
    }

    private func settle(_ started: Bool) {
        starting?.resume(returning: started)
        starting = nil
    }

    /// Whether the first prices are in, or will not come.
    private func checkStart(after event: MarketDataEvent) async {
        guard starting != nil else { return }
        switch event {
        case .disconnected, .venueError: settle(false)
        default:
            // The snapshot alone does not show that prices will go on arriving.
            if await data.isDelivering { settle(opening() != nil) }
        }
    }

    /// The account placed around the prices of now.
    public func opening() -> DemoAccount? {
        DemoAccount.opening(on: { markets[$0] }, doge: .calm)
    }

    /// The visit starts: the first view, with the prices the account was placed around.
    public func show(_ visit: Visit) {
        self.visit = visit
        link.read = visit.positions
        link.openedAt = visit.openedAt
        draw()
    }

    public func stop() {
        settle(false)
        for task in tasks + requests.values + [drawing].compactMap({ $0 }) { task.cancel() }
        tasks = []
        requests = [:]
        drawing = nil
        visit = nil
        let data = data
        Task { await data.stop() }
    }

    // MARK: Prices

    private func receive(_ event: MarketDataEvent) async {
        switch event {
        case .markets(let current):
            let listed = Set(current.map(\.id))
            for market in current { markets[market.id] = market }
            // A market the venue no longer lists keeps its last reading, and nothing is written on it.
            stale.formUnion(markets.keys.filter { !listed.contains($0) })
            ranking = current
        case .price(let market, let time):
            let point = PricePoint(at: time, price: market.markPrice)
            markets[market.id] = market
            lastUpdate[market.id] = point.time
            stale.remove(market.id)
            trails[market.id, default: PriceTrail()].append(point, drawnAt: visit == nil ? nil : drawnAt)
        case .stale(let symbol, _):
            stale.insert(symbol)
        case .restored(let symbol, _):
            charts[symbol]?.outdated = true
            if openChart == symbol { load(symbol) }
        case .gapChecked(let id, _, let outcome):
            // Before the fresh price: the position is gone when the screens draw it.
            if case .liquidated(let price, let time, _) = outcome {
                visit?.liquidated(id, price, Date(timeIntervalSince1970: Double(time) / 1_000))
            }
        case .disconnected, .refreshFailed, .venueError:
            break
        }
        await checkStart(after: event)
        drawSoon()
    }

    /// Now if the last draw is old enough, otherwise when it will be.
    private func drawSoon() {
        guard visit != nil, drawing == nil else { return }
        let wait = drawnAt.map { Self.drawSeconds - now().timeIntervalSince($0) } ?? 0
        guard wait > 0 else { return draw() }
        drawing = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled else { return }
            self?.draw()
        }
    }

    private func draw() {
        drawing?.cancel()
        drawing = nil
        drawnAt = now()
        visit?.draw(
            View(
                markets: LiveMarkets.catalogue.compactMap { markets[$0.symbol] },
                ranking: ranking, lastUpdate: lastUpdate, stale: stale,
                charts: Dictionary(uniqueKeysWithValues: charts.keys.map { ($0, series($0)) })
            ))
    }

    // MARK: Charts

    /// The chart on screen, or none. Its candles are kept for the visit and asked for again only after a gap or a
    /// failure.
    public func open(chart symbol: String?) {
        openChart = symbol
        guard let symbol else { return }
        let known = charts[symbol]
        if known == nil || known?.failed == true || known?.outdated == true { load(symbol) }
    }

    private func series(_ symbol: String) -> ChartSeries {
        guard let chart = charts[symbol] else { return ChartSeries(status: .loading) }
        guard let candles = chart.candles else { return ChartSeries(status: chart.failed ? .failed : .loading) }
        let history = PriceHistory(candles: candles, visit: trails[symbol]?.points ?? [])
        return ChartSeries(
            status: .ready(history), high24h: candles.high24h(with: trails[symbol]?.points ?? [], now: now()))
    }

    private func load(_ symbol: String) {
        guard requests[symbol] == nil else { return }
        // After a gap the points it already has stay on screen until the new ones arrive.
        charts[symbol] = Chart(candles: charts[symbol]?.candles, outdated: true)
        let data = data
        requests[symbol] = Task { [weak self] in
            let candles = await Self.first(within: Self.chartSeconds) { try? await data.chart(symbol) }
            guard !Task.isCancelled else { return }
            self?.loaded(symbol, candles)
        }
        drawSoon()
    }

    private func loaded(_ symbol: String, _ answer: ChartCandles?) {
        requests[symbol] = nil
        if let answer, !answer.hour.isEmpty, !answer.day.isEmpty {
            charts[symbol] = Chart(candles: answer)
        } else {
            let before = charts[symbol]?.candles
            charts[symbol] = Chart(candles: before, failed: before == nil, outdated: before != nil)
        }
        drawSoon()
    }

    /// The answer, or nil once `seconds` have gone by without one.
    nonisolated private static func first<Answer: Sendable>(
        within seconds: Double, _ ask: @escaping @Sendable () async -> Answer?
    ) async -> Answer? {
        await withTaskGroup(of: Answer?.self) { group in
            group.addTask { await ask() }
            group.addTask {
                try? await Task.sleep(for: .seconds(seconds))
                return nil
            }
            for await answer in group {
                group.cancelAll()
                return answer
            }
            return nil
        }
    }
}

/// The open positions, for the gap check that runs beside the screens.
@MainActor
private final class AccountLink {
    var read: () -> [Position] = { [] }
    var openedAt: (String) -> Date? = { _ in nil }

    func opening(of id: String) -> Int64? {
        openedAt(id).map { Int64($0.timeIntervalSince1970 * 1_000) }
    }

    func positions(in symbol: String) -> [Position] {
        read().filter { $0.marketSymbol == symbol }
    }
}
