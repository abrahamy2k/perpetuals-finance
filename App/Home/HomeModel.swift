import Foundation
import Observation
import TradingCore

/// The scripted feed's mode: live, Stale (no marks for over 10 s), or never connected.
enum FeedMode: String {
    case live
    case stale
    case error
}

/// The visit's state: one simulated account on the prices of one source, the venue's or scripted ones, never both. A
/// scripted scenario holds prices still so the state stays exactly as designed; otherwise every new mark recomputes
/// equity, risk and movers.
@MainActor
@Observable
final class HomeModel {
    private(set) var overview: HomeOverview
    private(set) var account: DemoAccount
    /// Observed, so a ticket, its Review and the positions follow every price.
    private(set) var markets: [LiveMarket]
    /// On live prices, the last view of them: each market's freshness, the charts and the order of the lists.
    private(set) var liveView = LiveFeed.View()
    /// Each market's chart on scripted prices: the day before the visit, then every mark since.
    private(set) var priceHistory: [String: PriceHistory] = [:]

    private(set) var feed: FeedMode
    /// When the marks last arrived, for "Last updated 6 min ago.": of any market.
    private(set) var lastUpdate: Date

    /// The person has hidden their money: one choice for Home and Wallet, kept for the visit.
    var isBalanceHidden = false
    /// What the visit remembers of the person's trades.
    var memory = TradeMemory()

    private let session: DemoMarketData?
    let live: LiveFeed?
    private let holdsPrices: Bool

    /// A visit on live prices that have already started: the account is placed around the prices of now.
    init(live: LiveFeed, account: DemoAccount) {
        self.live = live
        session = nil
        self.account = account
        markets = []
        feed = .live
        lastUpdate = Date()
        holdsPrices = false
        overview = HomeOverview(account: account.account, positions: account.positions, markets: [])
        live.show(
            LiveFeed.Visit(
                positions: { [weak self] in self?.account.positions ?? [] },
                openedAt: { [weak self] in self?.account.openedAt[$0] },
                liquidated: { [weak self] id, price, at in self?.liquidate(id, price: price, at: at) },
                draw: { [weak self] in self?.draw($0) }
            ))
    }

