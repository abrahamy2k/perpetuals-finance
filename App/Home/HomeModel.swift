import Foundation
import Observation
import TradingCore

/// The session's state: the account, valued on the prices of the visit. Every new price recomputes equity, risk and
/// movers, and fills or ends what it reaches.
@MainActor
@Observable
final class HomeModel {
    private(set) var overview: HomeOverview
    private(set) var account: DemoAccount
    let prices: PriceBoard

    /// Positions opens at its orders, once: a limit has just been placed.
    var showsOrders = false
    /// Hides what the person has, on Home and in Wallet, for the visit. Activity, Positions and the sheets stay in
    /// sight: there a person decides.
    var isBalanceHidden = false
    /// An opening on its way from its result to where the position lives.
    var landing: OpeningLanding?
    /// The last reading of the position the person closed in full just now, while its end is on screen.
    var ending: PositionSnapshot?

    init(prices: PriceBoard, whileAway: Bool = false) {
        openingAfterAway = whileAway
        self.prices = prices
        let account = Self.startingAccount(on: prices)
        self.account = account
        overview = HomeOverview(account: account.account, positions: account.positions, markets: prices.markets)
        prices.changed = { [weak self] in self?.refresh() }
        if case .live(let feed) = prices.source {
            feed.openPositions = { [weak self] in self?.account.positions ?? [] }
            feed.onLiquidation = { [weak self] id, price, at in self?.liquidateLate(id, price: price, at: at) }
        }
        refresh()
        openingAfterAway = false
    }

    /// The table's account is the one its tests know, figure by figure. On real prices the examples are placed around
    /// them, now.
    private static func startingAccount(on prices: PriceBoard) -> DemoAccount {
        guard case .table(let scenario) = prices.source else {
            return DemoAccount.examples(on: prices.markets)
                ?? DemoAccount(available: DemoData.account.available, positions: [], history: [])
        }
        return DemoAccount(
            available: HomeOverview.demoAccount(scenario).available,
            positions: HomeOverview.demoPositions(scenario),
            history: scenario == .zeroBalance ? [] : DemoData.history)
    }

    var history: [ActivityEntry] { account.history }

    /// Open positions at the latest marks, riskiest first.
    var snapshots: [PositionSnapshot] {
        account.positions.compactMap { position in
            prices.market(position.marketSymbol).map {
                position.snapshot(markPrice: $0.markPrice, rules: $0.rules)
            }
        }
        .sortedByRisk()
    }

    func snapshot(_ positionID: String) -> PositionSnapshot? {
        snapshots.first { $0.position.id == positionID }
    }

    /// Takes an order in the same turn as its answer. Returns the new position's or order's identifier.
    @discardableResult
    func take(_ outcome: OrderOutcome, found: String?) -> String {
        defer { refresh() }
        return account.take(outcome, found: found)
    }

    /// The confirmation banner shown on the screen a write returns to. Leaves after 4 s.
    private(set) var banner: ConfirmationBanner?
    /// Heights of pinned bottom bars on screens without the dock (the ticket's Review bar, a position's Add margin and
    /// Close, Market detail's Long and Short), by screen, so a confirmation floats 8 pt above them.
    var bannerClearances: [String: CGFloat] = [:]
    @ObservationIgnored private var bannerTask: Task<Void, Never>?

    /// Counts confirmations, so each one, even a repeat of the same text, gets its own banner identity.
    private(set) var bannerSerial = 0

