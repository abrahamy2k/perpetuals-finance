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

    private(set) var feed: FeedMode
    /// When the marks last arrived, for "Last updated 6 min ago."
    private(set) var lastUpdate: Date

    private let session: DemoMarketData
    private let holdsPrices: Bool

    init(
        scenario: HomeOverview.Scenario?,
        holdsPrices: Bool? = nil,
        feed: FeedMode = .live,
        marks: [String: Decimal] = [:]
    ) {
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
        refresh()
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
        case .positionOpened(let preview), .openedAfterDelay(let preview): return account.open(preview).id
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
        bannerSerial += 1
        self.banner = banner
        bannerTask?.cancel()
        bannerTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            self?.banner = nil
        }
    }

    func dismissBanner() {
        bannerTask?.cancel()
        banner = nil
    }

    func addFunds(_ amount: Decimal) {
        account.addFunds(amount)
        refresh()
        show(.fundsAdded(amount: amount))
    }

    /// Whether a market and side already has an open position (the second position notice).
    /// The count aware notice for a ticket (v2.4): one open reads "a second position", two or more
    /// "You already have 2 SOL longs. This opens another position."; nothing when none is open.
    func secondPositionNotice(_ market: Market, _ direction: Direction) -> String? {
        let open = account.openCount(symbol: market.symbol, direction: direction)
        return open == 0 ? nil : TicketCopy.secondPosition(base: market.baseAsset, direction: direction, count: open)
    }

    func hasPosition(symbol: String, direction: Direction) -> Bool {
        account.openCount(symbol: symbol, direction: direction) > 0
    }

    /// Positions that share a market and side with another, which their rows tell apart by entry and time.
    func sharesMarket(_ position: Position) -> Bool {
        account.positions.filter { $0.marketSymbol == position.marketSymbol && $0.direction == position.direction }
            .count > 1
    }

    func apply(_ quote: SendQuote) {
        account.apply(quote)
        refresh()
    }

    func cancel(orderID: String) {
        let margin = account.orders.first { $0.id == orderID }?.margin ?? 0
        account.cancel(orderID: orderID)
        refresh()
        show(.orderCancelled(amount: margin))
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
                .closedPart(share: estimate.share, returned: (position.margin * estimate.share + estimate.netPnL).cents)
            )
        }
        return estimate
    }

    func addMargin(positionID: String, amount: Decimal) {
        account.addMargin(positionID: positionID, amount: amount)
        refresh()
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
            switch event {
            case .markets(let current):
                markets = current
            case .price(let market, _):
                guard let index = markets.firstIndex(where: { $0.id == market.id }) else { continue }
                markets[index] = market
            default:
                continue
            }
            lastUpdate = Date()
            refresh()
        }
    }

    private func refresh() {
        // Triggers and fills run on live marks only: a Stale reading never closes a position.
        if !isStale {
            account.process(
                marks: Dictionary(markets.map { ($0.listing.symbol, $0.markPrice) }, uniquingKeysWith: { a, _ in a }))
        }
        overview = HomeOverview(
            account: account.account, positions: account.positions, markets: markets, rules: DemoData.rules,
            reserved: account.reserved
        )
    }
}
