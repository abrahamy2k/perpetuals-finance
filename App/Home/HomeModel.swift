import Observation
import TradingCore

/// Home's state, fed by the demo market session. A scripted scenario holds prices still so the
/// state stays exactly as designed; otherwise every new mark recomputes equity, risk and movers.
@MainActor
@Observable
final class HomeModel {
    private(set) var overview: HomeOverview

    private let session: DemoMarketData
    private let holdsPrices: Bool
    /// Observed, so a ticket and its Review follow the demo tick.
    private var markets: [LiveMarket]
    @ObservationIgnored private var account: Account
    @ObservationIgnored private var positions: [Position]
    /// Sends this session, newest first, for the activity lists.
    private(set) var activity: [ActivityEntry] = []

    init(scenario: HomeOverview.Scenario?) {
        let markets = HomeOverview.demoMarkets(scenario ?? .standard)
        let account = HomeOverview.demoAccount(scenario ?? .standard)
        let positions = HomeOverview.demoPositions(scenario ?? .standard)
        self.markets = markets
        self.account = account
        self.positions = positions
        holdsPrices = scenario != nil
        // One walk step every 3 s, so a normal review does not open on a moved price. The walk itself is shared.
        session = DemoMarketData(seed: 20_261_216, markets: markets.map(\.market), stepSeconds: 3)
        overview = HomeOverview(account: account, positions: positions, markets: markets, rules: DemoData.rules)
    }

    /// The markets at their latest prices, in the demo order.
    var allMarkets: [LiveMarket] { markets }

    func market(_ ticker: String) -> LiveMarket? {
        markets.first { $0.listing.baseAsset == ticker }
    }

    /// The leverage of the open position on a market, the ticket's remembered leverage.
    func lastLeverage(on symbol: String) -> Int? {
        positions.first { $0.marketSymbol == symbol }?.leverage
    }

    /// The demo history plus this session's sends, newest first.
    var history: [ActivityEntry] { activity + DemoData.history }

    /// Applies an opened position: margin and fee leave available and the position joins the account.
    /// A placed limit changes nothing here until Positions shows orders.
    func apply(_ outcome: OrderOutcome) {
        let preview: OrderPreview
        switch outcome {
        case .positionOpened(let opened), .openedAfterDelay(let opened): preview = opened
        case .limitOrderPlaced: return
        }
        // The fee is charged in cents, as the result shows it.
        account.available -= preview.margin + preview.fee.cents
        positions.append(
            Position(
                id: "session-\(positions.count + 1)",
                marketSymbol: preview.marketSymbol,
                direction: preview.direction,
                leverage: preview.leverage,
                margin: preview.margin,
                size: preview.size,
                entryPrice: preview.entryPrice,
                autoClose: preview.autoClose
            )
        )
        refresh()
    }

    /// Applies a confirmed send: available drops by the amount and the fee, and history gains a row.
    func apply(_ quote: SendQuote) {
        account.available = quote.availableAfter
        activity.insert(quote.activity, at: 0)
        refresh()
    }

    /// Follows the session's prices until the view goes away.
    func follow() async {
        guard !holdsPrices else { return }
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
            refresh()
        }
    }

    private func refresh() {
        overview = HomeOverview(account: account, positions: positions, markets: markets, rules: DemoData.rules)
    }
}
