import Foundation
import Observation
import TradingCore

/// The session's state, fed by the demo market session and the demo account. A scripted scenario
/// holds prices still so the state stays exactly as designed; otherwise every new mark recomputes
/// equity, risk and movers.
/// The feed's mode for the demo: live, Stale (no marks for over 10 s), or never connected.
enum FeedMode: String {
    case live
    case stale
    case error
}

@MainActor
@Observable
final class HomeModel {
    private(set) var overview: HomeOverview
    private(set) var account: DemoAccount
    /// Observed, so a ticket, its Review and the positions follow the demo tick.
    private(set) var markets: [LiveMarket]
    /// Each market's chart, by symbol: the day before the visit, then every mark since.
    private(set) var priceHistory: [String: PriceHistory] = [:]

    private(set) var feed: FeedMode
    /// When the marks last arrived, for "Last updated 6 min ago."
    private(set) var lastUpdate: Date

    private let session: DemoMarketData
    private let holdsPrices: Bool

    init(
        scenario: HomeOverview.Scenario?,
        holdsPrices: Bool? = nil,
        feed: FeedMode = .live,
        marks: [String: Decimal] = [:],
        whileAway: Bool = false
    ) {
        openingAfterAway = whileAway
        let scenario = scenario ?? .standard
        let markets = HomeOverview.demoMarkets(scenario).map { market in
            guard let mark = marks[market.listing.baseAsset] else { return market }
            var moved = market.market
            let previousDay = moved.price / (1 + moved.change24h)
            moved.price = mark
            moved.change24h = LiveMarkets.change24h(mark: mark, previousDay: previousDay) ?? 0
            return LiveMarket(demo: moved)
        }
        let account = DemoAccount(
            available: HomeOverview.demoAccount(scenario).available,
            positions: HomeOverview.demoPositions(scenario),
            history: scenario == .zeroBalance ? [] : DemoData.history
        )
        self.markets = markets
        self.account = account
        self.feed = feed
        // A Stale feed opens as the case's scenario does: the last marks arrived 6 minutes ago.
        lastUpdate = feed == .stale ? Date().addingTimeInterval(-360) : Date()
        self.holdsPrices = holdsPrices ?? true
        // One walk step every 3 s, so a normal review does not open on a moved price. The walk itself is shared.
        // Seed 7, shared with the web demo (flows.md §7).
        session = DemoMarketData(seed: DemoData.seed, markets: markets.map(\.market), stepSeconds: 3)
        overview = HomeOverview(
            account: account.account, positions: account.positions, markets: markets, rules: DemoData.rules
        )
        for market in markets { startHistory(market) }
        refresh()
        openingAfterAway = false
    }

    /// Writes and fills stop while prices are not live.
    var isStale: Bool { feed != .live }

    /// Prices stop arriving: the last reading stays and writes stop.
    func goStale() {
        feed = .stale
        refresh()
    }

    /// One scripted mark, as the §7 fixtures do.
    func move(_ ticker: String, to price: Decimal) {
        guard let index = markets.firstIndex(where: { $0.listing.baseAsset == ticker }) else { return }
        var market = markets[index].market
        let previousDay = market.price / (1 + market.change24h)
        market.price = price
        market.change24h = LiveMarkets.change24h(mark: price, previousDay: previousDay) ?? 0
        markets[index] = LiveMarket(demo: market)
        lastUpdate = Date()
        priceHistory[market.symbol]?.append(mark: price, at: lastUpdate)
        refresh()
    }

    /// The feed never connected; Try again connects it.
    func retry() {
        feed = .live
        lastUpdate = Date()
        refresh()
    }

    var allMarkets: [LiveMarket] { markets }

    func market(_ ticker: String) -> LiveMarket? {
        markets.first { $0.listing.baseAsset == ticker }
    }

    func market(symbol: String) -> LiveMarket? {
        markets.first { $0.listing.symbol == symbol }
    }

    /// The leverage of the open position on a market, the ticket's remembered leverage.
    func lastLeverage(on symbol: String) -> Int? {
        account.positions.first { $0.marketSymbol == symbol }?.leverage
    }

    var history: [ActivityEntry] { account.history }

    /// Open positions at the latest marks, riskiest first.
    var snapshots: [PositionSnapshot] {
        account.positions.compactMap { position in
            market(symbol: position.marketSymbol).map {
                position.snapshot(markPrice: $0.markPrice, rules: DemoData.rules)
            }
        }
        .sortedByRisk()
    }

    func snapshot(_ positionID: String) -> PositionSnapshot? {
        snapshots.first { $0.position.id == positionID }
    }