    func show(_ banner: ConfirmationBanner) {
        // An event banner is held until seen; a confirmation waits, then shows.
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

    // MARK: Away events

    /// Positions the system closed, for Home's slot until View or 24 h.
    private(set) var awayEvents: [AwayEvent] = []
    /// What the bottom event banner has to tell, one at a time, each held until tapped or dismissed.
    private var events = EventQueue()
    var eventBanner: AccountEvent? { events.current }
    @ObservationIgnored private var queuedBanner: ConfirmationBanner?
    /// Set only while the first marks after a closed app are applied (`-while-away`): what ended meanwhile goes to
    /// the While you were away card instead of a banner.
    @ObservationIgnored private var openingAfterAway = false
    /// The ended sentences of the While you were away card, until dismissed.
    private(set) var whileAway: [AwayEvent] = []

    func dismissWhileAway() {
        whileAway = []
    }
    /// Home's own slot tells the event there, so no banner on Home; nor on the position's own screen.
    var isOnHome = true
    var visiblePositionID: String?
    /// The position whose opening is on screen as a result: if it ends there, that screen says so.
    var resultID: String?

    /// Home's one slot: Danger, then an unseen away event, then Caution.
    var homeSlot: HomeSlot? {
        HomeSlot.choose(line: overview.safetyLine, unseen: awayEvents.filter { $0.isUnseen(now: Date()) })
    }

    /// A sheet or a result covers the screen, and with it Home's own line: an event is told over it.
    private var isCovered = false

    func cover(_ isCovered: Bool) {
        let wasCovered = self.isCovered
        self.isCovered = isCovered
        // Uncovered on Home, its line tells what ended.
        guard wasCovered, !isCovered, isOnHome else { return }
        events.removeAway(nil)
        showQueuedBanner()
    }

    /// Put away, not read: Home's line keeps it until View.
    func dismissEvent(_ event: AccountEvent) {
        events.dismiss(event.id)
        showQueuedBanner()
    }

    private func showQueuedBanner() {
        if eventBanner == nil, let queued = queuedBanner {
            queuedBanner = nil
            show(queued)
        }
    }

    /// View on Home's line, or the event banner tapped: the event is seen.
    func markSeen(_ id: String? = nil) {
        if let id { awayEvents.removeAll { $0.id == id } } else { awayEvents.removeAll() }
        events.removeAway(id)
        showQueuedBanner()
    }

    private func announceAway(_ ended: [String], at time: Date = Date()) {
        for id in ended {
            guard let summary = account.closed[id], let event = AwayEvent(positionID: id, summary: summary, at: time)
            else { continue }
            if openingAfterAway {
                whileAway.append(event)
                continue
            }
            if id == resultID { continue }
            awayEvents.append(event)
            if !isOnHome || isCovered, visiblePositionID != id {
                tell(.away(event))
            }
        }
    }

    private func tell(_ event: AccountEvent) {
        // A confirmation that was showing comes back when the events have been seen.
        if let showing = banner, queuedBanner == nil { queuedBanner = showing }
        dismissBanner()
        events.add(event)
    }

    // MARK: Pending writes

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

    /// Finishes a write whose sheet was taken away while it was being sent. From the tap it belongs to the account: it
    /// is held, it ends as it would have, and its banner says how.
    func finish(_ kind: PendingWrite.Kind, answer: OrderAnswer) {
        guard let outcome = answer.outcome else {
            beginPending(kind)
            return
        }
        let id = account.beginPending(kind).id
        refresh()
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(1_200))
            self?.resolveAtPriceOfNow(id, kind, outcome)
        }
    }

    /// The order opens by the same rules as in Review, at the price of its answer.
    private func resolveAtPriceOfNow(_ id: String, _ kind: PendingWrite.Kind, _ outcome: PendingOutcome) {
        guard case .open(let sent) = kind, outcome == .filled, let market = prices.market(sent.marketSymbol)
        else {
            resolve(id, outcome)
            return
        }
        let decision = OrderReview.decide(
            sent, marketPrice: market.markPrice, available: account.available + PendingWrite.held(kind),
            ticker: market.listing.baseAsset, rules: market.rules)
        switch decision {
        case .success(let opened): resolve(id, .filled, opened: opened)
        case .failure: resolve(id, .rejected)
        }
    }

    func resolve(_ id: String, _ outcome: PendingOutcome, opened: OrderPreview? = nil) {
        guard
            let resolution = account.resolvePending(
                id, outcome: outcome, opened: opened, rules: { prices.rules($0) })
        else { return }
        resolutions[id] = resolution
        refresh()
        if !watching.contains(id) { report(resolution) }
    }

    /// The sheet of a write has gone. An answer that came just before, and that nothing has shown, is reported here.
    func stopWatching(_ id: String) {
        guard watching.remove(id) != nil, let resolution = resolutions[id] else { return }
        report(resolution)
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
    /// The first Add funds fails, or gets no answer (`-add-funds-fails`, `-add-funds-unknown`).
    var addFundsFails = false
    var addFundsUnknown = false

    func cancel(orderID: String) {
        guard let order = account.orders.first(where: { $0.id == orderID }) else { return }
        // No answer: the cancel is held by the account and reported by a banner when it clears.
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
            let market = prices.market(position.marketSymbol)
        else { return nil }
        let last = snapshot(positionID)
        let estimate = account.close(
            positionID: positionID, share: share, markPrice: market.markPrice, rules: market.rules)
        if let estimate, estimate.share >= 1 { ending = last }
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

    /// Prices came back and show that a position was liquidated while they were delayed. Before the fresh price shows.
    func liquidateLate(_ positionID: String, price: Decimal, at time: Date) {
        guard account.liquidate(positionID: positionID, price: price, at: time) else { return }
        announceAway([positionID], at: time)
        refresh()
    }

    private func refresh() {
        // Triggers and fills run on live marks only: a Stale reading never closes a position.
        let marks = prices.markets.filter { !prices.isDelayed($0.id) }.map { ($0.id, $0.markPrice) }
        if !marks.isEmpty {
            let events = account.process(
                marks: Dictionary(marks, uniquingKeysWith: { first, _ in first }), rules: { prices.rules($0) })
            // A limit that reached its price is told on every screen, Home included.
            for event in events.limits { tell(.limit(event)) }
            announceAway(events.triggered)
        }
        // Equity keeps what is reserved for orders and held while checking.
        overview = HomeOverview(
            account: account.account, positions: account.positions, markets: prices.markets, ranking: prices.ranking,
            reserved: account.reserved + account.held, paidRewards: account.paidRewards
        )
    }
}