    /// A visit on the example prices: the venue's saved answer, moved by a script.
    init?(example saved: [LiveMarket]) {
        let account = DemoAccount.opening(on: { id in saved.first { $0.id == id } }, doge: .calm)
        guard let account else { return nil }
        live = nil
        session = DemoMarketData(seed: DemoData.seed, opening: saved, stepSeconds: 3)
        self.account = account
        markets = saved
        feed = .live
        lastUpdate = Date()
        holdsPrices = false
        overview = HomeOverview(account: account.account, positions: account.positions, markets: saved)
        for market in saved { startHistory(market, from: market.market) }
    }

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
        live = nil
        self.feed = feed
        // A Stale feed opens as the case's scenario does: the last marks arrived 6 minutes ago.
        lastUpdate = feed == .stale ? Date().addingTimeInterval(-360) : Date()
        self.holdsPrices = holdsPrices ?? true
        // One walk step every 3 s, so a normal review does not open on a moved price. The walk itself is shared.
        // Seed 7, shared with the web demo (flows.md §7).
        session = DemoMarketData(seed: DemoData.seed, markets: markets.map(\.market), stepSeconds: 3)
        overview = HomeOverview(
            account: account.account, positions: account.positions, markets: markets
        )
        for market in markets { startHistory(market, from: DemoData.market(market.id) ?? market.market) }
        refresh()
        openingAfterAway = false
    }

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

    /// What the account tells, on the screen a write returns to or over an open sheet (flows.md §6).
    private(set) var notices = NoticeQueue()
    /// Heights of pinned bottom bars on screens without the dock (the ticket's Review bar, P2's Add margin and
    /// Close, Market detail's Long and Short), by screen, so a confirmation floats 8 pt above them (v2.4).
    var bannerClearances: [String: CGFloat] = [:]

    func show(_ banner: ConfirmationBanner) {
        notices.add(banner.text, banner.isOutcome ? .outcome : .confirmation)
    }

    func dismissNotice(_ id: Int) {
        notices.remove(id)
    }

    // MARK: Away events (flows.md §5 L, v2.5)

    /// Positions the system closed, for Home's slot until View or 24 h.
    private(set) var awayEvents: [AwayEvent] = []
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

    /// View on Home's line, or the event banner tapped: the event is seen.
    func markSeen(_ id: String? = nil) {
        if let id { awayEvents.removeAll { $0.id == id } } else { awayEvents.removeAll() }
        notices.removeAll(positionID: id)
    }

    private func announceAway(_ ended: [String], at: Date = Date()) {
        for id in ended {
            guard let summary = account.closed[id], let event = AwayEvent(positionID: id, summary: summary, at: at)
            else { continue }
            if openingAfterAway {
                whileAway.append(event)
                continue
            }
            // Its own screen, or the result that opened it, already tells how it ended.
            if visiblePositionID == id { continue }
            awayEvents.append(event)
            if !isOnHome {
                notices.add(event.bannerText, event.kind == .liquidated ? .liquidated : .event, positionID: id)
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
        guard let resolution = account.resolvePending(id, outcome: outcome, rules: rules(writing: id)) else { return }
        resolutions[id] = resolution
        refresh()
        if !watching.contains(id) { report(resolution) }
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
    /// And Add funds (`-add-funds-fails`, `-add-funds-unknown`).
    var addFundsAnswer = OrderAnswer.filled
    /// Money that is still being checked is followed in Wallet: whatever is open closes.
    private(set) var walletRequests = 0
    func showWallet() { walletRequests += 1 }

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
        let estimate = account.close(
            positionID: positionID, share: share, markPrice: mark, rules: rules(position.marketSymbol))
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
                        direction: snapshot.position.direction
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
        guard let session, !holdsPrices, feed == .live else { return }
        for await event in session.events() {
            // Stale: the last marks stay, and so do the charts.
            if feed != .live { continue }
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
    private func startHistory(_ market: LiveMarket, from opening: Market) {
        let symbol = market.listing.symbol
        var history = PriceHistory(market: opening, endingAt: lastUpdate)
        if market.markPrice != opening.price { history.append(mark: market.markPrice, at: lastUpdate) }
        priceHistory[symbol] = history
    }

    /// One view of the live prices, at most twice a second.
    private func draw(_ view: LiveFeed.View) {
        markets = view.markets
        liveView = view
        lastUpdate = view.lastUpdate.values.max() ?? lastUpdate
        refresh()
    }

    /// Prices came back and show that a position reached its liquidation price while they were delayed.
    private func liquidate(_ id: String, price: Decimal, at: Date) {
        guard account.liquidate(positionID: id, price: price, whileDelayedAt: at) else { return }
        announceAway([id], at: at)
        refresh()
    }

    private func addMark(of market: LiveMarket) {
        priceHistory[market.listing.symbol]?.append(mark: market.markPrice, at: Date())
    }

    private func refresh() {
        // Triggers and fills run on live marks only: a Stale reading never closes a position.
        if feed == .live {
            let fresh = markets.filter { !liveView.stale.contains($0.id) }
            let events = account.process(
                marks: Dictionary(fresh.map { ($0.id, $0.markPrice) }, uniquingKeysWith: { a, _ in a }),
                rulesFor: { rules($0) })
            for limit in events.limits {
                notices.add(limit.text, limit.positionID == nil ? .cancelled : .event, positionID: limit.positionID)
            }
            announceAway(events.triggered)
        }
        // Equity keeps what is reserved for orders and held while checking (flows.md §7).
        overview = HomeOverview(
            account: account.account, positions: account.positions, markets: markets, ranking: ranking,
            reserved: account.reserved + account.held, paidRewards: account.paidRewards
        )
    }
}