    /// Applies an order outcome. Returns the new position's or order's identifier.
    @discardableResult
    func apply(_ outcome: OrderOutcome) -> String {
        defer { refresh() }
        switch outcome {
        case .openedAfterDelay(let preview):
            // Resolved by the account while Review was open: it already opened; never a second order.
            if let resolved = resolutions.values.first(where: {
                $0.outcome == .filled && $0.write.kind == .open(preview)
            }),
                let id = resolved.resultID
            {
                return id
            }
            return account.open(preview).id
        case .positionOpened(let preview): return account.open(preview).id
        case .limitOrderPlaced(let preview): return account.place(preview).id
        }
    }

    /// The confirmation banner shown on the screen a write returns to (flows.md §6). Leaves after 4 s.
    private(set) var banner: ConfirmationBanner?
    /// Heights of pinned bottom bars on screens without the dock (the ticket's Review bar, P2's Add margin and
    /// Close, Market detail's Long and Short), by screen, so a confirmation floats 8 pt above them (v2.4).
    var bannerClearances: [String: CGFloat] = [:]
    @ObservationIgnored private var bannerTask: Task<Void, Never>?

    /// Counts confirmations, so each one, even a repeat of the same text, gets its own banner identity.
    private(set) var bannerSerial = 0

    func show(_ banner: ConfirmationBanner) {
        // An event banner is held until seen; a confirmation waits, then shows (flows.md §5 L).
        guard eventBanner == nil else {
            queuedBanner = banner
            return
        }
        bannerSerial += 1
        self.banner = banner
        bannerTask?.cancel()
        bannerTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(banner.holdSeconds))
            guard !Task.isCancelled else { return }
            self?.banner = nil
        }
    }

    // MARK: Away events (flows.md §5 L, v2.5)

    /// Positions the system closed, for Home's slot until View or 24 h.
    private(set) var awayEvents: [AwayEvent] = []
    /// The bottom event banner, held until tapped or dismissed.
    private(set) var eventBanner: AwayEvent?
    @ObservationIgnored private var queuedBanner: ConfirmationBanner?
    /// Set only while the first marks after a closed app are applied (`-while-away`): what ended meanwhile goes to
    /// the While you were away card instead of a banner (flows.md §5 L).
    @ObservationIgnored private var openingAfterAway = false
    /// The ended sentences of the While you were away card, until dismissed.
    private(set) var whileAway: [AwayEvent] = []

    func dismissWhileAway() {
        whileAway = []
    }
    /// Home's own slot tells the event there, so no banner on Home; nor on the position's own P2.
    var isOnHome = true
    var visiblePositionID: String?

    /// Home's one slot: Danger, then an unseen away event, then Caution.
    var homeSlot: HomeSlot? {
        HomeSlot.choose(line: overview.safetyLine, unseen: awayEvents.filter { $0.isUnseen(now: Date()) })
    }

    func dismissEvent() {
        eventBanner = nil
        if let queued = queuedBanner {
            queuedBanner = nil
            show(queued)
        }
    }

    /// View on Home's line, or the event banner tapped: the event is seen.
    func markSeen(_ id: String? = nil) {
        if let id { awayEvents.removeAll { $0.id == id } } else { awayEvents.removeAll() }
        if eventBanner?.id == id || id == nil { dismissEvent() }
    }

    private func announceAway(_ events: DemoAccount.Events) {
        for id in events.triggered {
            guard let summary = account.closed[id], let event = AwayEvent(positionID: id, summary: summary, at: Date())
            else { continue }
            if openingAfterAway {
                whileAway.append(event)
                continue
            }
            awayEvents.append(event)
            if !isOnHome && visiblePositionID != id {
                banner = nil
                eventBanner = event
            }
        }
    }

    // MARK: Pending writes (flows.md §6, v2.5)

    /// How the demo resolves an unknown write: `-resolve filled|rejected|notSent|stuck`, `-resolve-after N`.
    var resolveOutcome: PendingOutcome? = .filled
    var resolveAfter = 12
    /// Resolutions by client order ID, so an open sheet shows its own outcome instead of a banner.
    private(set) var resolutions: [String: PendingResolution] = [:]
    /// Writes whose sheet is still open: Review or the sheet shows the outcome, and no banner is added.
    var watching: Set<String> = []

    /// A write reached Unknown: the account holds it, and it resolves by its ID whatever screen is showing.
    @discardableResult
    func beginPending(_ kind: PendingWrite.Kind) -> String {
        let write = account.beginPending(kind)
        refresh()
        let id = write.id
        Task { [weak self] in
            guard let self else { return }
            if let outcome = resolveOutcome {
                try? await Task.sleep(for: .seconds(resolveAfter))
                resolve(id, outcome)
            } else {
                // Stuck: the lookups get no answer, so the item reads Still checking and the hold stays.
                try? await Task.sleep(for: .seconds(20))
                account.markStillChecking(id)
                refresh()
            }
        }
        return id
    }

    func resolve(_ id: String, _ outcome: PendingOutcome) {
        guard let resolution = account.resolvePending(id, outcome: outcome) else { return }
        resolutions[id] = resolution
        refresh()
        if !watching.contains(id) { report(resolution) }
    }

    /// The one banner of a resolution. A close whose position had already ended has none.
    func report(_ resolution: PendingResolution) {
        guard let text = resolution.bannerText else { return }
        show(.pendingResolved(text, isConfirmation: resolution.isConfirmation))
    }

    func dismissBanner() {
        bannerTask?.cancel()
        banner = nil
    }

    /// False when the balance rose meanwhile and the amount would pass the cap: nothing is added.
    func addFunds(_ amount: Decimal) -> Bool {
        guard account.addFunds(amount) else { return false }
        refresh()
        show(.fundsAdded(amount: amount))
        return true
    }

    /// Ends a send against the balance now. An unknown one is held in the account and shows in Wallet as Pending.
    func settle(_ outcome: SendOutcome, _ quote: SendQuote) -> SendOutcome {
        let settled = account.settle(outcome, quote)
        refresh()
        if settled == .unknown { beginPending(.send(quote)) }
        return settled
    }

    /// How the simulated venue answers writes that close their sheet or dialog (`-order-answer`).
    var writeAnswer = OrderAnswer.filled

    func cancel(orderID: String) {
        guard let order = account.orders.first(where: { $0.id == orderID }) else { return }
        // No answer: the cancel is held by the account and reported by a banner when it clears (flows.md §6 v2.5).
        if writeAnswer == .unknown {
            beginPending(.cancel(order))
            return
        }
        account.cancel(orderID: orderID)
        refresh()
        show(.orderCancelled(amount: order.margin))
    }

    @discardableResult
    func close(positionID: String, share: Decimal) -> CloseEstimate? {
        guard let position = account.positions.first(where: { $0.id == positionID }),
            let mark = market(symbol: position.marketSymbol)?.markPrice
        else { return nil }
        let estimate = account.close(positionID: positionID, share: share, markPrice: mark)
        refresh()
        if let estimate, estimate.share < 1 {
            show(
                .closedPart(share: estimate.share, returned: estimate.cashBack)
            )
        }
        return estimate
    }

    /// Adds margin; nil when the account could not. The sheet shows its own result, so it asks for no banner.
    @discardableResult
    func addMargin(positionID: String, amount: Decimal, announce: Bool = true) -> PositionSnapshot? {
        guard account.addMargin(positionID: positionID, amount: amount) else { return nil }
        refresh()
        guard announce else { return snapshot(positionID) }
        if let snapshot = snapshot(positionID) {
            show(
                .marginAdded(
                    TicketCopy.marginAdded(
                        amount: amount, liquidation: snapshot.liquidationPrice,
                        direction: snapshot.position.direction, margin: snapshot.position.margin
                    )
                )
            )
        }
        return snapshot(positionID)
    }

    func setAutoClose(_ autoClose: AutoClose, positionID: String) {
        account.setAutoClose(autoClose, positionID: positionID)
        refresh()
        show(autoClose.isEmpty ? .autoCloseRemoved : .autoCloseSet)
    }

    /// Follows the session's prices until the view goes away.
    func follow() async {
        guard !holdsPrices, feed == .live else { return }
        for await event in session.events() {
            // Stale: the last marks stay, and so do the charts.
            if isStale { continue }
            switch event {
            case .markets(let current):
                markets = current
                for market in current { addMark(of: market) }
            case .price(let market, _):
                guard let index = markets.firstIndex(where: { $0.id == market.id }) else { continue }
                markets[index] = market
                addMark(of: market)
            default:
                continue
            }
            lastUpdate = Date()
            refresh()
        }
    }

    /// The day before the visit ends at the market's opening price. A fixture's mark comes after it.
    private func startHistory(_ market: LiveMarket) {
        let symbol = market.listing.symbol
        let opening = DemoData.market(symbol) ?? market.market
        var history = PriceHistory(market: opening, endingAt: lastUpdate)
        if market.markPrice != opening.price { history.append(mark: market.markPrice, at: lastUpdate) }
        priceHistory[symbol] = history
    }

    private func addMark(of market: LiveMarket) {
        priceHistory[market.listing.symbol]?.append(mark: market.markPrice, at: Date())
    }

    private func refresh() {
        // Triggers and fills run on live marks only: a Stale reading never closes a position.
        if !isStale {
            let events = account.process(
                marks: Dictionary(markets.map { ($0.listing.symbol, $0.markPrice) }, uniquingKeysWith: { a, _ in a }))
            announceAway(events)
        }
        // Equity keeps what is reserved for orders and held while checking (flows.md §7).
        overview = HomeOverview(
            account: account.account, positions: account.positions, markets: markets, rules: DemoData.rules,
            reserved: account.reserved + account.held, paidRewards: account.paidRewards
        )
    }
}
